#!/usr/bin/env python3
"""Writes the Make.py configuration from the TELEGRAM_API_ID and TELEGRAM_API_HASH environment variables."""
import json
import os
import re
import sys
from pathlib import Path

BUNDLE_ID = 'app.zxcgram.ios'
# The team of build-system/fake-codesigning; replaced when the IPA is signed on install.
TEAM_ID = 'C67CF9S4VU'


def configuration(env):
    api_id = env.get('TELEGRAM_API_ID', '').strip()
    api_hash = env.get('TELEGRAM_API_HASH', '').strip()
    # The messages must not contain the values.
    if not re.fullmatch(r'[1-9][0-9]{0,9}', api_id) or int(api_id) > 2147483647:
        raise ValueError('The TELEGRAM_API_ID secret is missing or malformed')
    if not re.fullmatch(r'[0-9a-f]{32}', api_hash):
        raise ValueError('The TELEGRAM_API_HASH secret is missing or malformed')
    return {
        'bundle_id': BUNDLE_ID,
        'api_id': api_id,
        'api_hash': api_hash,
        'team_id': TEAM_ID,
        'is_internal_build': 'false',
        'is_appstore_build': 'true',
        'appstore_id': '0',
        'app_specific_url_scheme': 'zxcgram',
        'premium_iap_product_id': '',
        'enable_siri': False,
        'enable_icloud': False,
        'sg_config': '',
    }


if __name__ == '__main__':
    try:
        data = configuration(os.environ)
    except ValueError as error:
        sys.exit('::error::' + str(error))
    path = Path(sys.argv[1])
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data), encoding='utf-8')
    path.chmod(0o600)
