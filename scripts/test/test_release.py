"""Offline tests of scripts/release with small stand-ins for the source tree, the build and the image.

Usage: python3 scripts/test/test_release.py
"""
import gzip
import hashlib
import io
import os
import re
import shutil
import sqlite3
import subprocess
import tarfile
import tempfile
import unittest
import xml.etree.ElementTree
import zipfile

TEST = os.path.dirname(os.path.abspath(__file__))
RELEASE = os.path.join(os.path.dirname(TEST), 'release')


def read(path):
    with open(path, 'rb') as f:
        return f.read()


class Release(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp, self.tree = tmp.name, tmp.name + '/tree'
        # git without a network: a fetch gets one file, which holds the address and the revision.
        os.chmod(self.write('bin/git', f'''#!/bin/sh
g="{shutil.which('git')} -c user.name=test -c user.email=test@localhost -c commit.gpgsign=false"
[ "$3" = fetch ] || exec $g "$@"
file=$(echo "$7 $8" | $g -C "$2" hash-object -w --stdin)
tree=$(printf '100644 blob %s\\tfetched\\n' "$file" | $g -C "$2" mktree)
$g -C "$2" commit-tree -m fetched "$tree" > "$2/FETCH_HEAD"
'''), 0o755)

    def write(self, name, data=''):
        path = os.path.join(self.tmp, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, 'wb') as f:
            f.write(data if isinstance(data, bytes) else data.encode())
        return path

    def run_(self, tool, *args, **env):
        r = subprocess.run([f'{RELEASE}/{tool}', *args], capture_output=True, text=True,
                           env={**os.environ, 'PATH': self.tmp + '/bin:' + os.environ['PATH'], **env})
        return r.returncode, r.stdout + r.stderr

    def fails(self, text, tool, *args, **env):
        status, out = self.run_(tool, *args, **env)
        self.assertNotEqual(status, 0, out)
        self.assertIn(text, out)

    def git(self, project, *args):
        cmd = ['git', '-C', f'{self.tree}/{project}', '-c', 'user.name=test', '-c', 'user.email=test@localhost', '-c', 'commit.gpgsign=false']
        return subprocess.run([*cmd, *args], check=True, capture_output=True, text=True).stdout.strip()

    def projects(self):
        """A repository for each project of sources.sh, and the manifest of an image that was built from them."""
        names = subprocess.run(['bash', '-c', re.search(r'projects=\(.*?\n\)', read(RELEASE + '/sources.sh').decode(), re.S)[0] + '; echo "${projects[@]}"'],
                               check=True, capture_output=True, text=True).stdout.split()
        self.assertGreater(len(names), 20)
        lines = []
        for name in names:
            self.write(f'tree/{name}/main.c', name)
            self.git(name, 'init', '-q')
            self.git(name, 'add', '-A')
            self.git(name, 'commit', '-q', '-m', 'one')
            lines.append(f'<project name="a/{name}" path="{name}" revision="{self.git(name, "rev-parse", "HEAD")}"/>')
        lines += re.findall(r'<project .*?/>', read(TEST + '/../../rom/type10_manifest.xml').decode())
        path, revision = re.search(r'^libraries="(\S+) (\S+)"$', read(RELEASE + '/sources.sh').decode(), re.M).groups()
        lines.append(f'<project name="a/{path}" path="{path}" revision="{revision}"/>')
        return names, self.write('build-manifest.xml', '<manifest>' + '\n'.join(lines) + '</manifest>')

    def without(self, manifest, name):
        """The manifest with another revision of one project."""
        text, count = re.subn(rf'(name="{name}".* revision=")[0-9a-f]+', r'\g<1>00', read(manifest).decode())
        self.assertEqual(count, 1)
        return self.write('other.xml', text)

    def test_sources(self):
        names, manifest = self.projects()
        out = self.tmp + '/sources.tar.zst'
        self.assertEqual(self.run_('sources.sh', self.tree, manifest, out), (0, ''))
        data = subprocess.run(['zstd', '-dcq', out], check=True, capture_output=True).stdout
        with tarfile.open(fileobj=io.BytesIO(data)) as archive:
            files = {m.name: archive.extractfile(m).read().decode() for m in archive if m.isfile()}
        old = {n: files.pop(f'./vndk-34/external/{n}/fetched').split() for n in ('libexif', 'libnl', 'eigen')}
        commits = files.pop('./COMMITS').splitlines()
        self.assertEqual(set(files), {f'./{n}/main.c' for n in names})
        for name, (url, _) in old.items():
            self.assertEqual(url, 'https://android.googlesource.com/platform/external/' + name)
        self.assertEqual(commits, [*(f'{n} {self.git(n, "rev-parse", "HEAD")}' for n in names),
                                   *(f'vndk-34/external/{n} {revision}' for n, (_, revision) in old.items())])
        self.fails('other VNDK 34 libraries', 'sources.sh', self.tree, self.without(manifest, 'a/prebuilts/vndk/v34'), out)
        self.write(f'tree/{names[0]}/main.c', 'changed')
        self.fails(f'{names[0]} has local changes', 'sources.sh', self.tree, manifest, out)
        self.git(names[0], 'commit', '-q', '-a', '-m', 'two')
        self.fails(f'{names[0]} is not at the commit in the image', 'sources.sh', self.tree, manifest, out)
        self.assertEqual([n for n in os.listdir(self.tmp) if n.startswith('sources.tar.zst.')], [])

    def image(self, manifest, version):
        root = tempfile.mkdtemp(dir=self.tmp)
        self.write(root + '/system/product/etc/build.prop', f'ro.lineage.version={version}\n')
        self.write(root + '/system/build.prop', 'ro.build.version.incremental=2701151200\n')
        shutil.copy(manifest, root + '/system/product/etc/build-manifest.xml')
        image = root + '.img'
        subprocess.run(['mke2fs', '-q', '-t', 'ext4', '-d', root, image, '4M'], check=True, capture_output=True)
        return image

    def test_pack(self):
        _, manifest = self.projects()
        image, out = self.image(manifest, '24.0-20270115-UNOFFICIAL-Type10-titan2elite'), self.tmp + '/out'
        pinned = re.search(r'/plektra/releases/download/v([^/]+)/', read(TEST + '/../../rom/vendor/t2e/fetch-prebuilts.sh').decode())[1]
        plektra = self.write(f'Plektra-{pinned}-source.tar.gz', 'source')

        def log(image, text='0 failed\n0 skipped\n0 warnings\nPASSED  sha256 '):
            return self.write('log', text + hashlib.sha256(read(image)).hexdigest() + '\n')

        def refused(text, image=image, check=None, plektra=plektra, **env):
            self.fails(text, 'pack.sh', self.tree, image, check or log(image), plektra, out, **env)
            if os.path.exists(out):
                self.assertNotIn('SHA256SUMS', os.listdir(out))
                shutil.rmtree(out)
        refused('does not say PASSED', check=self.write('log', '0 warnings\nPASSED  sha256 00\n'))
        refused('does not say PASSED', check=log(image, '0 warnings\nINCOMPLETE  sha256 '))
        refused('has warnings: 1 warnings: a', check=log(image, '1 warnings: a\nPASSED  sha256 '))
        refused('no product other', self.image(manifest, '24.0-20270115-UNOFFICIAL-Type10-other'))
        refused('cannot read ro.lineage.version', self.image(manifest, ''))
        refused(f'the image has Plektra {pinned}', plektra=self.write('Plektra-1.0-source.tar.gz'))
        refused('2 GiB or more', LIMIT='1000')
        for name, text in ('open-mediatek-ims', 'not built from these revisions'), ('a/external/bash', 'is not at the commit in the image'):
            refused(text, self.image(self.without(manifest, name), '24.0-20270115-UNOFFICIAL-Type10-titan2elite'))

        status, text = self.run_('pack.sh', self.tree, image, log(image), plektra, out)
        self.assertEqual(status, 0, text)
        name = 'Type10-OS-24.0-20270115-titan2elite.zip'
        files = {name, 'sources.tar.zst', os.path.basename(plektra), 'build-manifest.xml'}
        self.assertEqual(set(os.listdir(out)), files | {'SHA256SUMS'})
        with zipfile.ZipFile(f'{out}/{name}') as z:
            self.assertEqual(z.namelist(), ['system.img'])
            self.assertEqual(z.read('system.img'), read(image))
        self.assertEqual(read(out + '/build-manifest.xml'), read(manifest))
        sums = dict(reversed(l.split('  ')) for l in read(out + '/SHA256SUMS').decode().splitlines())
        self.assertEqual(sums, {f: hashlib.sha256(read(f'{out}/{f}')).hexdigest() for f in files})
        self.assertIn('ro.build.version.incremental=2701151200\n', text)
        self.assertIn('tag 24.0-20270115, sha256 of system.img ' + hashlib.sha256(read(image)).hexdigest(), text)
        self.fails('exists already', 'pack.sh', self.tree, image, log(image), plektra, out)

    def test_apex_keys(self):
        os.makedirs(self.tree + '/external/avb')
        shutil.copy(TEST + '/bin/avbtool.py', self.tree + '/external/avb/')
        product, keys = self.tmp + '/product', self.tmp + '/keys'
        self.fails('no keys.mk', 'apex-keys.sh', self.tree, product, keys)
        self.write('keys/keys.mk')
        self.fails('no finished build', 'apex-keys.sh', self.tree, product, keys)
        self.write('product/system.img')
        for name in 'apex/com.android.a.capex', 'apex/com.android.apex.cts.shim.apex', 'system_ext/apex/com.android.vndk.v34.apex':
            self.write('product/system/' + name)
        self.assertEqual(self.run_('apex-keys.sh', self.tree, product, keys), (0, 'made  com.android.a\nmade  com.android.vndk\n'))
        made = {n: read(f'{keys}/{n}') for n in os.listdir(keys)}
        self.assertEqual(set(made), {'keys.mk', 'com.android.a.pem', 'com.android.a.avbpubkey', 'com.android.vndk.pem', 'com.android.vndk.pubkey'})
        self.assertEqual({os.stat(f'{keys}/{n}').st_mode & 0o77 for n in made if n != 'keys.mk'}, {0})
        os.remove(keys + '/com.android.a.avbpubkey')   # interrupted before the public half
        self.assertEqual(self.run_('apex-keys.sh', self.tree, product, keys), (0, 'made  com.android.a\nkept  com.android.vndk\n'))
        self.assertEqual({n: read(f'{keys}/{n}') for n in os.listdir(keys)}, made)

    def test_notices(self):
        modules = '''name package module_type installed_files built_files static_dep_files whole_static_dep_files licenses
            pkg_default_applicable_licenses lic_license_text prebuilt_src_file variant'''.split()
        top = 'out/target/product/phone/'
        rows = [
            {'name': 'program', 'package': 'external/program', 'installed_files': top + 'system/bin/program', 'static_dep_files': 'lib.a'},
            {'name': 'lib', 'package': 'external/lib/src', 'built_files': 'lib.a'},
            {'name': 'known', 'package': 'external/known', 'installed_files': top + 'system/bin/known', 'licenses': '//external/known:text'},
            {'name': 'text', 'package': 'external/known', 'module_type': 'license', 'lic_license_text': 'external/known/COPYING'},
            {'name': 'silent', 'package': 'external/silent', 'installed_files': top + 'system/bin/silent'},
            {'name': 'daemon', 'package': 'vendor/t2e/daemon', 'installed_files': top + 'system/bin/daemon'},
            {'name': 'module', 'package': 'packages/module', 'installed_files': top + 'system/apex/a.module.capex'},
            {'name': 'codec', 'package': 'external/codec', 'built_files': 'x/apex/codec.so', 'variant': 'android_apex29'},
            {'name': 'Plektra', 'package': 'vendor/t2e/plektra', 'installed_files': top + 'system/product/app/P/P.apk'}]
        for name in 'external/program/LICENSE', 'external/lib/NOTICE', 'external/known/COPYING', 'external/codec/NOTICE', 'packages/module/NOTICE':
            self.write('tree/' + name, f'text of {name} & more')
        self.write(f'tree/{top}system/etc/NOTICE.xml.gz', gzip.compress(
            f'<file-name contentId="{hashlib.md5(b"text of external/known/COPYING & more").hexdigest()}" lib="k">/system/bin/known</file-name>'.encode()))
        page = '<li><a href="#c1">lib</a>\n<a id="c1"/><pre class="license-text">inside &lt;the APEX&gt;</pre><!-- license-text -->'
        inner = io.BytesIO()
        with zipfile.ZipFile(inner, 'w') as z:
            z.writestr('assets/NOTICE.html.gz', gzip.compress(page.encode()))
        with zipfile.ZipFile(self.write(f'tree/{top}system/apex/a.module.capex'), 'w') as z:
            z.writestr('original_apex', inner.getvalue())
        self.write(f'tree/{top}apex/a.module/lib64/codec.so')
        path = self.write('tree/out/soong/compliance-metadata/p/compliance-metadata.db')
        db = sqlite3.connect(path)
        db.execute(f'create table modules ({", ".join(modules)})')
        db.executemany(f'insert into modules values ({", ".join("?" * len(modules))})', [[r.get(m) for m in modules] for r in rows])
        db.execute('create table make_metadata (installed_file, module_path, product_copy_files, is_platform_generated)')
        db.executemany('insert into make_metadata values (?, ?, ?, ?)', [
            *((r['installed_files'], r['package'], '', '') for r in rows if 'installed_files' in r),
            (top + 'system/etc/copied', '', 'external/program/data/copied:system/etc/copied', ''), (top + 'system/build.prop', '', '', 'Y')])
        db.commit()
        db.close()
        source, out = self.tmp + '/plektra.tar.gz', self.tmp + '/NOTICE.xml.gz'
        with tarfile.open(source, 'w:gz') as archive:
            for name in 'LICENSE', 'THIRD_PARTY_NOTICES.md':
                archive.add(self.write(name, 'Plektra ' + name), 'Plektra-1/' + name)
        status, text = self.run_('notices.py', self.tree, 'p', 'phone', source, out)
        self.assertEqual((status, text.splitlines()[1:]), (0, ['no licence text: external/silent (1)']), text)
        notice = xml.etree.ElementTree.fromstring(gzip.decompress(read(out)))
        contents = {e.get('contentId'): e.text for e in notice.iter('file-content')}
        found = {}
        for e in notice.iter('file-name'):
            found.setdefault(e.text, set()).add(contents[e.get('contentId')])
        self.assertEqual(found, {
            '/system/bin/program': {'text of external/program/LICENSE &amp; more', 'text of external/lib/NOTICE &amp; more'},
            '/system/etc/copied': {'text of external/program/LICENSE &amp; more'},
            '/system/apex/a.module.capex': {'inside &lt;the APEX&gt;', 'text of external/codec/NOTICE &amp; more', 'text of packages/module/NOTICE &amp; more'},
            '/system/bin/daemon': {read(TEST + '/../../LICENSE').decode()},
            '/system/product/app/P/P.apk': {'Plektra LICENSE', 'Plektra THIRD_PARTY_NOTICES.md'}})


if __name__ == '__main__':
    unittest.main()
