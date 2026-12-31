"""Offline tests of check-user-image.sh and user_image.py with small synthetic images.

Usage: python3 scripts/test/test_user_image.py
"""
import contextlib
import gzip
import hashlib
import importlib.util
import io
import os
import subprocess
import tempfile
import unittest
import unittest.mock
import zipfile

BRINGUP = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'bringup')
spec = importlib.util.spec_from_file_location('user_image', os.path.join(BRINGUP, 'user_image.py'))
user_image = importlib.util.module_from_spec(spec)
spec.loader.exec_module(user_image)

FINGERPRINT = 'google/product/device:17/ID/1:user/release-keys'
PROPS = {
    'build.prop': {
        'ro.build.type': 'user', 'ro.system.build.type': 'user', 'ro.debuggable': '0', 'ro.force.debuggable': '0', 'ro.secure': '1',
        'ro.adb.secure': '1', 'ro.build.tags': 'release-keys', 'ro.build.fingerprint': FINGERPRINT, 'ro.system.build.fingerprint': FINGERPRINT},
    'system_ext/etc/build.prop': {'ro.system_ext.build.type': 'user', 'ro.system_ext.build.fingerprint': FINGERPRINT},
    'product/etc/build.prop': {'ro.product.build.type': 'user', 'ro.product.build.fingerprint': FINGERPRINT},
}


