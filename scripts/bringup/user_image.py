#!/usr/bin/env python3
"""The checks of check-user-image.sh, which describes them and sets the environment.

Usage: user_image.py IMAGE SHA256 EMPTY-DIR
"""
import collections
import concurrent.futures
import functools
import glob
import gzip
import hashlib
import itertools
import os
import re
import subprocess
import sys
import tempfile
import zipfile

DEBUG = '''bin/adevice_fingerprint bin/arping bin/avbctl bin/dmuserd bin/idlcli etc/init/init-debug.rc bin/iotop bin/iperf3 bin/iw
bin/layertracegenerator bin/logpersist.start etc/init/logtagd.rc bin/lpmodify bin/ot-cli-ftd bin/ot-ctl xbin/overlay_remounter bin/procmem
bin/profcollectctl bin/profcollectd bin/record_binder bin/sanitizer-status bin/servicedispatcher bin/snapshotctl
bin/sqlite3 bin/start_with_lockagent bin/strace bin/tinycap bin/tinymix bin/tinyplay bin/tracepath bin/traceroute6 bin/unwind_info
bin/update_engine_client bin/remount etc/init/clean_scratch_files.rc etc/init/atrace_userdebug.rc etc/bpf/bpfRingbufProg.bpf'''.split()
NEED = '''bin/init bin/bpfloader bin/gsi_tool system_ext/bin/opkd system_ext/etc/init/opkd.rc
system_ext/app/OpenPhysicalKeyboard/OpenPhysicalKeyboard.apk system_ext/framework/opk-key-handler.jar
system_ext/app/OpenMediatekIms/OpenMediatekIms.apk product/overlay/T2eTelephonyOverlay.apk product/overlay/T2eCarrierConfigOverlay.apk product/overlay/T2eKeyboardOverlay.apk
system_ext/bin/t2e-chargingd system_ext/etc/init/t2e-chargingd.rc system_ext/etc/vintf/manifest/t2e-chargingd.xml
system_ext/bin/t2e-vibrator system_ext/etc/init/t2e-vibrator.rc
system_ext/app/T2eKeyboard/T2eKeyboard.apk product/app/LatinIME/LatinIME.apk product/app/Plektra/Plektra.apk
product/app/webview/webview.apk product/priv-app/GmsCore/GmsCore.apk product/priv-app/FakeStore/FakeStore.apk
system_ext/apex/com.android.vndk.v34.apex etc/excluded-input-devices.xml
product/overlay/T2eFrameworkOverlay.apk
product/overlay/T2eSettingsDefaultsOverlay.apk system_ext/bin/t2e-call-volume system_ext/etc/init/t2e-call-volume.rc
product/overlay/T2eApertureOverlay.apk product/priv-app/Aperture/Aperture.apk
product/overlay/T2eLineageOverlay.apk product/overlay/T2eLineagePartsOverlay.apk product/overlay/T2eSettingsOverlay.apk product/overlay/T2eSetupWizardOverlay.apk product/overlay/T2eSystemUiOverlay.apk
product/usr/keylayout/mtk-pmic-keys.kl product/usr/idc/fts_ts.idc product/usr/idc/opk-trackpad.idc product/usr/idc/opk-wheel.idc product/usr/keylayout/TitanKey.kl product/usr/keychars/TitanKey.kcm product/usr/idc/TitanKey.idc
product/overlay/Titan2EliteTetheringOverlay.apk product/etc/sysconfig/initial-package-stopped-states-aosp.xml
bin/update_verifier system_ext/bin/hw/android.hidl.allocator@1.0-service system_ext/bin/hwservicemanager system_ext/bin/wificond
system_ext/etc/init/config/skip_mount.cfg system_ext/etc/init/titan2elite-charger.rc'''.split()
PRODUCT = 'lineage_titan2elite'
STOCK = {'brand': 'Unihertz', 'manufacturer': 'Unihertz', 'model': 'Titan 2', 'device': 'Titan_2', 'name': 'Titan_2'}
MEDIATEK_SERVICES = 'mtkIms', 'mwis'   # added by MediaTek's ImsService
# Library and class of each key handler, overlay/lineage in vendor/t2e
KEY_HANDLERS = [('/system_ext/priv-app/LineageParts/LineageParts.apk', 'org.lineageos.lineageparts.gestures.KeyHandler'),
                ('/system_ext/framework/opk-key-handler.jar', 'org.opk.keyhandler.KeyHandler')]


