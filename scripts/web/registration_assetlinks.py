"""Generate Digital Asset Links for the QA package from a verified APK certificate.

Run only with the SHA-256 certificate fingerprint reported by apksigner verify
--print-certs on the actual signed QA APK; not its file SHA-256 or a debug key.
Do not publish a placeholder or a key that does not match the APK.
"""
import argparse
import json
from pathlib import Path
import re


def association(fingerprint):
    value = fingerprint.strip().replace(':', '').upper()
    if not re.fullmatch(r'[0-9A-F]{64}', value) or len(set(value)) == 1:
        raise ValueError('Se requiere SHA-256 real del certificado de la APK firmada')
    formatted = ':'.join(value[i:i+2] for i in range(0, 64, 2))
    return [{
        'relation': ['delegate_permission/common.handle_all_urls'],
        'target': {
            'namespace': 'android_app',
            'package_name': 'io.github.alexcore123r.vetdosis.beta',
            'sha256_cert_fingerprints': [formatted],
        },
    }]


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--cert-sha256', required=True)
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    target = args.output / '.well-known' / 'assetlinks.json'
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(json.dumps(association(args.cert_sha256), indent=2) + '\n')
