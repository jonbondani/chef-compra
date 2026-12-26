import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { detectShop, parseTicket, ticketSummary } from "../src/model.js";

const ocr = readFileSync(
  new URL("./fixtures/ticket-aldi-ocr.txt", import.meta.url),
  "utf8",
)
  .split("\n")
  .map((l) => l.trim())
  .filter(Boolean);
const clean = `A L D I
Avenida Ramón y Cajal 12, 29602 MARBELLA
Horario de apertura:
Lu-Do: 09:00 - 21:30
0,766 kg x 2,25 €/kg
MANDARINA GRANEL 1,72 € 2
Desc. -0,50 €
1,482 kg x 1,35 €/kg
BANANA 2,00 € 2
2 x 1,99 €
QUESO COTTAGE MARGUI20 3,98 € 2
PORCIONES DE SALMON SI 7,89 € 3
2 x 1,99 €
MEJILLON NATURAL 14 18 3,98 € 3
ECO LECHE SEMI SIN LAC 1,39 € 2
A PAGAR 20,46 €
ALDI MARBELLA CENTER`.split("\n");

test("detecta el comercio por la cabecera y por palabra completa", () => {
  assert.equal(detectShop(ocr), "Aldi");
  assert.equal(detectShop(clean), "Aldi");
  assert.equal(
    detectShop(["Merca media", "ALDI", "Gracias, buen dia"]),
    "Aldi",
  );
  assert.equal(detectShop(["Pan de molde", "comedia"]), null);
  assert.equal(detectShop(["DIA RETAIL ESPAÑA"]), "Dia");
});

test("lee todas las líneas del ticket real de Aldi y marca las dudosas", () => {
  const r = parseTicket(ocr);
  assert.equal(r.items.length, 20);
  const by = Object.fromEntries(r.items.map((x) => [x.name, x]));
  assert.deepEqual(
    [
      by["MANDARINA GRANEL"].unit,
      by["MANDARINA GRANEL"].cents,
      by["MANDARINA GRANEL"].review,
    ],
    ["kg", 225, false],
  );
  assert.equal(by["BANANA"].cents, 135);
  assert.equal(by["QUESO COTTAGE MARGUIZ0"].cents, 199);
  assert.equal(by["ECO LECHE SEMI SIN LAC"].cents, 139);
  assert.equal(by["MEJILLON NATURAL 14 18"].cents, 199);
  assert.equal(by["MEJILLON NATURAL 14 18"].review, true);
  for (const name of [
    "PORCIONES DE SALMON SI",
    "PISTACHOS TOSTADO 2006",
    "HUEVOS M GALLINAS SUEL",
  ])
    assert.equal(by[name].review, true, name);
  assert.equal(r.discount, -50);
});

test("cuadra con el total cuando el ticket se lee bien", () => {
  const r = parseTicket(clean);
  assert.equal(r.items.length, 6);
  assert.equal(r.items.filter((x) => x.review).length, 0);
  assert.equal(r.total, 2046);
  assert.equal(r.sum, 2046);
  assert.equal(r.matches, true);
});

test("una línea de peso mal leída sigue aplicando el kilo", () => {
  const r = parseTicket([
    "i 0,766 kg x 2,725 €/kg",
    "MANDARINA GRANEL 1,72 € 2",
  ]);
  assert.equal(r.items.length, 1);
  assert.deepEqual(
    [r.items[0].name, r.items[0].unit, r.items[0].cents, r.items[0].review],
    ["MANDARINA GRANEL", "kg", 225, true],
  );
});

test("empareja nombres y precios leídos en líneas separadas", () => {
  const r = parseTicket([
    "ALDI",
    "Lu-Do: 09:00",
    "CALDO DE POLLO",
    "0,69 € 3",
    "2 x 1,99 €",
    "MEJILLON NATURAL",
    "3,98 € 3",
  ]);
  assert.deepEqual(
    r.items.map((x) => [x.name, x.cents, x.amount]),
    [
      ["CALDO DE POLLO", 69, 1],
      ["MEJILLON NATURAL", 199, 2],
    ],
  );
});

test("resume nuevos, actualizados y mantenidos frente al historial", () => {
  const history = [
    { name: "Caldo de pollo", unit: "ud", store: "Aldi", cents: 69, date: 1 },
    { name: "Banana", unit: "kg", store: "Aldi", cents: 129, date: 1 },
    { name: "Banana", unit: "kg", store: "Dia", cents: 135, date: 2 },
  ];
  const items = [
    { name: "CALDO DE POLLO", unit: "ud", cents: 69 },
    { name: "BANANA", unit: "kg", cents: 135 },
    { name: "SALMON", unit: "ud", cents: 789 },
  ];
  assert.deepEqual(ticketSummary(items, "Aldi", history), {
    fresh: 1,
    up: 1,
    down: 0,
    same: 1,
  });
});
