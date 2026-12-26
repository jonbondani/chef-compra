import { useSyncExternalStore } from "react";
import {
  key,
  monday,
  blank,
  id,
  now,
  shops,
  indexPrices,
  updateWeek,
} from "./model";
import { channel, equal } from "./sync";
import seed from "./seed.json";
export const emptyProfile = () => ({
  custom: {},
  codes: {},
  history: [],
  expiry: [],
  travel: 0,
  lidlPlus: false,
  cp: "28001",
});
const init = {
  weeks: {},
  profile: emptyProfile(),
  prices: seed,
  group: "",
  privateCode: "",
  versions: {},
  drops: [],
  queue: {},
};
const storage = "chefCompra.v1";
let data = JSON.parse(localStorage.getItem(storage) || "null") || init;
for (const q of seed.filter((q) => q.name.startsWith("Crema de verduras "))) {
  if (!data.prices.some((p) => p.name === q.name)) data.prices.push(q);
}
let ui = {
  date: monday(),
  reports: {},
  pending: {},
  status: {},
  conflicts: {},
  notice: "",
};
let state = { ...data, ...ui };
const listeners = new Set();
function notify() {
  state = { ...data, ...ui };
  listeners.forEach((f) => f());
}
export const useShop = () =>
  useSyncExternalStore(
    (fn) => {
      listeners.add(fn);
      return () => listeners.delete(fn);
    },
    () => state,
  );
export const current = () => state;
export function save(patch) {
  let next = { ...data, ...patch };
  try {
    localStorage.setItem(storage, JSON.stringify(next));
    data = next;
    notify();
  } catch {
    alert("No queda espacio para guardar. Exporta una copia en Ajustes.");
  }
}
export function show(patch) {
  Object.assign(ui, patch);
  notify();
}
let timer;
export function toast(notice) {
  show({ notice });
  clearTimeout(timer);
  timer = setTimeout(() => show({ notice: "" }), 4500);
}
export const profile = (p) => save({ profile: { ...data.profile, ...p } });
export function edit(patch) {
  let k = key(ui.date);
  save({
    weeks: { ...data.weeks, [k]: updateWeek(data.weeks[k] || blank(), patch) },
  });
}
export function backup() {
  return JSON.stringify({
    ...data.profile,
    weeks: data.weeks,
    history: [...data.prices, ...data.profile.history],
  });
}
const object = (x) => x !== null && typeof x === "object" && !Array.isArray(x);
const food = (f) =>
  typeof f?.name === "string" &&
  f.name.trim().length > 0 &&
  ["kg", "ud", "l"].includes(f.unit);
const array = (a, check) => Array.isArray(a) && a.every(check);
const paired = (a) =>
  Array.isArray(a) &&
  a.length % 2 === 0 &&
  a.every((x, i) => (i % 2 ? Number.isFinite(x) : food(x)));
