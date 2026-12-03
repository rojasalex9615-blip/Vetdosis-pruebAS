#!/usr/bin/env python3
"""Extract traceable documentary candidates from a veterinary pharmacology PDF.

No detected value is a clinically validated dose. Output contains verbatim evidence.
Requires PyMuPDF; pdfplumber is optional for table cell geometry.
"""
import argparse
import csv
import hashlib
import json
import os
from pathlib import Path
import re
import tempfile

import fitz

KINDS = ('table', 'figure', 'formula', 'pharmacology')
FIELDS = ('id', 'source_sha256', 'kind', 'physical_page', 'printed_page',
          'locator', 'text', 'context', 'values', 'units', 'flags', 'review_status')
DOSE = re.compile(r'(?i)\b(?:dosis|dose|mg|µg|mcg|UI|U\.I\.)\b')
VALUE_UNIT = re.compile(r'(?i)(?<!\w)(\d+(?:[.,]\d+)?(?:\s*[–-]\s*\d+(?:[.,]\d+)?)?)\s*(mg|µg|mcg|g|kg|mL|L|UI|U\.I\.|mg/kg|µg/kg|mcg/kg|mL/kg|mg/kg/h|mg/kg/día)?\b')
FORMULA = re.compile(r'(?i)(?:\b[A-Za-z][\w ]{0,25}\s*=\s*[^\n]{3,}|\b\w+\s*[×÷]\s*\w+\s*=\s*[^\n]+)')
PAGE_NUMBER = re.compile(r'^\s*(?:p[aá]g(?:ina)?\.?\s*)?(\d{1,4})\s*$' , re.I)


def atomic_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile('w', encoding='utf-8', dir=path.parent,
                                     delete=False) as f:
        json.dump(value, f, ensure_ascii=False, indent=2)
        f.write('\n')
        name = f.name
    os.replace(name, path)


