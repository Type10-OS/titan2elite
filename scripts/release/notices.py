#!/usr/bin/env python3
"""Write the licence texts that Android's own notice file leaves out, in the same format.

Usage: notices.py TREE PRODUCT DEVICE PLEKTRA-SOURCE.tar.gz OUTPUT.xml.gz

Needs a finished build in TREE, which is only read. Android takes the texts for /system/etc/NOTICE.xml.gz from the
licence entries in Android.bp. It leaves out files of projects without such an entry, libraries linked into a
program, and the texts of what is inside an APEX: they are only in the APEX, and Settings shows them for modules of
Google alone. With the output as vendor/t2e/NOTICE.xml.gz the next build installs it as /product/etc/NOTICE.xml.gz;
Settings > About phone > Legal information > Third-party licences shows both files together.
Prints each directory for which no text was found: docs/release.md says which ones are expected.
"""
import collections
import glob
import gzip
import hashlib
import html
import io
import os
import re
import sqlite3
import sys
import tarfile
import tempfile
import zipfile
from xml.sax.saxutils import escape, quoteattr

HERE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MIT, APACHE = HERE + '/LICENSE', HERE + '/LICENSES/Apache-2.0.txt'
# Parts of Android without a licence file; Apache-2.0 is Android's stated default.
ANDROID = '''build/make/tools/aconfig/aconfig_flags device/generic/common/sysconfig frameworks/libs/systemui/aconfig
hardware/ril/librilutils packages/apps/WallpaperPicker2/aconfig packages/modules/ConfigInfrastructure/aconfigd
packages/modules/Connectivity/bpf/loader packages/modules/NpuManager/framework packages/modules/UprobeStats/daemon
packages/modules/Wifi/aidl/mainline_supplicant packages/modules/Wifi/jni prebuilts/rust-toolchain
system/apex/patchlevel system/fs/casefolding_remover system/logging/logd/flags
system/memory/libmeminfo/libmemevents/bpfprogs system/server_configurable_flags/aconfigd system/usb/aoa/daemon'''.split()
LICENCE_FILE = re.compile(r'(LICEN[CS]E|COPYING|NOTICE|Copyright)([._-].*)?$', re.I)


class Licences:
    """The build's record of its modules, and the licence files of each. Paths are relative to the source tree."""

    def __init__(self, db, given):
        self.given = given   # directory: files
        self.entries, self.defaults, self.installed, self.built, self.in_apex = {}, {}, {}, {}, {}
        for m in map(dict, db.execute('''select name, package, module_type, installed_files, built_files, static_dep_files,
                whole_static_dep_files, licenses, pkg_default_applicable_licenses, lic_license_text, prebuilt_src_file, variant from modules''')):
            if m['module_type'] == 'license':
                self.entries[m['package'], m['name']] = m
                self.entries.setdefault(m['name'], m)
            elif m['module_type'] == 'package':
                self.defaults[m['name'].lstrip('/')] = m['pkg_default_applicable_licenses'] or ''
            for kind, files in (self.installed, 'installed_files'), (self.built, 'built_files'):
                for f in (m[files] or '').split():
                    kind.setdefault(f, m)
            if 'apex' in (m['variant'] or '') and not m['package'].startswith('prebuilts/vndk/'):
                for f in (m['built_files'] or '').split():
                    self.in_apex.setdefault(os.path.basename(f), m)

    def of_directory(self, path):
        """The given files, or those in the nearest directory at or above path that has some."""
        while path:
            if path in self.given:
                return self.given[path]
            found = []
            if os.path.isdir(path):
                found = [e.path for e in os.scandir(path) if e.is_file() and LICENCE_FILE.match(e.name)]
            if os.path.isdir(path + '/LICENSES'):
                found += [e.path for e in os.scandir(path + '/LICENSES') if e.is_file()]
            if found:
                return sorted(found)
            path = os.path.dirname(path)
        return []

    def of_module(self, m):
        found = []
        for name in (m['licenses'] or self.defaults.get(m['package'], '')).split():
            package, _, short = name.lstrip('/').rpartition(':')
            entry = self.entries.get((package or m['package'], short)) or self.entries.get(short)
            found += (entry and entry['lic_license_text'] or '').split()
        source = m['prebuilt_src_file'] or ''
        if os.path.isfile(source + '.license'):
            found.append(source + '.license')
        return found or self.of_directory(m['package'])

    def linked(self, m):
        """The module and everything linked into it."""
        seen, queue = {id(m): m}, [m]
        while queue:
            x = queue.pop()
            for f in f"{x['static_dep_files'] or ''} {x['whole_static_dep_files'] or ''}".split():
                y = self.built.get(f)
                if y and id(y) not in seen:
                    seen[id(y)] = y
                    queue.append(y)
        return seen.values()


def of_apex(path):
    """The licence texts inside an APEX, by the digest that Android gives them. It does not say which file each is for."""
    with open(path, 'rb') as f:
        data = f.read()
    with zipfile.ZipFile(io.BytesIO(data)) as apex:
        if 'original_apex' in apex.namelist():   # compressed
            data = apex.read('original_apex')
    with zipfile.ZipFile(io.BytesIO(data)) as apex:
        if 'assets/NOTICE.html.gz' not in apex.namelist():
            return {}
        page = gzip.decompress(apex.read('assets/NOTICE.html.gz')).decode('utf-8', 'backslashreplace')
    return {digest: html.unescape(text) for digest, text in
            re.findall(r'<a id="(\w+)"/><pre class="license-text">(.*?)</pre><!-- license-text -->', page, re.S)}


