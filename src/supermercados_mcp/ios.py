"""Generación periódica del catálogo público de iOS."""
import time
import sys
from pathlib import Path
import json
import re
import unicodedata

from . import tiendas


def words(s):
    return re.findall(r'[a-z0-9]+', unicodedata.normalize('NFD', s.lower()).encode('ascii', 'ignore').decode())


def quotes(name, unit, cp=None):
    return search(name, unit, cp)["prices"]


def search(name, unit, cp):
    name = name.strip()
    if not words(name) or len(name) > 80 or unit not in ('kg', 'l', 'ud'):
        raise ValueError
    data = tiendas.buscar(name, list(tiendas.POR_DEFECTO), cp, 10)
    result = []
    status = {}
    for store, page in data.items():
        status[store.capitalize()] = "error" if "error" in page else "empty"
        candidates = []
        for p in page.get('productos', []):
            price = re.fullmatch(r'(\d+[.,]\d+)\s*€/' + unit, p.get('precio_por_unidad', ''))
            title = p.get('nombre', '')
            exclude = {'frito','frita','cocidas','curry','desecado','picos','untar','tarrina','picada','salsa','zumo','polvo','concentrado','triturado','relleno'}
            if exclude.intersection(words(title)) - set(words(name)):
                continue
            query = words(name)
            tokens = words(title)
            if query == ["avena"] and tokens[:3] == ["copos", "de", "avena"]:
                tokens = tokens[2:]
            if price and p.get('disponible') is not False and tokens[:len(query)] == query:
                cents = round(float(price[1].replace(',', '.')) * 100)
                if cents > 0:
                    candidates.append((cents, title, size(title, unit) or 0, str(p.get("ean") or "")))
        if candidates:
            status[store.capitalize()] = "fallback" if page.get("aviso") else "ok"
            cents, title, pack, ean = min(candidates)
            result.append(dict(store=store.capitalize(), cents=cents, source=title))
            if ean.isdigit() and len(ean) in (8, 12, 13, 14):
                result[-1]["ean"] = ean
            if pack:
                result[-1]["pack"] = pack
    return {"prices": result, "status": status}

def size(title, unit):
    if 'aprox' in title.lower() or '+' in title:
        return None
    match = re.search(r'(\d+(?:[.,]\d+)?)\s*(kg|g|l|ml|ud|unidades)\b', title.lower())
    if not match:
        return None
    amount, kind = match.groups()
    scale = {'kg': {'g': .001, 'kg': 1}, 'l': {'l': 1, 'ml': .001},
             'ud': {'ud': 1, 'unidades': 1}}[unit].get(kind)
    if scale:
        multiplier = re.search(r'(\d+)\s*[x×]\s*$', title[:match.start()].lower())
        count = int(multiplier[1]) if multiplier else 1
        return round(count * float(amount.replace(',', '.')) * scale, 4)


if __name__ == '__main__':
    if sys.argv[1:] == ["search"]:
        request = json.load(sys.stdin)
        cp = tiendas.codigo_postal(request["cp"])
        if not cp:
            raise ValueError("Se necesita un código postal")
        result = search(request["name"], request["unit"], cp)
        for row in result["prices"]:
            row.update(name=request["name"], unit=request["unit"], date=time.time()-978307200)
        print(json.dumps(result))
        sys.exit(0)
    seed = json.loads(Path('ios/App/Prices.json').read_text())
    products = {(q['name'], q['unit']) for q in seed} | {('Merluza', 'kg')}
    rows = []
    for name, unit in sorted(products):
        for row in quotes(name, unit):
            rows.append(dict(row, name=name, unit=unit, date=time.time()-978307200))
    if not rows:
        raise SystemExit('Sin precios nuevos')
    print(json.dumps(rows, ensure_ascii=False))
