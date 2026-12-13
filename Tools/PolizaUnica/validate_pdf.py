"""Audit the official API PDF against an independently exported SQL snapshot."""
import json
import re
from collections import Counter
from decimal import Decimal
from datetime import datetime
from pathlib import Path
import pdfplumber

root = Path(__file__).resolve().parents[2]
raw = (root / 'tmp/pdfs/esperado-sql.txt').read_text(encoding='utf-8-sig')
expected, _ = json.JSONDecoder().raw_decode(raw[raw.index('{'):])
pdf = pdfplumber.open(root / 'output/pdf/Poliza_PG-2026-3010_Historial.pdf')
texts = [page.extract_text() or '' for page in pdf.pages]
text = '\n'.join(texts)
assert expected['folio'] in texts[0]
assert 'Movimientos particulares por etapa' in texts[0], 'Página inicial sin movimientos'
ids = Counter(map(int, re.findall(r'Renglón\s+(\d+)', text)))
assert ids == Counter(row['id'] for row in expected['movimientos']), ids
by_id = {str(row['id']): row for row in expected['movimientos']}
dates = [datetime.fromisoformat(by_id[value]['fecha']) for value in re.findall(r'Renglón\s+(\d+)', text)]
assert dates == sorted(dates), 'Las etapas impresas no siguen la fecha contable'
amounts_checked = set()
for page in pdf.pages:
    words = page.extract_words()
    for index, word in enumerate(words):
        if word['text'] not in by_id or index == 0 or words[index-1]['text'] != 'Renglón':
            continue
        amounts = [Decimal(w['text'].replace(',', '')) for w in words
                   if w['x0'] > page.width * .74 and abs(w['top'] - word['top']) < 2
                   and re.fullmatch(r'[\d,]+\.\d{2}', w['text'])]
        row = by_id[word['text']]
        assert amounts == [Decimal(str(row.get('debe', 0) or 0)), Decimal(str(row.get('haber', 0) or 0))], (row, amounts)
        amounts_checked.add(row['id'])
assert len(amounts_checked) == len(by_id)
reversed_ids = Counter(map(int, re.findall(r'Compensa el renglón\s+(\d+)', text)))
assert reversed_ids == Counter(row['original'] for row in expected['movimientos'] if row.get('original'))
flat = re.sub(r'\s+', ' ', text)
for row in expected['documentos']:
    if row['tipo'] in ('Cotización', 'Solicitud de suficiencia', 'Autorización de suficiencia'):
        marker = f"{row['tipo']} {row['cabecera']}"
    else:
        marker = row['tipo'] + ':'
    pattern = re.escape(marker) + r'.{0,350}?renglón ' + str(row['id']) + r'\b'
    assert re.search(pattern, flat), f"Documento omitido: {row}"
assert 'ASIGNACION' in text and 'DEVOLUCION' in text
assert 'RES-2026-00004' in text
assert not any(bad in text for bad in ("\u00c3\u00b3", "\u00c3\u00b1", "\ufffd"))
for page in pdf.pages:
    for word in page.extract_words():
        assert 0 <= word['x0'] < word['x1'] <= page.width + .5, word
        assert 0 <= word['top'] < word['bottom'] <= page.height + .5, word
debit = sum(Decimal(str(row.get('debe', 0) or 0)) for row in expected['movimientos'] if row['activo'])
credit = sum(Decimal(str(row.get('haber', 0) or 0)) for row in expected['movimientos'] if row['activo'])
assert f'{debit:,.2f}' in text and f'{credit:,.2f}' in text
result = dict(folio=expected['folio'], paginas=len(pdf.pages), movimientos=len(ids),
              importesPorMovimientoVerificados=len(amounts_checked),
              reversas=sum(reversed_ids.values()), renglonesDocumentalesVerificados=len(expected['documentos']),
              debe=str(debit), haber=str(credit), ordenCronologico='PASS',
              renglonesInactivos=sum(not row['activo'] for row in expected['movimientos']), resultado='PASS')
(root / 'doc/PolizaUnica/validacion-pdf.json').write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps(result, ensure_ascii=False))