def source_sha(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def printed_number(page):
    height = page.rect.height
    candidates = []
    for block in page.get_text('blocks'):
        x0, y0, x1, y1, text = block[:5]
        if y1 < height * .86 and y0 > height * .14:
            continue
        m = PAGE_NUMBER.fullmatch(text.strip())
        if m:
            candidates.append((abs((y0 + y1) / 2 - height), m.group(1)))
    return min(candidates)[1] if candidates else ''


def record(sha, kind, page_no, printed, locator, text, context, flags=()):
    text = ' '.join(text.split())
    context = ' '.join(context.split())[:600]
    matches = list(VALUE_UNIT.finditer(text))
    values = [m.group(1) for m in matches]
    units = [m.group(2) or '' for m in matches]
    found = set(flags)
    if DOSE.search(text) and (not matches or any(not u for u in units)):
        found.add('incomplete_dose')
    if any(not u for u in units) or re.search(r'(?i)\b(?:U|IU|mcg|cc)\b', text):
        found.add('ambiguous_unit')
    key = f'{sha}:{page_no}:{kind}:{locator}:{text}'
    return {'id': hashlib.sha256(key.encode()).hexdigest()[:20],
            'source_sha256': sha, 'kind': kind,
            'physical_page': page_no, 'printed_page': printed,
            'locator': locator, 'text': text, 'context': context,
            'values': json.dumps(values, ensure_ascii=False),
            'units': json.dumps(units, ensure_ascii=False),
            'flags': ';'.join(sorted(found)),
            'review_status': 'candidate_unvalidated'}


def extract_page(page, sha, page_no, use_tables=True):
    printed = printed_number(page)
    blocks = [(i, b) for i, b in enumerate(page.get_text('blocks')) if str(b[4]).strip()]
    rows = []
    for i, block in blocks:
        raw = block[4].strip()
        lines = [x.strip() for x in raw.splitlines() if x.strip()]
        for j, line in enumerate(lines):
            context = ' '.join(lines[max(0, j-1):min(len(lines), j+2)])
            if FORMULA.search(line):
                rows.append(record(sha, 'formula', page_no, printed,
                                   f'block:{i}:line:{j}', line, context))
            if DOSE.search(line) or re.search(r'(?i)\b(?:antibi[oó]tico|farmacocin[eé]tica|penicilina|metabolismo|semivida)\b', line):
                rows.append(record(sha, 'pharmacology', page_no, printed,
                                   f'block:{i}:line:{j}', line, context))
    for image_index, image in enumerate(page.get_images(full=True)):
        rects = page.get_image_rects(image[0])
        for rect_index, rect in enumerate(rects):
            nearby = [b[4].strip() for _, b in blocks
                      if abs(b[3] - rect.y0) < 100 or abs(b[1] - rect.y1) < 100]
            caption = ' '.join(nearby)[:600]
            rows.append(record(sha, 'figure', page_no, printed,
                               f'image:{image_index}:rect:{rect_index}:{tuple(round(v,1) for v in rect)}',
                               caption or '[figura sin texto extraíble]', caption,
                               ('visual_review_required',)))
    if use_tables:
        try:
            import pdfplumber
            with pdfplumber.open(page.parent.name, pages=[page_no]) as pdf:
                for t, table in enumerate(pdf.pages[0].find_tables()):
                    for r, cells in enumerate(table.extract()):
                        cell_text = ' | '.join((c or '').replace('\n', ' ') for c in cells)
                        rows.append(record(sha, 'table', page_no, printed,
                                           f'table:{t}:row:{r}', cell_text,
                                           f'table:{t}; cells:{len(cells)}',
                                           ('visual_review_required',)))
        except ImportError:
            pass
    return rows


def mark_duplicates(pages):
    seen = {}
    for page in sorted(pages, key=int):
        for row in pages[page]:
            key = (row['kind'], re.sub(r'\W+', '', row['text'].casefold()))
            if key in seen:
                row['flags'] = ';'.join(sorted(set(filter(None, row['flags'].split(';'))) | {'possible_duplicate'}))
            else:
                seen[key] = row['id']


def run(pdf_path, output, start_page, end_page=None, use_tables=True):
    output.mkdir(parents=True, exist_ok=True)
    sha = source_sha(pdf_path)
    doc = fitz.open(pdf_path)
    if not 1 <= start_page <= len(doc):
        raise ValueError('start-page fuera del PDF')
    end_page = min(end_page or len(doc), len(doc))
    if end_page < start_page:
        raise ValueError('end-page precede start-page')
    manifest = output / 'checkpoint.json'
    if manifest.exists():
        old = json.loads(manifest.read_text(encoding='utf-8'))
        if old['source_sha256'] != sha or old['start_page'] != start_page:
            raise ValueError('Checkpoint pertenece a otra fuente o rango')
    spool = output / 'pages'
    spool.mkdir(exist_ok=True)
    for n in range(start_page, end_page + 1):
        path = spool / f'{n:05d}.json'
        if path.exists():
            saved = json.loads(path.read_text(encoding='utf-8'))
            if saved['source_sha256'] != sha or saved['physical_page'] != n:
                raise ValueError(f'Página {n}: caché ajena o corrupta')
            continue
        rows = extract_page(doc[n-1], sha, n, use_tables)
        atomic_json(path, {'source_sha256': sha, 'physical_page': n, 'rows': rows})
    pages = {}
    for n in range(start_page, end_page + 1):
        path = spool / f'{n:05d}.json'
        if not path.exists():
            break
        saved = json.loads(path.read_text(encoding='utf-8'))
        if saved['source_sha256'] != sha or saved['physical_page'] != n:
            raise ValueError(f'Página {n}: caché ajena o corrupta')
        pages[n] = saved['rows']
    mark_duplicates(pages)
    rows = [row for n in pages for row in pages[n]]
    ids = [r['id'] for r in rows]
    if len(ids) != len(set(ids)):
        raise ValueError('Colisión de IDs')
    with tempfile.NamedTemporaryFile('w', newline='', encoding='utf-8',
                                     dir=output, delete=False) as f:
        writer = csv.DictWriter(f, fieldnames=FIELDS)
        writer.writeheader()
        writer.writerows(rows)
        csv_name = f.name
    os.replace(csv_name, output / 'candidates.csv')
    atomic_json(manifest, {'schema_version': 1, 'source_sha256': sha,
                           'source_name': pdf_path.name, 'start_page': start_page,
                           'last_contiguous_page': max(pages) if pages else start_page-1,
                           'next_page': max(pages)+1 if pages else start_page,
                           'candidate_count': len(rows), 'status': 'candidate_unvalidated'})
    return rows


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('pdf', type=Path)
    p.add_argument('output', type=Path)
    p.add_argument('--start-page', type=int, default=90)
    p.add_argument('--end-page', type=int)
    p.add_argument('--no-tables', action='store_true')
    args = p.parse_args()
    rows = run(args.pdf, args.output, args.start_page, args.end_page, not args.no_tables)
    print(f'{len(rows)} candidatos; continuidad: {args.output / "checkpoint.json"}')


if __name__ == '__main__':
    main()
