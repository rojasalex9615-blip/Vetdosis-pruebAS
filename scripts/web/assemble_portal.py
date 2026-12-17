"""Combine an Astro build and a Flutter JS build at /app/ in a new directory."""
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit
import argparse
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


def assemble(promo, app, out):
    if '<base href="/app/">' not in (app / 'index.html').read_text():
        raise ValueError('Compila Flutter con --base-href /app/')
    if out.exists() and any(out.iterdir()):
        raise ValueError('El destino debe estar vacío')
    shutil.copytree(promo, out, dirs_exist_ok=True)
    shutil.copytree(app, out / 'app', ignore=shutil.ignore_patterns('*.symbols'))
    pages = {}
    for route in ['/', '/mapa/', '/app/']:
        page = Links()
        page.feed((out / route.lstrip('/') / 'index.html').read_text())
        pages[route] = page
    for route in ['/', '/mapa/']:
        page = pages[route]
        for action in ['ingresar', 'registro']:
            if '/app/?acceso=' + action not in page.links:
                raise ValueError(f'Falta {action} en {route}')
        for link in page.links:
            uri = urlsplit(link)
            if uri.scheme or uri.netloc:
                continue
            target = uri.path or route
            if not (out / target.lstrip('/')).exists():
                raise ValueError(link)
            if uri.fragment and uri.fragment not in pages[target].ids:
                raise ValueError(link)
    for name in ['main.dart.js', 'flutter_bootstrap.js', 'canvaskit/canvaskit.wasm']:
        if not (out / 'app' / name).is_file():
            raise ValueError(name)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--promo', type=Path, default=Path('site/dist'))
    parser.add_argument('--app', type=Path, default=Path('build/web'))
    parser.add_argument('--out', type=Path, default=Path('build/portal'))
    assemble(**vars(parser.parse_args()))
