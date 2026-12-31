"""Checks of the tracked files: syntax, letter keys, no keys, packages or other binaries.

Usage: python3 scripts/test/test_repository.py
"""
import os
import re
import subprocess
import unittest
import xml.etree.ElementTree

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def read(name):
    with open(os.path.join(ROOT, name), 'rb') as f:
        return f.read()


class Repository(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        names = subprocess.run(['git', '-C', ROOT, 'ls-files', '-z'], check=True, capture_output=True, text=True).stdout.split('\0')
        cls.files = {n: read(n) for n in names if n and os.path.isfile(os.path.join(ROOT, n))}

    def test_shell_syntax(self):
        for name, data in self.files.items():
            m = re.match(rb'#!(?:/system)?/bin/(bash|sh)\n', data)
            if m:
                with self.subTest(name):
                    r = subprocess.run([m[1].decode(), '-n', os.path.join(ROOT, name)], capture_output=True, text=True)
                    self.assertEqual((r.returncode, r.stderr), (0, ''))

    def test_python_syntax(self):
        for name, data in self.files.items():
            if name.endswith('.py'):
                with self.subTest(name):
                    compile(data, name, 'exec')

    def test_xml(self):
        for name, data in self.files.items():
            if name.endswith('.xml'):
                with self.subTest(name):
                    xml.etree.ElementTree.fromstring(data)

    def test_letter_keys_are_equal(self):
        """Android puts titan2_elite.kcm over TitanKey.kcm, so both must have the same letters."""
        def letters(name):
            return dict(re.findall(r'^key ([A-Z]) \{\n(.*?)^\}', read('rom/vendor/t2e/' + name).decode(), re.M | re.S))
        ours = letters('input/TitanKey.kcm')
        self.assertEqual(len(ours), 26)
        self.assertEqual(ours, letters('keyboard/res/raw/titan2_elite.kcm'))

    def test_own_projects_are_pinned(self):
        manifest = xml.etree.ElementTree.fromstring(read('rom/type10_manifest.xml'))
        for project in manifest.iter('project'):
            with self.subTest(project.get('name')):
                self.assertRegex(project.get('revision'), r'^[0-9a-f]{40}$')

    def test_one_privacy_policy(self):
        """Settings and the setup assistant lead to the same page."""
        setting = re.search(r'ro\.lineagelegal\.url=(\S+)', read('rom/vendor/t2e/t2e.mk').decode())[1]
        self.assertIn(f'<b>{setting}</b>', read('rom/vendor/t2e/overlay/setupwizard/res/values/config.xml').decode())

    def test_patch_headers(self):
        """All patches carry one fixed date, and none names the version of git that wrote it."""
        for name, data in self.files.items():
            if name.endswith('.patch'):
                with self.subTest(name):
                    self.assertRegex(data, rb'\nDate: Thu, 1 Jan 2026 12:00:00 \+0000\n')
                    self.assertNotRegex(data, rb'\n-- ?\n+[\d.]+\s*$')

    def test_no_keys_or_packages(self):
        self.assertEqual([n for n, data in self.files.items() if b'\0' in data], [])
        for name, data in self.files.items():
            with self.subTest(name):
                self.assertNotRegex(name, r'\.(pem|pk8|jks|keystore|p12|avbpubkey|apk|apex|capex|img|zip)$')
                self.assertNotRegex(data, rb'-----BEGIN [A-Z ]*PRIVATE KEY-----|\nGIT binary patch\n')


if __name__ == '__main__':
    unittest.main()
