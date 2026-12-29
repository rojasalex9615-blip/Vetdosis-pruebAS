"""Combine an Astro build and a Flutter JS build at /app/ in a new directory."""
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
import argparse
import hashlib
import json
import shutil


class Links(HTMLParser):
    def __init__(self):
        super().__init__()
        self.links = set()
        self.ids = set()

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if 'id' in attrs:
            self.ids.add(attrs['id'])
        for attr in ['href', 'src']:
            if attr in attrs:
                self.links.add(attrs[attr])


def add_android(source, out):
    manifest = Path(__file__).resolve().parents[2] / 'site/src/android.json'
    for app in json.loads(manifest.read_text()):
        apk = (source / app['file']).read_bytes()
        if len(apk) != app['size'] or hashlib.sha256(apk).hexdigest() != app['sha256']:
            raise ValueError('APK distinta de la beta verificada: ' + app['file'])
        folder = out / 'android' / app['sha256']
        folder.mkdir(parents=True)
        size = 12 * 1024 * 1024
        for offset in range(0, len(apk), size):
            (folder / f'{offset}.bin').write_bytes(apk[offset:offset + size])


def assemble(promo, app, out, android):
    if '<base href="/app/">' not in (app / 'index.html').read_text():
        raise ValueError('Compila Flutter con --base-href /app/')
    if out.exists() and any(out.iterdir()):
        raise ValueError('El destino debe estar vacío')
    shutil.copytree(promo, out, dirs_exist_ok=True)
    shutil.copytree(app, out / 'app', ignore=shutil.ignore_patterns('*.symbols'))
    # Dedicated entry with the same Flutter bundle; the base stays /app/.
    confirm_dir = out / 'app' / 'confirmar-registro'
    confirm_dir.mkdir(exist_ok=True)
    confirmation_index = (out / 'app' / 'index.html').read_text()
    confirmation_index = confirmation_index.replace(
        '<head>', '<head>\n  <meta name="referrer" content="no-referrer">\n  <meta name="robots" content="noindex,nofollow">', 1)
    (confirm_dir / 'index.html').write_text(confirmation_index)
    add_android(android, out)
    pages = {}
    marketing = ['/', '/mapa/', '/en/', '/en/mapa/', '/herramientas/',
                 '/planes/', '/en/features/', '/en/plans/', '/ayuda/',
                 '/en/help/', '/demo/', '/en/demo/']
    continuation = [
        '/bienvenida/registro/', '/bienvenida/solicitud/',
        '/bienvenida/suscripcion/', '/bienvenida/cancelada/',
        '/en/welcome/registration/', '/en/welcome/interest/',
        '/en/welcome/review/', '/en/welcome/cancelled/',
    ]
    for route in marketing + continuation + ['/app/', '/app/confirmar-registro/']:
        page = Links()
        page.feed((out / route.lstrip('/') / 'index.html').read_text())
        pages[route] = page
    for route in marketing + continuation:
        page = pages[route]
        actions = ['ingresar', 'registro'] if route in marketing else ['ingresar']
        for action in actions:
            if not any(
                urlsplit(link).path == '/app/' and
                parse_qs(urlsplit(link).query).get('acceso') == [action]
                for link in page.links
            ):
                raise ValueError(f'Falta {action} en {route}')
        for link in page.links:
            uri = urlsplit(link)
            if uri.scheme or uri.netloc:
                continue
            target = uri.path or route
            if not (out / target.lstrip('/')).exists():
                raise ValueError(link)
            if uri.fragment:
                target_page = pages.get(target)
                if target_page is None or uri.fragment not in target_page.ids:
                    raise ValueError(link)
    for name in ['main.dart.js', 'flutter_bootstrap.js', 'canvaskit/canvaskit.wasm']:
        if not (out / 'app' / name).is_file():
            raise ValueError(name)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--android', required=True, type=Path)
    parser.add_argument('--promo', type=Path, default=Path('site/dist'))
    parser.add_argument('--app', type=Path, default=Path('build/web'))
    parser.add_argument('--out', type=Path, default=Path('build/portal'))
    assemble(**vars(parser.parse_args()))