def run(*cmd):
    r = subprocess.run(cmd, capture_output=True, text=True, errors='replace')
    return r.returncode, r.stdout, r.stderr


def blob(path):
    try:
        with open(path, 'rb') as f:
            return f.read()
    except OSError:
        return None


def text(path):
    with open(path, errors='replace') as f:
        return f.read()


def properties_in(path):
    return dict(l.split('=', 1) for l in text(path).splitlines() if '=' in l and not l.startswith('#'))


class Check:
    """DIR/root holds the unpacked image, DIR/apex/NAME the contents and DIR/packed/NAME.apex the file of each APEX."""

    def __init__(self, work, tree='', vendor=''):
        self.work, self.tree, self.vendor = work, tree, vendor
        self.root, self.apex, self.packed = work + '/root', work + '/apex', work + '/packed'
        self.system = self.root + '/system'
        self.parts = {'system': self.system, 'product': self.system + '/product', 'system_ext': self.system + '/system_ext'}
        self.bin = tree + '/out/host/linux-x86/bin/'
        self.avb = ['python3', '-I', '-B', tree + '/external/avb/avbtool.py']
        self.failed, self.skipped, self.warned = [], [], []
        self.allp = {}
        self.pool = concurrent.futures.ThreadPoolExecutor(int(os.environ.get('JOBS') or 8))

    def row(self, ok, name, detail=''):
        if not ok:
            self.failed.append(name)
        print(f'{"PASS" if ok else "FAIL"}  {name:<38} {detail}'.rstrip())

    def info(self, name, detail):
        print(f'INFO  {name:<38} {detail}')

    def warn(self, name, detail):
        self.warned.append(name)
        print(f'WARN  {name:<38} {detail}')

    def skip(self, why, *names):
        self.skipped += names
        for name in names:
            print(f'SKIP  {name:<38} {why}')

    def find(self, *patterns):
        return [f for p in patterns for f in glob.glob(f'{self.system}/{p}', recursive=True)]

    def present(self, files):
        return [f for f in files if os.path.lexists(f'{self.system}/{f}')]

    def unpack(self, image):
        for d in self.root, self.apex, self.packed:
            os.mkdir(d)
        _, _, err = run(self.bin + 'debugfs_static', '-R', f'rdump /system {self.root}', image)
        # debugfs reports errors only in its messages. Only root can keep the owners.
        bad = [l for l in err.splitlines() if not l.startswith('debugfs ') and 'while changing ownership' not in l]
        self.row(not bad and os.path.isdir(self.system), 'image readable', ' '.join(bad)[:300])

        def extract(f):
            name = os.path.basename(f).rsplit('.', 1)[0]
            plain = f'{self.packed}/{name}.apex'
            failed = run(self.bin + 'deapexer', 'decompress', '--copy-if-uncompressed', '--input', f, '--output', plain)[0] or \
                run(self.bin + 'deapexer', '--debugfs_path', self.bin + 'debugfs_static', '--fsckerofs_path', self.bin + 'fsck.erofs',
                    'extract', plain, f'{self.apex}/{name}')[0] or not os.listdir(f'{self.apex}/{name}')
            return failed and name
        bad = [name for name in self.pool.map(extract, sorted(self.find('apex/*apex', 'system_ext/apex/*apex'))) if name]
        n = len(os.listdir(self.apex))
        self.row(n > 0 and not bad, 'APEX contents readable', ' '.join(bad) or str(n))

    def properties(self):
        props = {}
        for part, f in (('system', 'build.prop'), ('system_ext', 'system_ext/etc/build.prop'), ('product', 'product/etc/build.prop')):
            props[part] = properties_in(f'{self.system}/{f}')
            self.allp.update(props[part])

        def prop(key, want):
            got = {part: v[key] for part, v in props.items() if key in v}
            self.row(bool(got) and set(got.values()) == {want}, key, ', '.join(f'{k}: {v}' for k, v in got.items()) or 'missing')
        self.info('build', self.allp.get('ro.build.version.incremental', 'no number'))
        for k in 'ro.build.type', 'ro.system.build.type', 'ro.system_ext.build.type', 'ro.product.build.type':
            prop(k, 'user')
        need = [('system', 'ro.build.fingerprint')] + [(p, f'ro.{p}.build.fingerprint') for p in props]
        wrong = [k for p, k in need if not props[p].get(k)]
        wrong += [f'{p}: {v[k]}' for p, v in props.items() for k in v if k.endswith('build.fingerprint') and not v[k].endswith(':user/release-keys')]
        self.row(not wrong, 'fingerprints', 'missing or wrong: ' + ' '.join(wrong) if wrong else 'user/release-keys')
        for k, w in (('ro.debuggable', '0'), ('ro.force.debuggable', '0'), ('ro.secure', '1'), ('ro.adb.secure', '1'),
                     ('ro.build.tags', 'release-keys')):
            prop(k, w)
        # rom/build.sh keeps the login, the host name and the time zone of the computer out of the image.
        traces = [f'{k}={v}' for part in props.values() for k, v in part.items()
                  if re.fullmatch(r'ro\.(\w+\.)*build\.date', k) and ' UTC ' not in v
                  or (k == 'ro.build.user' and v != 'builder') or (k == 'ro.build.host' and v != 'localhost')]
        self.row(not traces, 'nothing about the build computer', ', '.join(traces))
        self.info('ro.control_privapp_permissions', props['product'].get('ro.control_privapp_permissions', 'not set'))
        usb = self.allp.get('persist.sys.usb.config')
        self.row('adb' not in (usb or ''), 'adb off by default', usb or 'persist.sys.usb.config not set')
        for k in 'ro.ota.allow_downgrade', 'debug.sf.enable_transaction_tracing':
            self.row(k not in self.allp, 'no ' + k, self.allp.get(k, ''))

    def product(self):
        flavor = self.allp.get('ro.build.flavor', 'ro.build.flavor missing')
        self.row(flavor.rsplit('-', 1)[0] == PRODUCT, 'known product', flavor)
        # teed gives brand and model to the trusted OS. With other names the keys of existing data may be lost.
        wrong = [k for k, v in STOCK.items() if self.allp.get('ro.product.product.' + k) != v]
        self.row(not wrong, 'teed gets the stock names', ' '.join(wrong))
        self.row(self.allp.get('ro.config.crashrecovery.disable_factory_reset') == 'true', 'no offer to erase after crashes')

    def labels(self, kind):
        """Name and SELinux label of each entry in the property or service contexts of the image."""
        return dict(l.split()[:2] for f in self.find(f'etc/selinux/plat_{kind}_contexts', f'*/etc/selinux/*_{kind}_contexts')
                    for l in text(f).splitlines() if len(l.split()) > 1 and l[0] != '#')

    def native_code(self):
        """Whether it was compiled for a user build, which ro.debuggable does not show."""
        for name, f, mark, want in (('init', self.system + '/bin/init', b'/data/local.prop', False),
                                    ('adbd', self.apex + '/com.android.adbd/bin/adbd', b'refusing to spin on non-debuggable', True)):
            b = blob(f)
            self.row(b is not None and (mark in b) == want, f'{name} compiled as user', 'missing' if b is None else '')

    def files(self):
        have = self.present(DEBUG)
        self.row(not have, 'no debugging tools', ' '.join(have))
        # /adb_keys itself is always there, a link to product/etc/security/adb_keys.
        su = self.find('**/su', '**/adb_keys')
        self.row(not su, 'no su, no built-in adb key', ' '.join(su))
        gone = [f for f in NEED if not os.path.exists(f'{self.system}/{f}')]
        self.row(not gone, 'own parts present', 'missing: ' + ' '.join(gone) if gone else f'{len(NEED)} files')
        self.row(not self.find('**/Updater.apk'), 'no updater')

        # init only logs a service whose program is missing; it is a sign of a lost package.
        lost = {b for rc in self.find('etc/init/**/*.rc', 'system_ext/etc/init/*.rc', 'product/etc/init/*.rc')
                for b in re.findall(r'^\s*service\s+\S+\s+(/(?:system|system_ext|product)/\S+)', text(rc), re.M)
                if not os.path.lexists(self.root + b) and not os.path.lexists(self.system + b)}
        lost -= {'/system/bin/adbd', '/system/bin/traced_relay'}   # adbd is a link into its APEX, made by init
        if not self.present(['etc/init/hw/init.zygote64_32.rc']):
            lost.discard('/system/bin/boringssl_self_test32')   # started only by the files for a 32-bit zygote
        self.row(not lost, 'service programs exist', ' '.join(sorted(lost)))

    def closed_app(self):
        """MediaTek's ImsService must not be redistributed."""
        found = set(self.find('**/ImsService', '**/*com.mediatek*'))
        # Its code, whatever the file is called. No other app in the image has MediaTek classes.
        for f in self.find('**/*.apk', '**/*.jar') + [f for e in ('apk', 'jar') for f in glob.glob(f'{self.apex}/**/*.{e}', recursive=True)]:
            with zipfile.ZipFile(f) as z:
                if any(b'Lcom/mediatek/' in z.read(n) for n in z.namelist() if n.endswith('.dex')):
                    found.add(f)
        found |= {self.work + '/label of ' + s for s in MEDIATEK_SERVICES if s in self.labels('service')}
        self.row(not found, "no part of MediaTek's ImsService", ' '.join(sorted(os.path.relpath(f, self.work) for f in found)))

    def notices(self):
        """Settings shows the licence texts of these two files. Needed only by who passes the image on."""
        named = {'/system/product/app/webview/webview.apk'}   # has a page of its own
        for f in self.find('etc/NOTICE.xml.gz', 'product/etc/NOTICE.xml.gz'):
            with gzip.open(f, 'rt', errors='replace') as z:
                named |= set(re.findall(r'>([^<]*)</file-name>', z.read()))
        programs = [f for f in self.find('**/*.apk', 'bin/**/*', '*/bin/**/*') if os.path.isfile(f) and not os.path.islink(f)]
        gone = sorted({'/' + os.path.relpath(f, self.root) for f in programs} - named)
        if gone:
            self.warn('programs without a licence text', f'{len(gone)}, see docs/release.md: ' + ' '.join(gone[:5]))

    @functools.cache
    def resources(self, apk):
        """Type/name of each resource and its values, as aapt2 prints them."""
        parts = re.split(r'^    resource 0x\w+ (\S+).*$', run(self.bin + 'aapt2', 'dump', 'resources', apk)[1], flags=re.M)
        return dict(zip(parts[1::2], parts[2::2]))

    def overlaid(self, overlay, name):
        """The strings that an overlay in vendor/t2e gives a resource."""
        return re.findall(r'"([^"]*)"', self.resources(f'{self.system}/product/overlay/{overlay}.apk').get(name, ''))

    def overlays(self):
        """Android ignores an overlay for an app or a resource that does not exist, without a message."""
        apks = self.find('app/*/*.apk', '*/app/*/*.apk', 'priv-app/*/*.apk', '*/priv-app/*/*.apk', 'framework/*-res.apk')
        names = self.pool.map(lambda f: run(self.bin + 'aapt2', 'dump', 'packagename', f)[1].strip(), apks)
        apps, ours, wrong = dict(zip(names, apks)), self.find('product/overlay/T2e*.apk'), []
        for f in ours:
            target = re.search(r':targetPackage\([^)]*\)="([^"]+)"', run(self.bin + 'aapt2', 'dump', 'xmltree', '--file', 'AndroidManifest.xml', f)[1])
            app = apps.get(target and target[1])
            # overlays.xml of T2eLineagePartsOverlay is the list itself, not a resource of the app.
            lost = set(self.resources(f)) - set(self.resources(app)) - {'xml/overlays'} if app else ['no such app']
            wrong += [f'{os.path.basename(f)}: {x}' for x in sorted(lost)]
        self.row(bool(ours) and not wrong, 'own overlays fit', ' '.join(wrong) or str(len(ours)))

    def calls(self):
        """Android binds the service that an overlay names. OpenMediatekIms has no calls over Wi-Fi, so no setting may offer them."""
        overlays = self.find('product/overlay/**/*.apk')
        named = [x for f in overlays for x in re.findall(r'"(.*)"', self.resources(f).get('string/config_ims_mmtel_package', ''))]
        ours = run(self.bin + 'aapt2', 'dump', 'packagename', self.system + '/system_ext/app/OpenMediatekIms/OpenMediatekIms.apk')[1].split()
        self.row(bool(ours) and named == ours, 'calls over LTE use OpenMediatekIms', ' '.join(named) or 'no service named')
        offer = [k for k in self.allp if k.startswith('persist.dbg.wfc_avail_ovr') and self.allp[k] == '1']
        offer += [os.path.basename(f) for f in overlays if 'true' in self.resources(f).get('bool/config_device_wfc_ims_available', '')]
        self.row(not offer, 'no offer of calls over Wi-Fi', ' '.join(offer))

    def dex_class(self, library, name):
        """What dexdump prints about one class of an APK or JAR."""
        cmd = [self.tree + '/prebuilts/sdk/tools/linux/bin/dexdump', library]
        with subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, errors='replace') as p:
            lines = itertools.dropwhile(lambda l: l != f"  Class descriptor  : 'L{name.replace('.', '/')};'\n", p.stdout)
            found = ''.join(itertools.takewhile(lambda l: not l.startswith('Class #'), lines))
            p.stdout.close()
        return found

    def key_handlers(self):
        """PhoneWindowManager loads them by name. If that fails it only logs it, and the keys keep Android's functions."""
        libs, classes = (self.overlaid('T2eLineageOverlay', 'array/config_deviceKeyHandler' + x) for x in ('Libs', 'Classes'))
        self.row(list(itertools.zip_longest(libs, classes)) == KEY_HANDLERS, 'key handlers listed', ' '.join(libs) or 'none')
        interface = 'com.android.internal.os.DeviceKeyHandler'
        method = re.compile(r"name          : '(.+)'\n      type          : '(\(.+)'\n      access        : \w+ \(PUBLIC\b")
        want = method.findall(self.dex_class(self.system + '/framework/framework.jar', interface))
        wrong = [] if want else [interface]
        for library, name in KEY_HANDLERS:
            found = self.dex_class(self.system + library, name)
            missing = {('<init>', '(Landroid/content/Context;)V'), *want} - set(method.findall(found))
            if missing or f": 'L{interface.replace('.', '/')};'" not in found:
                wrong.append(name)
        self.row(not wrong, 'key handlers fit', 'missing or different: ' + ' '.join(wrong) if wrong else '')

    def selinux(self):
        cil = [text(f) for f in self.find('etc/selinux/*.cil', '*/etc/selinux/*_sepolicy.cil')]
        perm = sorted({x for t in cil for x in re.findall(r'\(typepermissive (\w+)\)', t)})
        self.row(bool(cil) and not perm, 'no permissive domains', ' '.join(perm))
        n = sum(len(re.findall(r'^\(allow su ', t, re.M)) for t in cil)
        self.row(n == 0, 'no rights for the su domain', f'{n} rules' if n else '')
        self.row(not self.find('**/userdebug_plat_sepolicy.cil'), 'no debug policy file')
        if not self.vendor:
            self.skip('VENDOR not set', 'policy links with the vendor')
            return
        s, v = self.system, self.vendor
        e, p = s + '/system_ext/etc/selinux', s + '/product/etc/selinux'
        files = [s + '/etc/selinux/plat_sepolicy.cil', s + '/etc/selinux/mapping/34.0.cil', s + '/etc/selinux/mapping/34.0.compat.cil',
                 e + '/system_ext_sepolicy.cil', e + '/mapping/34.0.cil', e + '/mapping/34.0.compat.cil',
                 p + '/product_sepolicy.cil', p + '/mapping/34.0.cil', v + '/plat_pub_versioned.cil', v + '/vendor_sepolicy.cil']
        rc, out, err = run(self.bin + 'secilc', *[f for f in files if os.path.exists(f)], '-m', '-M', 'true', '-G', '-N', '-c', '30',
                           '-o', self.work + '/policy', '-f', '/dev/null')
        self.row(rc == 0, 'policy links with the vendor', (out + err).strip()[-300:])

    def vendor_interfaces(self):
        """Whether init finds its files for the vendor's zygote, and the interface manifests and matrices agree."""
        if not self.vendor:
            self.skip('VENDOR not set', "files for the vendor's zygote", 'interfaces match the vendor')
            return
        etc = os.path.abspath(self.vendor + '/..')
        zygote = properties_in(etc + '/../build.prop').get('ro.zygote', '')
        gone = [f for f in (f'init.{zygote}.rc', f'init.boringssl.{zygote}.rc') if not self.present(['etc/init/hw/' + f])]
        self.row(bool(zygote) and not gone, "files for the vendor's zygote", ' '.join(gone) or zygote)
        theirs = etc + '/vintf/manifest.xml'
        level = re.search(r'target-level="(\d+)"', text(theirs))[1]
        s = self.system
        ours = [s + '/etc/vintf/manifest.xml', *self.find('etc/vintf/manifest/*.xml', 'system_ext/etc/vintf/manifest.xml', 'system_ext/etc/vintf/manifest/*.xml')]
        matrix = [f'{s}/etc/vintf/compatibility_matrix.{level}.xml', s + '/etc/vintf/compatibility_matrix.device.xml',
                  *self.find('product/etc/vintf/compatibility_matrix*.xml')]
        # assemble_vintf wants the values of a build; none of them is part of the comparison of interfaces.
        tool = ['env', 'POLICYVERS=30', 'PLATFORM_SEPOLICY_VERSION=0', 'PLATFORM_SEPOLICY_COMPAT_VERSIONS=34.0', 'FRAMEWORK_VBMETA_VERSION=1.0',
                self.bin + 'assemble_vintf', '-o']
        device = self.work + '/device.xml'
        for cmd in ((device, '-i', ':'.join([theirs, *sorted(glob.glob(etc + '/vintf/manifest/*.xml'))])),
                    ('/dev/null', '-i', ':'.join(matrix), '-c', device),
                    ('/dev/null', '-i', ':'.join(ours), '-c', etc + '/vintf/compatibility_matrix.xml')):
            rc, _, err = run(*tool, *cmd)
            if rc:
                break
        self.row(rc == 0, 'interfaces match the vendor', ' '.join(err.splitlines()[-3:])[-300:] if rc else 'level ' + level)

    def manifest(self, apk):
        """The package name and the permissions it requests on this Android version."""
        pk, use = None, set()
        for l in run(self.bin + 'aapt2', 'dump', 'permissions', apk)[1].splitlines():
            if l.startswith('package: '):
                pk = l[9:].strip()
            m = re.match(r"uses-permission(?:-sdk-23)?: name='([^']+)'(.*)", l)
            if m:
                x = re.search(r"maxSdkVersion='(\d+)'", m[2])
                if not x or int(x[1]) >= int(self.allp['ro.build.version.sdk']):
                    use.add(m[1])
        return pk, use

    @functools.cache
    def shared_user(self, apk):
        m = re.search(r'sharedUserId\([^)]*\)="([^"]+)"', run(self.bin + 'aapt2', 'dump', 'xmltree', '--file', 'AndroidManifest.xml', apk)[1])
        return m and m[1]

    @functools.cache
    def signers(self, apk):
        """SHA-256 of the certificates; empty if it cannot be verified as Android 14 or later does."""
        out = run(self.bin + 'apksigner', 'verify', '--print-certs', '--min-sdk-version', '34', apk)[1]
        return frozenset(re.findall(r'certificate SHA-256 digest: (\w+)', out))

    def privileged(self):
        """Privileged permissions (AppIdPermissionPolicy.kt). In enforce mode one missing entry stops the boot."""
        platform = self.system + '/framework/framework-res.apk'
        tree = run(self.bin + 'aapt2', 'dump', 'xmltree', '--file', 'AndroidManifest.xml', platform)[1]
        priv = set()
        for b in re.split(r'\n\s*E: ', tree):
            if b.startswith('permission '):
                nm = re.search(r':name\([^)]*\)="([^"]+)"', b)
                lv = re.search(r':protectionLevel\([^)]*\)=(0x[0-9a-f]+|\d+)', b)
                if nm and lv and int(lv[1], 0) & 0x10:
                    priv.add(nm[1])
        self.row(len(priv) > 300, 'privileged permissions read', str(len(priv)))

        def allow(d):
            a = collections.defaultdict(set)
            for f in glob.glob(d + '/etc/permissions/*.xml') + glob.glob(d + '/etc/sysconfig/*.xml'):
                t = re.sub(r'<!--.*?-->', '', text(f), flags=re.S)
                for b in re.finditer(r'<privapp-permissions\s[^>]*?package\s*=\s*"([^"]+)"[^>]*>(.*?)</privapp-permissions>', t, re.S):
                    a[b[1]] |= set(re.findall(r'<(?:deny-)?permission\s+name\s*=\s*"([^"]+)"', b[2]))
            return a

        parts = dict(self.parts)
        if self.vendor:
            parts['vendor'] = os.path.abspath(self.vendor + '/../..')
        else:
            self.skip('VENDOR not set', "vendor's apps allowlisted")
        apexes = {os.path.basename(d): d for d in sorted(glob.glob(self.apex + '/*'))}
        dirs = [*parts.values(), *apexes.values()]
        list(self.pool.map(self.shared_user, [apk for d in dirs for apk in glob.glob(d + '/app/*/*.apk')]))   # read them at once, for below
        users = set(self.pool.map(self.shared_user, [apk for d in dirs for apk in glob.glob(d + '/priv-app/*/*.apk')])) - {None}
        users |= {'android.uid.' + u for u in 'system phone log nfc bluetooth shell se networkstack uwb'.split()}   # PackageManagerService.java

        def candidates(d):
            """priv-app and framework, and apps that share a user with one of them unless they have the platform key."""
            yield from sorted(glob.glob(d + '/priv-app/*/*.apk') + [f for f in glob.glob(d + '/framework/*.apk') if not f.endswith('/framework-res.apk')])
            for apk in sorted(glob.glob(d + '/app/*/*.apk')):
                if self.shared_user(apk) in users and (not self.signers(apk) or self.signers(apk) != self.signers(platform)):
                    yield apk
        system, missing = allow(self.system), 0
        lists = {n: allow(d) for n, d in (*parts.items(), *apexes.items())}
        apps = [(n, apk) for n, d in (*parts.items(), *apexes.items()) for apk in candidates(d)]
        for (n, apk), (pk, use) in zip(apps, self.pool.map(self.manifest, [apk for _, apk in apps])):
            m = sorted((use & priv) - lists[n][pk] - (system[pk] if n in apexes else set()))
            if not pk or m:
                missing += 1
                print(f'      {n} {pk} {os.path.basename(apk)}: {" ".join(m) or "not readable"}')
        self.row(len(apps) > 60 and not missing, 'privileged apps allowlisted', f'{len(apps)} apps, {missing} with missing entries')

    def signatures(self):
        test = {}
        for pem in glob.glob(self.tree + '/build/make/target/product/security/*.x509.pem'):
            out = run('openssl', 'x509', '-in', pem, '-noout', '-fingerprint', '-sha256')[1]
            test[out.split('=')[-1].strip().replace(':', '').lower()] = os.path.basename(pem)[:-9]
        self.row(len(test) > 5, 'public test keys read', str(len(test)))
        apks = sorted(self.find('**/*.apk', '**/*.apex', '**/*.capex') + glob.glob(self.packed + '/*') + glob.glob(self.apex + '/**/*.apk', recursive=True))
        found = dict(zip(apks, self.pool.map(self.signers, apks)))
        by_key, hit, unread = collections.defaultdict(set), [], []
        for apk, certs in found.items():
            name = os.path.basename(apk)
            if not certs:
                unread.append(name)
            for x in certs:
                by_key[x].add(name)
                if x in test and 'cts.shim' not in apk:   # prebuilt by AOSP, the same on every device
                    hit.append(f'{name} ({test[x]})')
        self.row(not hit, 'no public test keys', ' '.join(hit))
        # The build repacks microG's presigned files, which drops their v2 signature.
        repacked = [n for n in unread if n in ('GmsCore.apk', 'FakeStore.apk')]
        unread = [n for n in unread if n not in repacked]
        self.row(not unread, 'signatures valid', ' '.join(unread) or f'{len(apks) - len(repacked)} apps and APEX files')
        if repacked:
            self.info('no v2 signature, not verified', ' '.join(repacked))
        plat = [names for names in by_key.values() if 'Shell.apk' in names]
        same = ['TeleService.apk', 'Settings.apk', 'T2eKeyboard.apk', 'OpenPhysicalKeyboard.apk', 'OpenMediatekIms.apk', 'framework-res.apk']
        other = [a for a in same if not any(a in names for names in plat)]
        self.row(not other, 'platform key shared', 'different: ' + ' '.join(other) if other else '')
        self.info('apps with a key of their own', ' '.join(sorted(min(a) for a in by_key.values() if len(a) == 1 and min(a).endswith('.apk'))))

    def verified(self, image):
        """The SHA-1 of the public key in the footer of an image with a valid signature and hash tree, else None."""
        rc, out, _ = run(*self.avb, 'verify_image', '--image', image)
        key = re.search(r'Public key \(sha1\):\s+(\w+)', run(*self.avb, 'info_image', '--image', image)[1])
        return key[1] if rc == 0 and re.search(r'Successfully verified .*hashtree', out) and key else None

    def footer(self, key):
        public = set()
        for pem in glob.glob(self.tree + '/external/avb/test/data/testkey_rsa*.pem'):
            if run(*self.avb, 'extract_public_key', '--key', pem, '--output', self.work + '/k')[0] == 0:
                public.add(hashlib.sha1(blob(self.work + '/k')).hexdigest())
        self.row(key is not None, 'verity footer matches the image')
        self.row(bool(key) and bool(public) and key not in public, 'own key on the verity footer')

    def payload_keys(self):
        """apexd accepts a payload only if its key is the one in the APEX file."""
        roots = [self.tree + '/' + d for d in 'art bionic external/conscrypt frameworks hardware packages system'.split()]
        found = run('find', *roots, '-maxdepth', '6', '-name', '*pubkey', '-type', 'f')[1].splitlines()
        public = {blob(f) for f in found}
        packed = sorted(glob.glob(self.packed + '/*.apex'))

        def payload(f):
            """Whether the payload has the key of the file, and whether that key is public."""
            with tempfile.TemporaryDirectory(dir=self.work) as tmp, zipfile.ZipFile(f) as z:
                key = z.read('apex_pubkey')
                return self.verified(z.extract('apex_payload.img', tmp)) == hashlib.sha1(key).hexdigest(), key in public
        result = {os.path.basename(f)[:-5]: r for f, r in zip(packed, self.pool.map(payload, packed))}
        wrong, known = [n for n, r in result.items() if not r[0]], [n for n, r in result.items() if r[1]]
        self.row(bool(packed) and not wrong, 'APEX payloads match their keys', ' '.join(wrong) or str(len(packed)))
        self.row(bool(public), 'public payload keys read', str(len(public)))
        self.row(not known, 'own keys on the APEX payloads', f'{len(known)} of {len(packed)} public, see docs/build.md: ' + ' '.join(known) if known else '')

    def summary(self, sha256):
        word, status = ('FAILED', 1) if self.failed else ('INCOMPLETE', 3) if self.skipped else ('PASSED', 0)
        for what, names in ('failed', self.failed), ('skipped', self.skipped), ('warnings', self.warned):
            print(f'{len(names)} {what}' + (': ' + ', '.join(names) if names else ''))
        print(f'{word}  sha256 {sha256}')
        return status


def main():
    image, sha256, work = sys.argv[1:]
    env = os.environ
    c = Check(work, env['TREE'], env['VENDOR'])

    def state():
        s = os.stat(image)
        return s.st_ino, s.st_size, s.st_mtime_ns
    before = state()
    sys.stdout.reconfigure(line_buffering=True)
    c.info('system.img', f'{before[1] / 2**30:.2f} GiB')
    os.symlink(image, work + '/system.img')   # avbtool looks for a file with the name of the partition
    key = None if env['FAST'] else c.pool.submit(c.verified, work + '/system.img')
    c.unpack(image)
    if c.failed:
        sys.exit(c.summary(sha256))
    c.properties()
    c.product()
    c.native_code()
    c.files()
    c.closed_app()
    c.notices()
    c.overlays()
    c.calls()
    c.key_handlers()
    c.selinux()
    c.vendor_interfaces()
    c.privileged()
    if env['FAST']:
        c.skip('FAST is set', 'signatures', 'verity footer', 'APEX payload keys')
    else:
        c.signatures()
        c.footer(key.result())
        c.payload_keys()
    c.row(state() == before, 'image unchanged during the checks')
    sys.exit(c.summary(sha256))


if __name__ == '__main__':
    main()