class UserImage(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.tmp = tmp.name
        self.check = self.new()

    def new(self, **options):
        return user_image.Check(self.tmp, self.tmp + '/tree', **options)

    def write(self, name, data=b''):
        path = os.path.join(self.tmp, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, 'wb') as f:
            f.write(data if isinstance(data, bytes) else data.encode())
        return path

    def archive(self, name, **files):
        with zipfile.ZipFile(self.write(name), 'w', zipfile.ZIP_DEFLATED) as z:
            for n, data in files.items():
                z.writestr(n, data)

    def output(self, call, *args):
        """Run a check; return its result and what it printed."""
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            result = call(*args)
        return result, out.getvalue()

    def properties(self, change=None):
        for f, props in PROPS.items():
            self.write('root/system/' + f, '# comment\n' + ''.join(f'{k}={v}\n' for k, v in {**props, **(change or {}).get(f, {})}.items() if v))
        check = self.new()
        self.output(check.properties)
        return check.failed

    def test_properties(self):
        self.assertEqual(self.properties(), [])
        self.assertEqual(self.properties({'system_ext/etc/build.prop': {'ro.adb.secure': '0'}}), ['ro.adb.secure'])
        self.assertEqual(self.properties({'build.prop': {'ro.debuggable': ''}}), ['ro.debuggable'])

    def test_build_computer(self):
        date = 'Fri Jan  1 12:00:00 {} 2027'
        good = {'ro.build.date': date.format('UTC'), 'ro.build.date.utc': '1798804800', 'ro.build.user': 'builder', 'ro.build.host': 'localhost'}
        self.assertEqual(self.properties({'build.prop': good}), [])
        for change in {'ro.build.date': date.format('XST')}, {'ro.build.user': 'someone'}, {'ro.build.host': 'somewhere'}:
            with self.subTest(change):
                self.assertEqual(self.properties({'build.prop': {**good, **change}}), ['nothing about the build computer'])
        self.assertEqual(self.properties({'product/etc/build.prop': {'ro.product.build.date': date.format('XST')}}),
                         ['nothing about the build computer'])

    def test_every_fingerprint_is_required(self):
        for f, props in PROPS.items():
            for k in props:
                if k.endswith('fingerprint'):
                    for value in '', FINGERPRINT.replace('release-keys', 'test-keys'), FINGERPRINT.replace(':user/', ':userdebug/'):
                        with self.subTest(k, value=value):
                            self.assertEqual(self.properties({f: {k: value}}), ['fingerprints'])

    def trial(self, files, call, **options):
        """The checks that fail in an image with these files."""
        self.tmp = tempfile.mkdtemp(dir=self.tmp)
        for name, data in files.items():
            self.write('root/system/' + name, data)
        check = self.new(**options)
        self.output(call, check)
        return check.failed

    def test_product(self):
        def call(check):
            check.allp = dict(props)
            check.product()
        safe = {'ro.config.crashrecovery.disable_factory_reset': 'true'}
        stock = {'ro.product.product.' + k: v for k, v in user_image.STOCK.items()}
        props = {'ro.build.flavor': 'lineage_titan2elite-user', **safe, **stock}
        self.assertEqual(self.trial({}, call), [])
        props['ro.product.product.model'] = 'Titan 2 Elite'
        self.assertEqual(self.trial({}, call), ['teed gets the stock names'])
        props = {'ro.build.flavor': 'lineage_titan2elite-user', **stock}
        self.assertEqual(self.trial({}, call), ['no offer to erase after crashes'])
        props = {'ro.build.flavor': 'other-user', **safe, **stock}
        self.assertEqual(self.trial({}, call), ['known product'])

    def test_32_bit_self_test(self):
        name = 'service programs exist'
        service = {'etc/init/hw/init.rc': 'service boringssl_self_test32 /system/bin/boringssl_self_test32\n'}
        self.assertNotIn(name, self.trial(service, user_image.Check.files))
        self.assertIn(name, self.trial({**service, 'etc/init/hw/init.zygote64_32.rc': ''}, user_image.Check.files))
        self.assertIn(name, self.trial({'etc/init/a.rc': 'service a /system/bin/a\n'}, user_image.Check.files))

    def test_vendor_interfaces(self):
        zygote, match = "files for the vendor's zygote", 'interfaces match the vendor'
        self.assertEqual(self.trial({}, user_image.Check.vendor_interfaces), [])   # skipped
        vendor = self.tmp + '/vendor'
        self.write('vendor/etc/vintf/manifest.xml', '<manifest version="7.0" type="device" target-level="8">')
        self.write('vendor/build.prop', 'ro.zygote=zygote64_32\nro.zygote=zygote64\n')
        tool = self.write('tree/out/host/linux-x86/bin/assemble_vintf')
        os.chmod(tool, 0o755)
        tree = self.tmp + '/tree'
        rc = {f'etc/init/hw/init.{x}zygote64.rc': '' for x in ('', 'boringssl.')}

        def call(check):
            check.bin = tree + '/out/host/linux-x86/bin/'
            check.vendor_interfaces()
        for status in 0, 1:
            self.write(os.path.relpath(tool, self.tmp), f'#!/bin/sh\nexit {status}\n')
            self.assertEqual(self.trial(rc, call, vendor=vendor + '/etc/selinux'), [match] * status)
        self.assertEqual(self.trial({}, call, vendor=vendor + '/etc/selinux'), [zygote, match])

    def closed_app(self, name, code):
        """What the check says about an image that holds one app with this code; empty if it passes."""
        work = tempfile.mkdtemp(dir=self.tmp)
        self.archive(f'{work}/{name}', **{'classes2.dex': code})
        check = user_image.Check(work)
        _, out = self.output(check.closed_app)
        return out if check.failed else ''

    def test_closed_app(self):
        self.assertEqual(self.closed_app('root/system/priv-app/Phone/Phone.apk', 'Lcom/android/phone/App; com.mediatek.ims'), '')
        for name in ('priv-app/ImsService/ImsService.apk', 'priv-app/ImsService/lib/arm64/a.so',
                     'etc/permissions/privapp-permissions-com.mediatek.ims.xml'):
            with self.subTest(name):
                self.assertNotEqual(self.closed_app('root/system/' + name, ''), '')
        for name in 'root/system/app/Other/Other.apk', 'root/system/framework/other.jar', 'apex/a/priv-app/Other/Other.apk':
            with self.subTest(name):
                self.assertIn(name, self.closed_app(name, 'Lcom/mediatek/ims/ImsService;'))

    def test_notices(self):
        def notice(*names):
            return gzip.compress(''.join(f'<file-name contentId="0" lib="a">/system/{n}</file-name>\n' for n in names).encode())

        def warned(files):
            self.tmp = tempfile.mkdtemp(dir=self.tmp)
            for name, data in files.items():
                self.write('root/system/' + name, data)
            check = self.new()
            self.output(check.notices)
            return check.warned
        files = {'bin/a': '', 'system_ext/bin/hw/b': '', 'product/app/C/C.apk': '', 'etc/d': '', 'etc/NOTICE.xml.gz': notice('bin/a')}
        name = 'programs without a licence text'
        self.assertEqual(warned(files), [name])
        files['product/etc/NOTICE.xml.gz'] = notice('system_ext/bin/hw/b')
        self.assertEqual(warned(files), [name])
        files['product/etc/NOTICE.xml.gz'] = notice('system_ext/bin/hw/b', 'product/app/C/C.apk')
        self.assertEqual(warned(files), [])

    def test_labels_of_the_closed_app(self):
        policy = {'system_ext/etc/selinux/system_ext_service_contexts': 'mwis u:object_r:radio_service:s0\n'}
        self.assertEqual(len(self.trial(policy, user_image.Check.closed_app)), 1)

    def test_overlays_fit(self):
        overlay, app = 'product/overlay/T2eAOverlay.apk', 'system_ext/app/A/A.apk'
        tool = self.write('tree/out/host/linux-x86/bin/aapt2', '''#!/bin/sh
case "$2 $*" in
    packagename*/A.apk) echo org.a ;;
    packagename*) echo org.b ;;
    xmltree*) echo '    A: http://schemas.android.com/apk/res/android:targetPackage(0x01010021)="org.a" (Raw: "org.a")' ;;
    resources*) cat "$3" ;;
esac
''')
        os.chmod(tool, 0o755)
        one, two = '    resource 0x7f010000 bool/one\n      () true\n', '    resource 0x7f010001 bool/two\n'

        def call(check):
            check.bin = os.path.dirname(tool) + '/'
            check.overlays()
        self.assertEqual(self.trial({overlay: one, app: one + two}, call), [])
        self.assertEqual(self.trial({overlay: one + two, app: one}, call), ['own overlays fit'])
        self.assertEqual(self.trial({overlay: one, 'system_ext/app/B/B.apk': one}, call), ['own overlays fit'])
        self.assertEqual(self.trial({app: one}, call), ['own overlays fit'])

    def test_calls(self):
        named, offer = 'calls over LTE use OpenMediatekIms', 'no offer of calls over Wi-Fi'

        def failed(props=(), wifi='false', **packages):
            def call(check):
                check.allp = dict(props)
                check.resources = lambda f: {
                    'string/config_ims_mmtel_package': f'\n      () "{packages[os.path.basename(f)[:-4]]}"\n',
                    'bool/config_device_wfc_ims_available': f'\n      () {wifi}\n'}
                check.calls()
            with unittest.mock.patch.object(user_image, 'run', lambda *cmd: (0, 'org.ours\n', '')):
                return self.trial({f'product/overlay/{n}.apk': '' for n in packages}, call)
        self.assertEqual(failed(ours='org.ours'), [])
        self.assertEqual(failed(ours='org.ours', other='com.mediatek.ims'), [named])
        self.assertEqual(failed(ours='com.mediatek.ims'), [named])
        self.assertEqual(failed(), [named])
        self.assertEqual(failed({'persist.dbg.wfc_avail_ovr': '1'}, ours='org.ours'), [offer])
        self.assertEqual(failed(wifi='true', ours='org.ours'), [offer])

    def test_key_handlers(self):
        listed, fit = 'key handlers listed', 'key handlers fit'
        method = "    #0              : (in La;)\n      name          : '%s'\n      type          : '%s'\n      access        : 0x0001 (PUBLIC%s)\n"
        handle = 'handleKeyEvent', '(Landroid/view/KeyEvent;)Landroid/view/KeyEvent;'
        good = ("    #0              : 'Lcom/android/internal/os/DeviceKeyHandler;'\n" + method % ('<init>', '(Landroid/content/Context;)V', ' CONSTRUCTOR')
                + method % (*handle, ''))
        libs, classes = map(list, zip(*user_image.KEY_HANDLERS))

        def failed(ours=good, interface=method % (*handle, ' ABSTRACT'), libs=libs, classes=classes):
            def call(check):
                found = {'com.android.internal.os.DeviceKeyHandler': interface, classes[0]: good, user_image.KEY_HANDLERS[1][1]: ours}
                check.overlaid = lambda _, name: libs if name.endswith('Libs') else classes
                check.dex_class = lambda _, name: found[name]
                check.key_handlers()
            return self.trial({}, call)
        self.assertEqual(failed(), [])
        self.assertEqual(failed(libs=libs[:1]), [listed])
        self.assertEqual(failed(classes=classes[:1]), [listed])
        self.assertEqual(failed(ours=''), [fit])
        self.assertEqual(failed(ours=good.replace('<init>', 'create')), [fit])
        self.assertEqual(failed(ours=good.replace('DeviceKeyHandler', 'KeyHandler')), [fit])
        self.assertEqual(failed(interface=method % ('handleKeyEvent', '(I)V', ' ABSTRACT')), [fit])
        self.assertEqual(failed(interface=''), [fit])

    def test_dex_class(self):
        tool = self.write('tree/prebuilts/sdk/tools/linux/bin/dexdump', '''#!/bin/sh
printf "Class #0            -\\n  Class descriptor  : 'La/B;'\\n  one\\n\\nClass #1            -\\n  Class descriptor  : 'La/C;'\\n  two\\n"
''')
        os.chmod(tool, 0o755)
        self.assertIn('  one\n', self.check.dex_class('a.jar', 'a.B'))
        self.assertNotIn('two', self.check.dex_class('a.jar', 'a.B'))
        self.assertEqual(self.check.dex_class('a.jar', 'a.D'), '')

    def test_summary(self):
        status, out = self.output(self.check.summary, 'f00d')
        self.assertEqual((status, out.splitlines()[-1]), (0, 'PASSED  sha256 f00d'))
        self.output(self.check.skip, 'why', 'one', 'two')
        status, out = self.output(self.check.summary, 'f00d')
        self.assertEqual(status, 3)
        self.assertIn('2 skipped: one, two', out)
        self.assertTrue(out.splitlines()[-1].startswith('INCOMPLETE  sha256 f00d'))
        self.output(self.check.row, False, 'three')
        status, out = self.output(self.check.summary, 'f00d')
        self.assertEqual(status, 1)
        self.assertTrue(out.splitlines()[-1].startswith('FAILED'))

    def test_no_policy_is_no_pass(self):
        self.output(self.check.selinux)
        self.assertEqual(self.check.failed, ['no permissive domains'])
        self.assertEqual(self.check.skipped, ['policy links with the vendor'])

    def test_signatures(self):
        for name in 'Shell', 'GmsCore', 'Broken':
            self.write(f'root/system/app/{name}/{name}.apk')
        self.check.signers = lambda apk: {'cert'} if apk.endswith('Shell.apk') else set()
        _, out = self.output(self.check.signatures)
        self.assertIn('FAIL  signatures valid                       Broken.apk\n', out)
        self.assertIn('INFO  no v2 signature, not verified          GmsCore.apk\n', out)
        self.assertIn('platform key shared', self.check.failed)

    def test_payload_keys(self):
        self.write('tree/system/apex/a.avbpubkey', 'public')
        self.archive('packed/own.apex', **{'apex_payload.img': 'own', 'apex_pubkey': 'own'})
        self.archive('packed/known.apex', **{'apex_payload.img': 'public', 'apex_pubkey': 'public'})

        def with_key(image):   # stands in for a payload signed with the key that it contains
            return hashlib.sha1(user_image.blob(image)).hexdigest()
        self.check.verified = with_key
        _, out = self.output(self.check.payload_keys)
        self.assertEqual(self.check.failed, ['own keys on the APEX payloads'])
        self.assertIn('1 of 2 public, see docs/build.md: known\n', out)
        os.remove(self.tmp + '/packed/known.apex')
        check = self.new()
        check.verified = with_key
        self.output(check.payload_keys)
        self.assertEqual(check.failed, [])
        self.archive('packed/other.apex', **{'apex_payload.img': 'somebody', 'apex_pubkey': 'own'})
        check = self.new()
        check.verified = with_key
        _, out = self.output(check.payload_keys)
        self.assertEqual(check.failed, ['APEX payloads match their keys'])
        self.assertIn('APEX payloads match their keys         other\n', out)
        self.assertEqual(sorted(os.listdir(self.tmp + '/packed')), ['other.apex', 'own.apex'])
        self.assertNotIn('apex_payload.img', os.listdir(self.tmp))

    def test_messages_of_debugfs(self):
        tool = self.write('tree/out/host/linux-x86/bin/debugfs_static')
        for message, failed in (('dump_file: Operation not permitted while changing ownership of a', False), ('a: Attempt to read block', True)):
            with self.subTest(message):
                self.write(tool, f'#!/bin/sh\necho "debugfs 1.47" >&2\necho "{message}" >&2\nmkdir -p "{self.tmp}/root/system"\n')
                os.chmod(tool, 0o755)
                check = self.new()
                self.output(check.unpack, 'image')
                self.assertEqual('image readable' in check.failed, failed)
                self.assertIn('APEX contents readable', check.failed)
                for d in 'root/system', 'root', 'apex', 'packed':
                    os.rmdir(os.path.join(self.tmp, d))

    def test_missing_tools_are_named_before_the_start(self):
        image = self.write('system.img')
        r = subprocess.run([BRINGUP + '/check-user-image.sh', image], capture_output=True, text=True,
                           env={**os.environ, 'TREE': self.tmp + '/tree', 'VENDOR': self.tmp + '/vendor'})
        self.assertEqual((r.returncode, r.stdout), (2, ''))
        for name in 'aapt2', 'dexdump', 'deapexer', 'secilc', 'avbtool.py', 'vendor_sepolicy.cil':
            self.assertIn(name, r.stderr)


if __name__ == '__main__':
    unittest.main()