function validWeek(w) {
  return (
    object(w?.meals) &&
    paired(w.extras) &&
    array(w.done, food) &&
    array(w.pantry, food) &&
    Object.values(w.meals).every(
      (m) =>
        typeof m?.dish === "string" &&
        (m.person == null || typeof m.person === "string") &&
        Number.isInteger(m.people) &&
        m.people > 0 &&
        m.people <= 30 &&
        (!m.ingredients || paired(m.ingredients)),
    )
  );
}
function validProfile(p) {
  return (
    object(p?.codes) &&
    Object.values(p.codes).every(food) &&
    object(p.custom) &&
    Object.values(p.custom).every(paired) &&
    paired(p.expiry) &&
    Number.isInteger(p.travel) &&
    typeof p.cp === "string" &&
    typeof p.lidlPlus === "boolean" &&
    array(
      p.history,
      (q) =>
        food(q) &&
        shops.includes(q.store) &&
        Number.isInteger(q.cents) &&
        q.cents > 0 &&
        typeof q.source === "string" &&
        Number.isFinite(q.date),
    )
  );
}
export function restore(raw) {
  const b = JSON.parse(raw);
  let p = emptyProfile();
  for (const k in p) if (Object.hasOwn(b, k)) p[k] = b[k];
  if (
    !object(b.weeks) ||
    !Object.values(b.weeks).every(validWeek) ||
    !validProfile(p)
  )
    throw Error();
  const prices = p.history.filter((q) => !q.source.startsWith("Usuario"));
  p.history = p.history.filter((q) => q.source.startsWith("Usuario"));
  save({
    weeks: b.weeks,
    prices,
    profile: p,
    queue: {},
    versions: {},
    drops: [],
    group: "",
    privateCode: "",
  });
}
function append(rows, manual = false) {
  let list = manual ? data.profile.history : data.prices;
  let old = indexPrices(
    [...data.prices, ...data.profile.history],
    data.profile.lidlPlus,
  );
  let drops = [];
  for (let q of rows) {
    if (!shops.includes(q.store) || !(q.cents > 0 && q.cents <= 1e7) || !q.date)
      continue;
    let last = old.get(id(q))?.[q.store];
    if (last && last.date >= q.date && !manual) continue;
    if (last && q.date > last.date && q.cents < last.cents) drops.push(q);
    list = [...list, q];
  }
  if (drops.length) {
    save({ drops: [...drops, ...data.drops].slice(0, 20) });
    toast("Ha bajado el precio de " + drops[0].name + " en " + drops[0].store);
  }
  if (manual) profile({ history: list });
  else if (list !== data.prices) save({ prices: list.slice(-4000) });
}
export const record = (q) => append([q], true);
export const recordMany = (rows) => append(rows, true);
export async function catalog() {
  try {
    const r = await fetch("./prices.php");
    if (!r.ok) throw Error();
    append(await r.json());
  } catch {
    toast("Sin conexión al catálogo. Usamos el historial.");
  }
}
export async function lookup(f) {
  let k = id(f);
  if (ui.pending[k]) return;
  show({ pending: { ...ui.pending, [k]: true } });
  try {
    const { cp, lidlPlus } = data.profile;
    const r = await fetch("./search.php", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ name: f.name, unit: f.unit, cp, lidlPlus }),
    });
    if (!r.ok) throw Error();
    let { prices, status } = await r.json();
    append(
      prices
        .filter((q) => id(q) === k)
        .map((q) => ({
          ...q,
          source: q.source + (status[q.store] === "ok" ? " · CP " + cp : ""),
        })),
    );
    if (data.queue?.[k]) {
      const queue = { ...data.queue };
      delete queue[k];
      save({ queue });
    }
    show({ reports: { ...ui.reports, [k]: status } });
  } catch {
    show({ reports: { ...ui.reports, [k]: {} } });
    save({ queue: { ...data.queue, [k]: f } });
    toast("Consulta pendiente. Conservamos los últimos precios.");
  } finally {
    show({ pending: { ...ui.pending, [k]: false } });
  }
}
const locks = new Set();
export function resolve(kind, mine) {
  let conflict = ui.conflicts[kind];
  if (!conflict) return;
  let { remote, slot, token } = conflict;
  save({
    ...(!mine
      ? kind === "week"
        ? { weeks: { ...data.weeks, [slot]: remote.week } }
        : { profile: remote.profile }
      : {}),
    versions: { ...data.versions, [token]: remote },
  });
  ui.conflicts[kind] = null;
  notify();
  sync(kind);
}
export async function sync(kind) {
  const isWeek = kind === "week";
  const code = isWeek ? data.group : data.privateCode;
  const slot = isWeek ? key(ui.date) : "profile-v1";
  if (!code || locks.has(kind) || ui.conflicts[kind] || document.hidden) return;
  locks.add(kind);
  const read = () => (isWeek ? data.weeks[slot] || blank() : data.profile);
  const before = read();
  const unchanged = () =>
    code === (isWeek ? data.group : data.privateCode) &&
    equal(read(), before) &&
    (!isWeek || slot === key(ui.date));
  try {
    let api = await channel(code, slot),
      token = api.token,
      prior = data.versions[token];
    let remote = await api.get();
    if (!unchanged()) return;
    if (remote) {
      if (!(isWeek ? validWeek(remote.week) : validProfile(remote.profile)))
        throw Error();
      if (
        equal(remote[kind], before) ||
        equal(before, prior?.[kind] ?? (isWeek ? blank() : emptyProfile()))
      ) {
        if (!equal(remote, prior) || !equal(remote[kind], before))
          save({
            ...(isWeek
              ? { weeks: { ...data.weeks, [slot]: remote.week } }
              : { profile: remote.profile }),
            versions: { ...data.versions, [token]: remote },
          });
        localStorage.setItem("chef.sync." + kind, String(Date.now()));
        ui.status[kind] = "Al día";
        return;
      }
      if (prior?.revision !== remote.revision) {
        ui.conflicts[kind] = { slot, token, remote };
        ui.status[kind] = "Elige una versión";
        return;
      }
    }
    if (!remote && equal(before, isWeek ? blank() : emptyProfile())) {
      ui.status[kind] = "Esperando datos";
      return;
    }
    const next = { [kind]: before, revision: (remote?.revision || 0) + 1 };
    await api.put(next);
    save({ versions: { ...data.versions, [token]: next } });
    localStorage.setItem("chef.sync." + kind, String(Date.now()));
    ui.status[kind] = "Al día";
  } catch {
    ui.status[kind] = "Pendiente de sincronizar";
  } finally {
    locks.delete(kind);
    notify();
  }
}
export function tick() {
  sync("week");
  sync("profile");
}
setInterval(tick, 5000);
function retry() {
  if (navigator.onLine) Object.values(data.queue || {}).forEach(lookup);
}
retry();
window.addEventListener("online", () => {
  retry();
  tick();
  catalog();
});
document.addEventListener("visibilitychange", tick);
window.addEventListener("storage", (e) => {
  if (e.key === storage && e.newValue) {
    data = JSON.parse(e.newValue);
    notify();
  }
});
