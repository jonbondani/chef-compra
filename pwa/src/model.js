import recipes from "./recipes.json" with { type: "json" };
export const shops = ["Mercadona", "Carrefour", "Dia", "Lidl", "Aldi"],
  base = recipes;
export const norm = (s) =>
  s.trim().toLowerCase().normalize("NFD").replace(/\p{M}/gu, "");
export const id = (f) => norm(f.name) + "|" + f.unit;
export const now = () => Date.now() / 1000 - 978307200;
export const iso = (d) =>
  [
    d.getFullYear(),
    String(d.getMonth() + 1).padStart(2, "0"),
    String(d.getDate()).padStart(2, "0"),
  ].join("-");
export const plus = (d, n) =>
  new Date(d.getFullYear(), d.getMonth(), d.getDate() + n, 12);
export const monday = (d = new Date()) => plus(d, -((d.getDay() + 6) % 7));
export const key = (d) =>
  [d.getFullYear(), d.getMonth() + 1, d.getDate()].join("-");
export const blank = () => ({ meals: {}, extras: [], pantry: [], done: [] });
export const pairs = (a) =>
  Array.from({ length: a.length / 2 }, (_, i) => [a[i * 2], a[i * 2 + 1]]);
export function change(a, f, v) {
  let x = pairs(a).filter(([g]) => id(g) !== id(f));
  if (v) x.push([f, v]);
  return x.flat();
}
export const has = (a, f) => a.some((g) => id(g) === id(f));
export function toggle(a, f) {
  return has(a, f) ? a.filter((g) => id(g) !== id(f)) : [...a, f];
}
export function basket(w) {
  const m = new Map();
  function add(a, n) {
    for (let [f, v] of pairs(a))
      m.set(id(f), [f, (m.get(id(f))?.[1] || 0) + v * n]);
  }
  add(w.extras, 1);
  for (let meal of Object.values(w.meals))
    add(meal.ingredients || recipes[meal.dish] || [], meal.people);
  return [...m.values()];
}
export function updateWeek(w, patch) {
  let x = { ...w, ...patch },
    old = new Map(basket(w).map(([f, v]) => [id(f), v]));
  for (let [f, n] of basket(x))
    if (n > (old.get(id(f)) || 0) + 1e-7)
      for (let k of ["pantry", "done"])
        x[k] = x[k].filter((g) => id(g) !== id(f));
  return x;
}
export function indexPrices(history, plus) {
  let map = new Map();
  for (const q of history) {
    if (
      !shops.includes(q.store) ||
      !(q.cents > 0) ||
      (q.lidlPlus && (!plus || q.date < now() - 86400))
    )
      continue;
    let k = id(q),
      row = map.get(k) || {};
    if (!row[q.store] || row[q.store].date < q.date) row[q.store] = q;
    map.set(k, row);
  }
  return map;
}
export function quantity(q, n) {
  let pack = q.pack || (q.unit === "ud" ? 1 : 0);
  return pack ? Math.ceil(n / pack - 1e-10) * pack : n;
}
export const cost = (q, n) => Math.round(q.cents * quantity(q, n));
export function bill(w, prices, travel = 0, store = "") {
  let rows = basket(w)
    .filter(([f]) => !has(w.pantry, f))
    .map(([f, n]) => [
      f,
      n,
      Object.values(prices.get(id(f)) || {}).sort(
        (a, b) => cost(a, n) - cost(b, n) || a.store.localeCompare(b.store),
      ),
    ]);
  let best;
  for (let mask = store || !travel ? 31 : 0; mask <= 31; mask++) {
    let picks = {},
      missing = 0,
      delta = 0,
      estimated = 0,
      total = 0,
      used = new Set(),
      ok = true;
    for (let [f, n, options] of rows) {
      if (!options.length) {
        missing++;
        continue;
      }
      let q = options.find((q) =>
        store ? q.store === store : mask & (1 << shops.indexOf(q.store)),
      );
      if (!q && !store) {
        ok = false;
        break;
      }
      if (!q) {
        q = options.reduce((a, b) => (a.date > b.date ? a : b));
        estimated++;
      } else delta += cost(q, n) - cost(options[0], n);
      picks[id(f)] = q;
      used.add(q.store);
      total += cost(q, n);
    }
    let fee = Math.max(0, used.size - 1) * travel;
    if (ok && (!best || best.total > total + fee))
      best = { total: total + fee, fee, delta, picks, missing, estimated };
  }
  return best;
}
import nutrients from "./nutrition.json" with { type: "json" };
export function macros(ingredients) {
  if (!ingredients?.length) return null;
  const totals = [0, 0, 0, 0];
  for (const [f, n] of pairs(ingredients)) {
    const row = nutrients[id(f)];
    if (!row) return null;
    const factor =
      f.unit === "ud" ? 0.5 : norm(f.name) === "aceite de oliva" ? 9.1 : 10;
    row.forEach((v, i) => (totals[i] += v * n * factor));
  }
  return totals;
}
export function nextSlot(meals, base) {
  while (meals[base]) base += 14;
  return base;
}
export function personalMeal(meals, base, person) {
  return Object.entries(meals).find(
    ([i, m]) => i % 14 === base && norm(m.person || "") === norm(person),
  )?.[1];
}
export function generate(
  w,
  dishes,
  prices,
  travel,
  people,
  limit,
  avoid,
  prefer,
  { person = "", protein = "", lean = false, mild = false, cream = "" } = {},
) {
  person = person.trim();
  const soup = "Crema de verduras " + cream;
  dishes = { ...dishes };
  if (cream)
    for (const [name, n] of [
      ["Pollo", 0.12],
      ["Lentejas", protein === "medium" ? 0.05 : 0.08],
    ]) {
      dishes[soup + " con " + name.toLowerCase()] = [
        { name: soup, unit: "l" },
        0.2,
        { name, unit: "kg" },
        n,
      ];
    }
  const matches = (s, list) =>
    norm(list)
      .split(",")
      .some((t) => t.trim() && s.includes(t.trim()));
  let options = Object.entries(dishes).flatMap(([dish, ingredients]) => {
    let text = norm(
      dish +
        " " +
        pairs(ingredients)
          .map(([f]) => f.name)
          .join(" "),
    );
    if (
      matches(
        text +
          (dish.startsWith(soup + " con ")
            ? " leche queso apio patata zanahoria calabacin cebolla puerro"
            : ""),
        avoid,
      ) ||
      (mild &&
        /\b(picant\w*|chiles?|chilis?|guindillas?|jalapenos?|cayena|aji|tabasco|sriracha|curry|wasabi|habanero|spicy|chipotle)\b/.test(
          text,
        )) ||
      pairs(ingredients).some(([f]) => !prices.has(id(f)))
    )
      return [];
    const m = macros(ingredients);
    if (
      (protein &&
        (!m || (protein === "high" ? m[1] < 20 : m[1] < 10 || m[1] >= 20))) ||
      (lean && (!m || m[3] > 10))
    )
      return [];
    return [
      {
        dish,
        people,
        ingredients,
        ...(person ? { person } : {}),
        favorite: matches(text, prefer),
      },
    ];
  });
  let meals = Object.fromEntries(
      Object.entries(w.meals).filter(
        ([, m]) => norm(m.person || "") !== norm(person),
      ),
    ),
    counts = {};
  for (let i = 0; i < 14; i++) {
    const slot = nextSlot(meals, i);
    const creamNight = !!cream && [3, 9].includes(i);
    const choices = options
      .filter((m) => m.dish.startsWith(soup + " con ") === creamNight)
      .map(({ favorite, ...m }) => {
        let b = bill(
          updateWeek(w, { meals: { ...meals, [slot]: m } }),
          prices,
          travel,
        );
        return {
          m,
          b,
          score:
            (counts[m.dish] || 0) * 4 +
            (favorite ? 0 : 2) +
            (personalMeal(meals, i - 1, person)?.dish === m.dish ? 10 : 0),
        };
      })
      .filter((x) => !x.b.missing && x.b.total <= limit);
    if (!choices.length) return null;
    let pick = choices.sort(
      (a, b) =>
        (a.b.total > (limit * (i + 1)) / 14) -
          (b.b.total > (limit * (i + 1)) / 14) ||
        a.score - b.score ||
        a.b.total - b.b.total,
    )[0];
    meals[slot] = pick.m;
    counts[pick.m.dish] = (counts[pick.m.dish] || 0) + 1;
  }
  return meals;
}

