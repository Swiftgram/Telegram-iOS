import contextlib
import datetime
import io
import plistlib
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'ci/zxcgram'))
sys.path.insert(0, str(ROOT / 'build-system/Make'))

import configuration
import fake_profile
import sideload_ipa

SECRETS = {'TELEGRAM_API_ID': '12345', 'TELEGRAM_API_HASH': '0123456789abcdef' * 2}


class ConfigurationTests(unittest.TestCase):
    def test_has_every_key_make_reads(self):
        from BuildConfiguration import build_configuration_from_json
        import json
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / 'configuration.json'
            path.write_text(json.dumps(configuration.configuration(SECRETS)))
            with contextlib.redirect_stdout(io.StringIO()) as output:
                result = build_configuration_from_json(str(path))
        self.assertEqual(output.getvalue(), '')
        self.assertEqual(result.bundle_id, 'app.zxcgram.ios')

    def test_rejects_bad_secrets_without_printing_them(self):
        for key, value in [('TELEGRAM_API_ID', ''), ('TELEGRAM_API_ID', '9999999999'), ('TELEGRAM_API_HASH', 'secret"value')]:
            with self.assertRaises(ValueError) as caught:
                configuration.configuration({**SECRETS, key: value})
            if value:
                self.assertNotIn(value, str(caught.exception))


class FakeProfileTests(unittest.TestCase):
    @unittest.skipIf(sys.platform == 'win32', 'Make.py cannot find openssl on Windows')
    def test_make_accepts_the_profile(self):
        from BuildConfiguration import DirectoryCodesigningSource
        with tempfile.TemporaryDirectory() as temporary:
            output = Path(temporary) / 'codesigning'
            destination = Path(temporary) / 'destination'
            destination.mkdir()
            fake_profile.prepare(ROOT / 'build-system/fake-codesigning', output, configuration.BUNDLE_ID)
            source = DirectoryCodesigningSource(str(output), configuration.TEAM_ID, configuration.BUNDLE_ID)
            self.assertEqual(source.resolve_aps_environment(), 'production')
            source.copy_profiles_to_destination(str(destination))
            self.assertEqual([path.name for path in destination.iterdir()], ['Telegram.mobileprovision'])
            profile = fake_profile.read_profile((destination / 'Telegram.mobileprovision').read_bytes())
            self.assertTrue((output / 'certs/SelfSigned.p12').is_file())
        self.assertEqual(profile['Entitlements']['application-identifier'], 'C67CF9S4VU.app.zxcgram.ios')
        self.assertEqual(profile['Entitlements']['com.apple.security.application-groups'], ['group.app.zxcgram.ios'])
        self.assertGreater(profile['ExpirationDate'], datetime.datetime.now() + datetime.timedelta(days=300))
        self.assertEqual(len(profile['DeveloperCertificates']), 1)
        self.assertNotIn('ph.telegra.Telegraph', str(profile['Entitlements']))


class IpaTests(unittest.TestCase):
    def ipa(self, extra=(), **info):
        info = {'CFBundleIdentifier': 'app.zxcgram.ios', 'CFBundleSupportedPlatforms': ['iPhoneOS'], 'CFBundleExecutable': 'Swiftgram', **info}
        data = io.BytesIO()
        with zipfile.ZipFile(data, 'w') as archive:
            archive.writestr('Payload/Swiftgram.app/Info.plist', plistlib.dumps(info))
            archive.writestr('Payload/Swiftgram.app/Swiftgram', b'x')
            for name in extra:
                archive.writestr(name, b'x')
        return data

    def test_accepts_the_app(self):
        sideload_ipa.check_ipa(self.ipa(), 'app.zxcgram.ios')

    def test_rejects_wrong_builds(self):
        for ipa in [self.ipa(CFBundleIdentifier='ph.telegra.Telegraph'),
                    self.ipa(CFBundleSupportedPlatforms=['iPhoneSimulator']),
                    self.ipa(CFBundleExecutable='Other'),
                    self.ipa(extra=['Payload/Swiftgram.app/PlugIns/Share.appex/Info.plist'])]:
            with self.assertRaises(ValueError):
                sideload_ipa.check_ipa(ipa, 'app.zxcgram.ios')

    @unittest.skipUnless(sys.platform == 'darwin', 'needs codesign')
    def test_signs_with_the_app_group_only(self):
        with tempfile.TemporaryDirectory() as temporary:
            source, output = Path(temporary) / 'in.ipa', Path(temporary) / 'out.ipa'
            data = self.ipa()
            with zipfile.ZipFile(data, 'a') as archive:
                archive.writestr('Payload/Swiftgram.app/embedded.mobileprovision', b'x')
            source.write_bytes(data.getvalue())
            with tempfile.TemporaryDirectory() as unpacked:
                # codesign wants a real Mach-O.
                subprocess.run(['ditto', '-x', '-k', source, unpacked], check=True)
                binary = Path(unpacked) / 'Payload/Swiftgram.app/Swiftgram'
                subprocess.run(['clang', '-x', 'c', '-', '-o', binary], input=b'int main(void) { return 0; }', check=True)
                source.unlink()
                subprocess.run(['ditto', '-c', '-k', '--norsrc', unpacked, source], check=True)
            sideload_ipa.sign(source, output, 'app.zxcgram.ios', 'C67CF9S4VU')
            sideload_ipa.check_ipa(output, 'app.zxcgram.ios')
            with zipfile.ZipFile(output) as archive:
                self.assertNotIn('Payload/Swiftgram.app/embedded.mobileprovision', archive.namelist())


if __name__ == '__main__':
    unittest.main()
