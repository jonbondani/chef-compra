import test from "node:test";
import assert from "node:assert/strict";
import {
  base,
  blank,
  updateWeek,
  basket,
  bill,
  indexPrices,
  generate,
  now,
} from "../src/model.js";
import { channel } from "../src/sync.js";
import seed from "../src/seed.json" with { type: "json" };
const prices = indexPrices(seed, false);
test("raciones, extras, despensa y presupuesto", () => {
  let f = { name: "Arroz", unit: "kg" },
    w = blank();
  w.extras = [f, 1];
  w = updateWeek(w, { meals: { 0: { dish: "Arroz con pollo", people: 2 } } });
  assert.equal(basket(w)[0][1], 1.16);
  w = updateWeek(w, { meals: {}, pantry: [f] });
  assert.equal(bill(w, prices).total, 0);
  const menu = generate(blank(), base, prices, 0, 2, 20000, "pollo", "pasta");
  assert.equal(Object.keys(menu).length, 14);
  assert(
    !basket({ ...blank(), meals: menu }).some(([x]) => x.name === "Pollo"),
  );
});
test("referencia histórica, viajes y Lidl Plus", () => {
  const f = { name: "Pollo", unit: "kg" },
    w = { ...blank(), extras: [f, 1] };
  assert.equal(bill(w, prices, 0, "Lidl").estimated, 1);
  const q = {
    ...f,
    date: now(),
    store: "Lidl",
    cents: 100,
    lidlPlus: true,
    pack: 0.6,
  };
  assert.equal(bill(w, indexPrices([q], true)).total, 120);
  assert.equal(bill(w, indexPrices([q], false)).missing, 1);
});
test("intercambio cifrado de semana", async () => {
  const api = await channel(crypto.randomUUID(), "2026-12-21");
  const data = { week: blank(), revision: 1 };
  assert.deepEqual(await api.open(await api.seal(data)), data);
});
import { archive, purchasePatch, analytics } from "../src/model.js";
test("historial conserva estimación, separa pago y no inventa importes antiguos", () => {
  const f = { name: "Pan", unit: "kg" },
    w = blank();
  Object.assign(w, purchasePatch(w, f, 0.3, { cents: 300, pack: 0.5 }));
  const books = { "2026-12-21": w };
  assert.equal(archive(books)[0].estimate, 150);
  w.purchases[0].paid = 123;
  assert.equal(archive(books)[0].paid, 123);
  assert.equal(archive(books)[0].estimate, 0);
  delete w.purchases;
  assert.equal(archive(books)[0].missing, 1);
});
test("tendencia solo para misma referencia y hasta 30 días", () => {
  const a = {
    name: "Pan",
    unit: "kg",
    store: "Dia",
    cents: 150,
    date: now(),
    source: "Integral",
  };
  const list = [
    a,
    { ...a, cents: 100, date: a.date - 86400 },
    { ...a, cents: 10, date: a.date - 31 * 86400 },
    { ...a, source: "Blanco", cents: 55, date: a.date - 2 * 86400 },
    { ...a, store: "Lidl", cents: 199 },
  ];
  const [row] = analytics(list, indexPrices(list, false));
  assert.equal(row.spread, 49);
  assert.equal(row.changes[0].delta, 50);
});

import { macros, personalMeal } from "../src/model.js";
test("menús personales, crema y límites por ración", () => {
  let w = blank();
  w.meals[0] = { dish: "Arroz con pollo", people: 2 };
  const run = (opts, d = base) =>
    generate(w, d, prices, 0, 1, 15000, "", "", {
      person: "Ana",
      lean: true,
      mild: true,
      ...opts,
    });
  assert.equal(run({}, { "Pollo picante": base["Arroz con pollo"] }), null);
  for (const cream of ["Carrefour", "Dia", "Aldi"])
    for (const protein of ["medium", "high"]) {
      const meals = run({ cream, protein });
      assert.equal(Object.keys(meals).length, 15);
      assert.deepEqual(meals[0], w.meals[0]);
      for (let i = 0; i < 14; i++) {
        const meal = personalMeal(meals, i, "ana");
        assert.equal(meal.dish.includes(cream), [3, 9].includes(i));
        const m = macros(meal.ingredients);
        assert.ok(
          m[3] <= 10 &&
            (protein === "medium" ? m[1] >= 10 && m[1] < 20 : m[1] >= 20),
        );
      }
      w.meals = meals;
    }
});