export function purchasePatch(w, f, n, q) {
  const purchases = (w.purchases || []).filter((p) => id(p.food) !== id(f));
  if (!has(w.done, f))
    purchases.push({
      food: f,
      amount: n,
      date: now(),
      store: q?.store,
      estimate: q ? cost(q, n) : undefined,
    });
  return { done: toggle(w.done, f), purchases };
}
export function archive(weeks) {
  return Object.entries(weeks)
    .flatMap(([slot, w]) => {
      const lines = w.done
        .filter((f) => !has(w.pantry, f))
        .map(
          (f) =>
            (w.purchases || []).find((p) => id(p.food) === id(f)) || {
              food: f,
            },
        );
      if (!lines.length) return [];
      const [y, m, d] = slot.split("-").map(Number);
      const paid = lines.reduce((sum, p) => sum + (p.paid ?? 0), 0);
      const estimate = lines.reduce(
        (sum, p) => sum + (p.paid == null ? (p.estimate ?? 0) : 0),
        0,
      );
      return [
        {
          slot,
          date: new Date(y, m - 1, d, 12),
          lines,
          paid,
          estimate,
          missing: lines.filter((p) => p.estimate == null && p.paid == null)
            .length,
        },
      ];
    })
    .sort((a, b) => b.date - a.date);
}
export function analytics(history, prices) {
  const prior = new Map(),
    rows = [];
  const series = (q) =>
    JSON.stringify([id(q), q.store, q.source, q.pack || 0, !!q.lidlPlus]);
  for (const q of history) {
    const last = prices.get(id(q))?.[q.store];
    if (
      !last ||
      last.date <= q.date ||
      last.date - q.date > 30 * 86400 ||
      series(q) !== series(last)
    )
      continue;
    if ((prior.get(series(q))?.date ?? Infinity) > q.date)
      prior.set(series(q), q);
  }
  for (const entry of prices.values()) {
    const list = Object.values(entry).sort((a, b) => a.cents - b.cents);
    const changes = list.flatMap((q) => {
      const before = prior.get(series(q));
      return before ? [{ q, before, delta: q.cents - before.cents }] : [];
    });
    rows.push({
      f: { name: list[0].name, unit: list[0].unit },
      list,
      spread: list.at(-1).cents - list[0].cents,
      changes,
    });
  }
  return rows.sort((a, b) => b.spread - a.spread);
}
