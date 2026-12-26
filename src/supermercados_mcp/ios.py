"""Generación periódica del catálogo público de iOS."""
from decimal import Decimal, ROUND_HALF_UP
import time
import sys
from pathlib import Path
import json
import re
import unicodedata

from . import tiendas


CHARCUTERIA = {
    ('Jamón cocido', 'kg'), ('Pechuga de pavo', 'kg'), ('Jamón serrano', 'kg'),
    ('Chorizo', 'kg'), ('Salchichón', 'kg'), ('Lomo embuchado', 'kg'),
    ('Bacon', 'kg'), ('Mortadela', 'kg'), ('Fuet', 'kg'),
}
DROGUERIA = {
    ('Papel higiénico', 'ud'), ('Papel de cocina', 'ud'), ('Bolsas de basura', 'ud'),
    ('Detergente', 'l'), ('Suavizante', 'l'), ('Lavavajillas', 'l'), ('Lejía', 'l'),
    ('Friegasuelos', 'l'), ('Limpiador multiusos', 'l'), ('Gel de ducha', 'l'),
    ('Champú', 'l'), ('Pasta de dientes', 'l'), ('Desodorante', 'l'),
}


def words(s):
    return re.findall(r'[a-z0-9]+', unicodedata.normalize('NFD', s.lower()).encode('ascii', 'ignore').decode())


def quotes(name, unit, cp=None):
    return search(name, unit, cp)["prices"]


def search(name, unit, cp, lidl_plus=False):
    name = name.strip()
    if not words(name) or len(name) > 80 or unit not in ('kg', 'l', 'ud'):
        raise ValueError
    stores = list(tiendas.POR_DEFECTO)
    for store in ("carrefour", "dia", "aldi"):
        if name.lower() == "crema de verduras " + store:
            name = "Crema de verduras"
            stores = [store]
            break
    started = time.monotonic()
    data = tiendas.buscar(name, stores, cp, 50, generales=("carrefour",))
    transient = [key for key, page in data.items() if page.get("error") == "TransportError"]
    if transient and time.monotonic() - started < 9:
        data.update(tiendas.buscar(name, transient, cp, 50, generales=("carrefour",)))
    result = []
    status = {}
    for store, page in data.items():
        status[store.capitalize()] = "error" if "error" in page else "empty"
        if page.get("error") in {"ChallengedError", "BlockedError"}:
            status[store.capitalize()] = "blocked"
        candidates = []
        for p in page.get('productos', []):
            title = p.get('nombre', '')
            exclude = {'frito','frita','cocidas','curry','desecado','picos','untar','tarrina','picada','salsa','zumo','polvo','concentrado','triturado','relleno'}
            if exclude.intersection(words(title)) - set(words(name)):
                continue
            query = words(name)
            tokens = words(title)
            if query == ["avena"] and tokens[:3] == ["copos", "de", "avena"]:
                tokens = tokens[2:]
            if tokens[:len(query)] != query or p.get("disponible") is False:
                continue
            if query == ["pan"] and set(tokens) & {"rallado", "panko", "picos", "picatostes"}:
                continue
            if (query == ["arroz"] and tokens[1:3] == ["con", "leche"]
                    or query == ["leche"] and tokens[1:2] == ["de"]):
                continue
            cents, pack = comparable(p, unit)
            if cents:
                member = bool(p.get("solo_socios"))
                if member and (store != "lidl" or not lidl_plus):
                    if store == "lidl":
                        status["Lidl"] = "members_only"
                    continue
                candidates.append((cents, member, title, pack or 0, str(p.get("ean") or "")))
        if candidates:
            status[store.capitalize()] = "fallback" if page.get("aviso") else "ok"
            cents, member, title, pack, ean = min(candidates)
            if store == "carrefour":
                status["Carrefour"] = "national"
                title += " · Sin zona confirmada"
            result.append(dict(store=store.capitalize(), cents=cents, source=title))
            if member:
                result[-1]["lidlPlus"] = True
                result[-1]["source"] += " · Solo Lidl Plus"
                status["Lidl"] = "plus"
            if ean.isdigit() and len(ean) in (8, 12, 13, 14):
                result[-1]["ean"] = ean
            if pack:
                result[-1]["pack"] = pack
    return {"prices": result, "status": status}

def comparable(product, unit):
    """Use an explicit unit price or an unambiguous price and pack of the same dimension."""
    reference = product.get("precio_por_unidad") or ""
    price = re.fullmatch(r'(\d+(?:[.,]\d+)?)\s*€/' + unit, reference.strip())
    label = (product.get("formato") or "").strip().lower()
    pack = size(product.get("nombre", ""), unit)
    if re.fullmatch(r'(?:pack de )?(?:\d+\s*[x×]\s*)?\d+(?:[.,]\d+)?\s*(?:kg|g|l|ml|cl|ud|unidades)(?: unidad)?', label):
        pack = size(label, unit) or pack
    if price:
        amount = Decimal(price[1].replace(",", "."))
    elif not reference and pack and product.get("precio"):
        amount = Decimal(str(product["precio"])) / Decimal(str(pack))
    else:
        return None, None
    cents = int((amount * 100).quantize(Decimal("1"), rounding=ROUND_HALF_UP))
    return (cents if 0 < cents <= 10_000_000 else None), pack


def size(title, unit):
    if "aprox" in title.lower() or "+" in title or re.search(r"\d\s*[-/]\s*\d", title):
        return None
    if len(re.findall(r"\d\s*(?:kg|g|l|ml|cl|ud|unidades)\b", title.lower())) > 1:
        return None
    match = re.search(r'(\d+(?:[.,]\d+)?)\s*(kg|g|l|ml|cl|ud|unidades)\b', title.lower())
    if not match:
        return None
    amount, kind = match.groups()
    scale = {'kg': {'g': .001, 'kg': 1}, 'l': {'l': 1, 'ml': .001, 'cl': .01},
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
        result = search(request["name"], request["unit"], cp, request.get("lidlPlus") is True)
        for row in result["prices"]:
            row.update(name=request["name"], unit=request["unit"], date=time.time()-978307200)
        print(json.dumps(result))
        sys.exit(0)
    seed = json.loads(Path('ios/App/Prices.json').read_text())
    products = {(q['name'], q['unit']) for q in seed} | {
        ('Merluza', 'kg'), ('Avena', 'kg'), ('Mantequilla', 'kg'),
        ('Café molido', 'kg'), ('Aceite de oliva', 'l'), ('Yogur natural', 'kg'),
        ('Harina', 'kg'), ('Azúcar', 'kg'), ('Garbanzos', 'kg'), ('Atún', 'kg'),
    } | CHARCUTERIA | DROGUERIA
    rows = []
    for name, unit in sorted(products):
        for row in quotes(name, unit, "28001"):
            row["source"] += " · Catálogo de referencia"
            rows.append(dict(row, name=name, unit=unit, date=time.time()-978307200))
    if not rows:
        raise SystemExit('Sin precios nuevos')
    print(json.dumps(rows, ensure_ascii=False))
