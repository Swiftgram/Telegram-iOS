#!/usr/bin/env python3
"""Checks the built IPA and signs it ad hoc with the only entitlements a sideloading tool can grant.

AltStore, SideStore and Sideloadly read the app group from the binary's entitlements and register it. The build's own
entitlements also ask for push, CarPlay and others that a free Apple ID cannot have. Runs on macOS.

The approach follows ci/ayugram_sideload.py of mapix3/AyuGram-iOS (GPL-2.0).
"""
import argparse
import hashlib
import plistlib
import re
import subprocess
import tempfile
import zipfile
from pathlib import Path


def entitlements(bundle_id, team_id):
    return {
        'application-identifier': team_id + '.' + bundle_id,
        'com.apple.developer.team-identifier': team_id,
        'com.apple.security.application-groups': ['group.' + bundle_id],
    }


DISPLAY_NAME = 'zxcgram'
URL_SCHEME = 'zxcgram'
ALTERNATE_ICONS = {'ZXCDemon', 'ZXCZ', 'ZXCGhost', 'ZXCJet', 'ZXCStar'}
FONT_FILES = ('CorrectionTape.ttf', 'CorrectionTape-License.txt')


def check_brand(info):
    if info.get('CFBundleDisplayName') != DISPLAY_NAME:
        raise ValueError('unexpected name: {}'.format(info.get('CFBundleDisplayName')))
    if not any(URL_SCHEME in item.get('CFBundleURLSchemes', []) for item in info.get('CFBundleURLTypes', [])):
        raise ValueError('the URL scheme is not registered')
    icons = info.get('CFBundleIcons', {})
    if 'CFBundlePrimaryIcon' not in icons or set(icons.get('CFBundleAlternateIcons', {})) != ALTERNATE_ICONS:
        raise ValueError('unexpected icons')
    if FONT_FILES[0] not in info.get('UIAppFonts', []):
        raise ValueError('the font is not registered')


def check_ipa(path, bundle_id):
    """Raises ValueError unless `path` is a device build of the app without extensions. Returns its Info.plist."""
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        plists = [name for name in names if re.fullmatch(r'Payload/[^/]+\.app/Info\.plist', name)]
        if len(plists) != 1:
            raise ValueError('expected exactly one app in the IPA')
        info = plistlib.loads(archive.read(plists[0]))
        app = plists[0][:-len('Info.plist')]
        if info.get('CFBundleIdentifier') != bundle_id:
            raise ValueError('unexpected bundle id: {}'.format(info.get('CFBundleIdentifier')))
        if info.get('CFBundleSupportedPlatforms') != ['iPhoneOS']:
            raise ValueError('not a device build')
        if app + info['CFBundleExecutable'] not in names:
            raise ValueError('the executable is missing')
        if any('.appex/' in name for name in names):
            raise ValueError('the IPA contains app extensions')
        for name in FONT_FILES:
            if app + name not in names:
                raise ValueError('{} is missing'.format(name))
        return info


def run(*args, capture=False):
    return subprocess.run([str(arg) for arg in args], check=True, stdout=subprocess.PIPE if capture else None).stdout


def nested_code(app):
    """Frameworks and dylibs, the deepest first: a container is signed after the code inside it."""
    code = [path for path in app.rglob('*') if path.suffix == '.framework' or (path.suffix == '.dylib' and path.is_file())]
    return sorted(code, key=lambda path: len(path.parts), reverse=True)


def sign(ipa, output, bundle_id, team_id):
    expected = entitlements(bundle_id, team_id)
    with tempfile.TemporaryDirectory() as temporary:
        work = Path(temporary)
        run('ditto', '-x', '-k', ipa, work / 'ipa')
        app, = (work / 'ipa/Payload').glob('*.app')
        # The fake profile is of no use to an installer.
        (app / 'embedded.mobileprovision').unlink(missing_ok=True)
        for code in nested_code(app):
            run('codesign', '--force', '--sign', '-', '--timestamp=none', code)
        plist = work / 'app.entitlements'
        plist.write_bytes(plistlib.dumps(expected))
        run('codesign', '--force', '--sign', '-', '--timestamp=none', '--generate-entitlement-der', '--entitlements', plist, app)
        run('codesign', '--verify', '--deep', app)
        actual = plistlib.loads(run('codesign', '-d', '--entitlements', '-', '--xml', app, capture=True))
        if actual != expected:
            raise ValueError('unexpected entitlements: {}'.format(sorted(actual)))
        output.parent.mkdir(parents=True, exist_ok=True)
        output.unlink(missing_ok=True)
        run('ditto', '-c', '-k', '--norsrc', work / 'ipa', output.resolve())


if __name__ == '__main__':
    from configuration import BUNDLE_ID, TEAM_ID
    parser = argparse.ArgumentParser()
    parser.add_argument('ipa', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    check_ipa(args.ipa, BUNDLE_ID)
    sign(args.ipa, args.output, BUNDLE_ID, TEAM_ID)
    info = check_ipa(args.output, BUNDLE_ID)
    check_brand(info)
    print('{} {} ({})'.format(BUNDLE_ID, info['CFBundleShortVersionString'], info['CFBundleVersion']))
    print('sha256 ' + hashlib.sha256(args.output.read_bytes()).hexdigest())
