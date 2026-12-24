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