def main():
    if len(sys.argv) != 6:
        sys.exit('usage: notices.py TREE PRODUCT DEVICE PLEKTRA-SOURCE.tar.gz OUTPUT.xml.gz')
    tree, product, device, plektra, output = sys.argv[1:]
    plektra, output = os.path.abspath(plektra), os.path.abspath(output)
    os.chdir(tree)
    top = f'out/target/product/{device}/'
    with tempfile.TemporaryDirectory() as tmp:
        own = []
        with tarfile.open(plektra) as archive:
            for m in archive:
                if re.fullmatch(r'[^/]+/(LICENSE|THIRD_PARTY_NOTICES\.md)', m.name) and m.isfile():
                    own.append(f'{tmp}/{os.path.basename(m.name)}')
                    with open(own[-1], 'wb') as f:
                        f.write(archive.extractfile(m).read())
        if len(own) != 2:
            sys.exit(f'error: {plektra} has no LICENSE or no THIRD_PARTY_NOTICES.md')
        given = {**dict.fromkeys(ANDROID, [APACHE]), 'device/unihertz': [MIT, APACHE], 'vendor/t2e': [MIT], 'vendor/t2e/vibrator': [APACHE],
                 'vendor/t2e/microg': [APACHE], 'vendor/t2e/plektra': own,
                 'prebuilts/clang/host/linux-x86': sorted(glob.glob('prebuilts/clang/host/linux-x86/clang-r*/NOTICE'))[-1:]}
        db = sqlite3.connect(f'file:out/soong/compliance-metadata/{product}/compliance-metadata.db?mode=ro&immutable=1', uri=True)
        db.row_factory = sqlite3.Row
        licences = Licences(db, given)
        with gzip.open(top + 'system/etc/NOTICE.xml.gz', 'rt', errors='replace') as f:
            known = set(re.findall(r'contentId="(\w+)" lib="[^"]*">([^<]*)</file-name>', f.read()))
        digests, contents, lines, missing = {}, {}, set(), collections.Counter()
        for row in db.execute('select installed_file, module_path, product_copy_files, is_platform_generated from make_metadata'):
            path = row['installed_file']
            if not path.startswith(top + 'system/') or row['is_platform_generated']:
                continue
            name, m = '/' + path[len(top):], licences.installed.get(path)
            if m:
                parts = [(x['package'], licences.of_module(x)) for x in licences.linked(m)]
            else:
                source = os.path.dirname((row['product_copy_files'] or '').split(':')[0]) or row['module_path'] or ''
                parts = [(source, licences.of_directory(source))]
            if name.endswith(('.apex', '.capex')):
                inside = of_apex(path)
                if not inside:
                    missing[name + ', inside'] += 1
                apex = os.path.basename(name).rpartition('.')[0]
                for digest, text in inside.items():
                    contents.setdefault(digest, text)
                    if (digest, name) not in known:
                        lines.add((name, apex, digest))
                # Again without the projects that have no entry. The build does not record which modules are in an
                # APEX, so look for them by the names of the files.
                files = {f for _, _, names in os.walk(f'{top}apex/{apex}') for f in names}
                modules = {id(x): x for f in files if f in licences.in_apex for x in licences.linked(licences.in_apex[f])}
                parts += [(x['package'], licences.of_module(x)) for x in modules.values()]
            for package, files in parts:
                if not files:
                    missing[package or name] += 1
                for f in files:
                    if f not in digests:
                        with open(f, 'rb') as g:
                            data = g.read()
                        digests[f] = hashlib.md5(data).hexdigest()   # as Android's own file names them
                        contents[digests[f]] = data.decode('utf-8', 'backslashreplace')
                    if (digests[f], name) not in known:
                        lines.add((name, package.removeprefix('external/'), digests[f]))

    used = sorted({digest for _, _, digest in lines})
    with open(output, 'wb') as raw, gzip.GzipFile(fileobj=raw, mode='wb', mtime=0, filename='') as out:
        out.write(b'<?xml version="1.0" encoding="utf-8"?>\n<licenses>\n')
        for name, package, digest in sorted(lines):
            out.write(f'<file-name contentId="{digest}" lib={quoteattr(package)}>{escape(name)}</file-name>\n'.encode())
        for digest in used:
            text = escape(re.sub(r'[^\t\n\r\x20-\ud7ff\ue000-\ufffd\U00010000-\U0010ffff]', '', contents[digest]))
            out.write(f'<file-content contentId="{digest}"><![CDATA[{text}]]></file-content>\n'.encode())
        out.write(b'</licenses>\n')
    print(f'{len({name for name, _, _ in lines})} files, {len(used)} texts, {os.path.getsize(output)} bytes')
    for package, count in missing.most_common():
        print(f'no licence text: {package} ({count})')


if __name__ == '__main__':
    main()
