#!/usr/bin/env python3
"""Prepares the codesigning directory for Make.py from build-system/fake-codesigning.

Make.py picks a profile by "<team>.<bundle id>", and the bundled fake profiles are for ph.telegra.Telegraph and have
expired. This retargets the app's one to our bundle id and renews its dates. The result only satisfies the build: the
IPA is signed again on install. The profile is wrapped in CMS by a throwaway key, since nothing checks who signed it.

The approach follows build-system/sg-mod/retarget-fake-profiles.py of gashikov/swiftgram-mod.
"""
import argparse
import datetime
import plistlib
import shutil
import subprocess
import tempfile
import uuid
from pathlib import Path

SOURCE_BUNDLE_ID = 'ph.telegra.Telegraph'


def read_profile(data):
    """The plist inside a .mobileprovision, whose CMS wrapper keeps it as plain text."""
    start = data.index(b'<?xml')
    return plistlib.loads(data[start:data.index(b'</plist>', start) + len(b'</plist>')])


def replace_bundle_id(value, bundle_id):
    if isinstance(value, str):
        return value.replace(SOURCE_BUNDLE_ID, bundle_id)
    if isinstance(value, list):
        return [replace_bundle_id(item, bundle_id) for item in value]
    if isinstance(value, dict):
        return {key: replace_bundle_id(item, bundle_id) for key, item in value.items()}
    return value


def retarget(profile, bundle_id, now):
    result = replace_bundle_id({key: value for key, value in profile.items() if key != 'DER-Encoded-Profile'}, bundle_id)
    result['UUID'] = str(uuid.uuid4())
    result['CreationDate'] = now
    result['ExpirationDate'] = now + datetime.timedelta(days=365)
    return result


def wrap(plist_data, output):
    with tempfile.TemporaryDirectory() as temporary:
        work = Path(temporary)
        (work / 'profile.plist').write_bytes(plist_data)
        (work / 'req.cnf').write_text('[req]\ndistinguished_name = dn\nprompt = no\n[dn]\nCN = zxcgram throwaway\n')
        subprocess.run(['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '2', '-config', 'req.cnf',
                        '-keyout', 'key.pem', '-out', 'cert.pem'], cwd=work, check=True, stderr=subprocess.DEVNULL)
        subprocess.run(['openssl', 'smime', '-sign', '-binary', '-nodetach', '-outform', 'DER', '-signer', 'cert.pem',
                        '-inkey', 'key.pem', '-in', 'profile.plist', '-out', 'profile.der'], cwd=work, check=True)
        shutil.copyfile(work / 'profile.der', output)


def prepare(source, output, bundle_id):
    (output / 'profiles').mkdir(parents=True, exist_ok=True)
    shutil.copytree(source / 'certs', output / 'certs', dirs_exist_ok=True)
    profile = read_profile((source / 'profiles/Telegram.mobileprovision').read_bytes())
    now = datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None, microsecond=0)
    wrap(plistlib.dumps(retarget(profile, bundle_id, now)), output / 'profiles/Telegram.mobileprovision')


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--source', type=Path, default=Path('build-system/fake-codesigning'))
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--bundle-id', required=True)
    args = parser.parse_args()
    prepare(args.source, args.output, args.bundle_id)
