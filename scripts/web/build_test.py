"""Build the authenticated web client against the test project only."""
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
TEST_URL = 'https://wtrelwtztkddfktrfdpb.supabase.co'


def test_config(key):
    if not re.fullmatch(r'sb_publishable_[a-zA-Z0-9_-]+', key):
        raise ValueError('Se requiere la clave publicable de Pruebas.')
    return {
        'APP_CHANNEL': 'beta',
        'SUPABASE_URL': TEST_URL,
        'SUPABASE_PUBLISHABLE_KEY': key,
        'SUPABASE_EXISTING_SCHEMA': True,
        'SUPABASE_GOOGLE_ENABLED': False,
    }


def main():
    config = test_config(os.environ.get('SUPABASE_TEST_PUBLISHABLE_KEY', '').strip())
    with tempfile.TemporaryDirectory() as directory:
        path = Path(directory) / 'defines.json'
        path.write_text(json.dumps(config), encoding='utf8')
        subprocess.run([
            'flutter', 'build', 'web', '--release', '--no-web-resources-cdn',
            '--base-href', '/app/', '--no-wasm-dry-run', f'--dart-define-from-file={path}',
        ], cwd=ROOT, check=True)


if __name__ == '__main__':
    main()
