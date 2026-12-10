"""Build the consult-only SENASICA index from the three reviewed CSVs."""
import argparse
import base64
import csv
import gzip
import json
import re
from collections import defaultdict
from pathlib import Path

p = argparse.ArgumentParser()
for label in ('octubre', 'grupo_i', 'biologicos', 'output'):
    p.add_argument(label, type=Path)
a = p.parse_args()
products = defaultdict(list)
ingredients = defaultdict(set)
expected = [
    '198c7f2182ca7881d61143077e5913c3e9bcd0afd81f0c5ab86c454bc22dc874',
    '4ffd9d720360240ddca6878b70bae9d8295f93f9ef2d11561abc5f5461c1ca5a',
    '73b6c0a85c844e448156e9d97a1a03e139f73a25872fb436f6d78879a5772a9e',
]
def literal(value):
    return ' '.join(value.replace('(cid:10)', ' ').split())
for edition, file in enumerate((a.octubre, a.grupo_i, a.biologicos)):
    with file.open(encoding='utf-8-sig', newline='') as stream:
        for row in csv.DictReader(stream):
            if row['fuente_sha256'] != expected[edition]:
                raise ValueError('El CSV no corresponde a la edición esperada')
            group = edition == 1
            if group:
                reg = row['registro_extraido']
                name = row['nombre_producto_original']
                holder = row['razon_social_original']
                species = ''
                page = row['pagina']
                flag = row['alertas_extraccion']
            else:
                reg = row['registro_sanitario_literal']
                if edition == 0 and not row['registro_clave_cotejo']:
                    continue
                name = row['producto_literal']
                holder = row['razon_social_literal']
                species = row['especies_autorizadas_literal']
                page = row['pagina_pdf']
                flag = row['alertas_revision']
            compact = re.sub(r'[-\s–]', '', reg.upper())
            if not re.fullmatch('[A-Z][0-9]{7,9}', compact) or not literal(name):
                continue
            if 'SON ACTUALIZACIONES' in name.upper():
                continue
            observation = [literal(name), literal(holder), literal(species),
                           edition, int(page), int(row['fila_tabla']), bool(flag), literal(reg)]
            products[compact].append(observation)
            if group and not flag:
                ingredient = literal(row['principio_activo_original'])
                if ingredient:
                    ingredients[ingredient].add(compact)
data = {'version': 1, 'products': sorted(products.items()),
        'ingredients': [(name, sorted(ids)) for name, ids in sorted(ingredients.items())]}
raw = json.dumps(data, ensure_ascii=False, separators=(',', ':')).encode()
encoded = base64.b64encode(gzip.compress(raw, mtime=0)).decode()
parts = [encoded[i:i+56000] for i in range(0, len(encoded), 56000)]
a.output.mkdir(parents=True, exist_ok=True)
for old in a.output.glob('senasica_registry_v1.part*.txt'):
    old.unlink()
for i, part in enumerate(parts):
    (a.output/f'senasica_registry_v1.part{i}.txt').write_text(part, encoding='ascii')
(a.output/'senasica_registry_v1.manifest.json').write_text(
    json.dumps({'version': 1, 'parts': len(parts), 'products': len(products),
                'ingredients': len(ingredients), 'source_sha256': expected}, indent=2)+'\n')
print(len(products), len(ingredients), len(parts), len(encoded))
