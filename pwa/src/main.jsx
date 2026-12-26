import basketArt from "../../ios/App/Assets.xcassets/BasketArt.imageset/art.png";
import foodsArt from "../../ios/App/Assets.xcassets/Foods.imageset/art.png";
import { Dashboard, AboutLink } from "./Insights";
import { purchasePatch } from "./model";
import React, { useState, useEffect, useRef } from "react";
import { createRoot } from "react-dom/client";
import {
  ShoppingBasket,
  CalendarDays,
  Tags,
  Settings2,
  ChevronLeft,
  ChevronRight,
  Plus,
  ChevronDown,
  ScanBarcode,
  Camera,
  ReceiptText,
  ArrowRight,
  House,
  X,
  Check,
  Trash2,
  RefreshCw,
  CloudOff,
  Users,
  SlidersHorizontal,
  Download,
  Carrot,
  Milk,
  Wheat,
  Apple,
  Egg,
  Drumstick,
  Fish,
  Leaf,
  Sun,
  Moon,
  Bell,
  CalendarPlus,
  Search,
  Copy,
} from "lucide-react";
import {
  id,
  has,
  change,
  pairs,
  now,
  base,
  shops,
  blank,
  monday,
  iso,
  key,
  plus,
  toggle,
  basket,
  updateWeek,
  indexPrices,
  quantity,
  cost,
  bill,
  generate,
  macros,
  personalMeal,
  nextSlot,
  norm,
  detectShop,
  parseTicket,
  ticketSummary,
} from "./model";
import {
  useShop,
  current,
  save,
  edit,
  profile,
  show,
  toast,
  backup,
  restore,
  lookup,
  catalog,
  record,
  recordMany,
  tick,
  resolve,
} from "./store";
import "./style.css";

const money = (n) =>
    (n / 100).toLocaleString("es-ES", { style: "currency", currency: "EUR" }),
  num = (n) => Number(n.toFixed(3)).toLocaleString("es-ES");
const day = (d) =>
  d
    .toLocaleDateString("es-ES", { day: "numeric", month: "short" })
    .replace(".", "");
const fromTime = (n) => new Date((n + 978307200) * 1000);
const fmt = (n) => fromTime(n).toLocaleDateString("es-ES");
const decimal = (s) => Number(String(s).replace(",", "."));
const valid = (n) => n > 0 && n <= 100000;
const foods = (s) =>
  [
    ...new Map(
      [
        ...s.prices,
        ...s.profile.history,
        ...basket(s.weeks[key(s.date)] || blank()).map(([f]) => f),
      ].map(({ name, unit }) => [id({ name, unit }), { name, unit }]),
    ).values(),
  ].sort((a, b) => a.name.localeCompare(b.name, "es"));
const tabs = [
  ["Compra", ShoppingBasket],
  ["Menú", CalendarDays],
  ["Precios", Tags],
  ["Ajustes", Settings2],
];
let open, close, go;
function download(text, name, type = "application/json") {
  const a = document.createElement("a");
  a.href = URL.createObjectURL(new Blob([text], { type }));
  a.download = name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 30000);
}
function FoodIcon({ f }) {
  const index = ["leche", "huevos", "pan", "arroz", "tomate", "pollo"].indexOf(
    norm(f.name),
  );
  if (index >= 0)
    return (
      <span
        aria-hidden="true"
        className="still"
        style={{
          backgroundImage: "url(" + foodsArt + ")",
          backgroundPosition:
            (index % 3) * 50 + "% " + (index < 3 ? 18 : 84) + "%",
        }}
      />
    );

  const [Icon, color] = /leche|yogur/.test(norm(f.name))
    ? [Milk, "blue"]
    : /arroz|pan|pasta|avena|harina/.test(norm(f.name))
      ? [Wheat, "amber"]
      : /huevo/.test(norm(f.name))
        ? [Egg, "amber"]
        : /tomate|manzana|fruta/.test(norm(f.name))
          ? [Apple, "red"]
          : /pollo|carne/.test(norm(f.name))
            ? [Drumstick, "red"]
            : /zanahoria|patata/.test(norm(f.name))
              ? [Carrot, "amber"]
              : /merluza|atun/.test(norm(f.name))
                ? [Fish, "blue"]
                : [Leaf, "mint"];
  return (
    <span className={"food " + color}>
      <Icon />
    </span>
  );
}
function Range({ d }) {
  const set = (date) => {
    if (current().conflicts.week)
      return toast("Resuelve primero el conflicto en Ajustes");
    show({ date });
    tick();
  };
  return (
    <div className="range">
      <button aria-label="Semana anterior" onClick={() => set(plus(d, -7))}>
        <ChevronLeft />
      </button>
      <button onClick={() => set(monday())}>
        <CalendarDays size={17} />
        {day(d)} – {day(plus(d, 6))}
      </button>
      <button aria-label="Semana siguiente" onClick={() => set(plus(d, 7))}>
        <ChevronRight />
      </button>
    </div>
  );
}
function Modal({ title, children }) {
  const ref = useRef();
  useEffect(() => {
    let d = ref.current;
    d.showModal();
    return () => d.close();
  }, []);
  return (
    <dialog
      ref={ref}
      onCancel={(e) => {
        e.preventDefault();
        close();
      }}
      onClick={(e) => {
        if (e.target === ref.current) close();
      }}
      aria-label={title}
    >
      <div className="sheet">
        <div className="row sheethead">
          <h2>{title}</h2>
          <button aria-label="Cerrar" onClick={close}>
            <X />
          </button>
        </div>
        {children}
      </div>
    </dialog>
  );
}
function App() {
  const s = useShop(),
    [tab, setTab] = useState(0),
    [modal, setModal] = useState(null),
    [store, setStore] = useState(""),
    [offline, off] = useState(!navigator.onLine),
    [upgrade, setUpgrade] = useState(null);
  open = (title, Component, props = {}) =>
    setModal({ title, Component, props });
  close = () => setModal(null);
  go = (i) => {
    close();
    setTab(i);
    window.scrollTo(0, 0);
  };
  useEffect(() => {
    catalog();
    tick();
    window.addEventListener("offline", () => off(true));
    window.addEventListener("online", () => off(false));
    if ("serviceWorker" in navigator) {
      const sw = navigator.serviceWorker;
      sw.register("./sw.js")
        .then((reg) => {
          const check = () => {
            if (reg.waiting && sw.controller) setUpgrade(reg.waiting);
          };
          check();
          reg.addEventListener("updatefound", () =>
            reg.installing?.addEventListener("statechange", check),
          );
          document.addEventListener("visibilitychange", () => {
            if (!document.hidden) reg.update().catch(() => {});
          });
        })
        .catch(() => toast("No se pudo preparar el modo sin conexión"));
    }
  }, []);
  const w = s.weeks[key(s.date)] || blank(),
    prices = React.useMemo(
      () =>
        indexPrices([...s.prices, ...s.profile.history], s.profile.lidlPlus),
      [s.prices, s.profile],
    );
  function apply(worker) {
    navigator.serviceWorker.addEventListener(
      "controllerchange",
      () => location.reload(),
      { once: true },
    );
    worker.postMessage("update");
  }
  const ctx = { s, w, prices, store, setStore, upgrade, apply },
    Page = [Shopping, Menu, Prices, Settings][tab];
  return (
    <>
      <header>
        <div className="wrap row">
          <button className="brand" onClick={() => go(0)}>
            <img src="./icon.png" alt="" />
            Chef Compra
          </button>
          <button className="family" onClick={() => go(3)}>
            <Users size={18} />
            {s.group ? s.status.week || "Familia" : "Familia"}
          </button>
        </div>
      </header>
      <main className="wrap">
        {offline && (
          <p className="warn">
            <CloudOff /> Sin conexión · guardamos tus cambios aquí
          </p>
        )}
        {upgrade && (
          <button
            className="notice"
            onClick={() => {
              navigator.serviceWorker.addEventListener(
                "controllerchange",
                () => location.reload(),
                { once: true },
              );
              upgrade.postMessage("update");
            }}
          >
            Nueva versión disponible · Actualizar
          </button>
        )}
        {(s.conflicts.week || s.conflicts.profile) && (
          <button className="notice" onClick={() => go(3)}>
            Revisa dos versiones en Ajustes
          </button>
        )}
        <div className="title row">
          <h1>{["Mi compra", "Menú semanal", "Precios", "Ajustes"][tab]}</h1>
          {tab < 2 && <Range d={s.date} />}
        </div>
        <div className="page" key={tab}>
          <Page {...ctx} />
        </div>
      </main>
      <nav>
        <div className="wrap">
          {tabs.map(([name, Icon], i) => (
            <button
              key={i}
              aria-current={tab === i ? "page" : undefined}
              onClick={() => go(i)}
            >
              <Icon />
              {name}
            </button>
          ))}
        </div>
      </nav>
      {modal && (
        <Modal key={modal.title} title={modal.title}>
          <modal.Component {...ctx} {...modal.props} />
          {s.notice && <aside>{s.notice}</aside>}
        </Modal>
      )}
      {s.notice && !modal && <aside role="status">{s.notice}</aside>}
    </>
  );
}
function Shopping(ctx) {
  const { w, s, store, prices } = ctx,
    items = basket(w),
    b = bill(w, prices, s.profile.travel, store);
  const active = items.filter(([f]) => !has(w.pantry, f)),
    done = active.filter(([f]) => has(w.done, f)).length;
  const add = () => open("Añadir producto", Add);
  const due = pairs(s.profile.expiry).filter(
    ([, n]) => fromTime(n) <= plus(new Date(), 1),
  );
  return (
    <>
      {due.length > 0 && (
        <button className="notice" onClick={() => go(2)}>
          <Bell /> Revisar caducidad · {due.map(([f]) => f.name).join(", ")}
        </button>
      )}
      <section className="total">
        <img src={basketArt} alt="" />
        <div className="cost">
          <small>{b.missing ? "Subtotal estimado" : "Total estimado"}</small>
          <strong className={b.total >= 100000 ? "long" : ""}>
            {money(b.total)}
          </strong>
          <button
            className="store"
            onClick={() => open("Elegir comercio", Stores)}
          >
            {store || "Mejor combinación"}
            <ChevronDown size={16} />
          </button>
          {store ? (
            <small>+{money(b.delta)} frente al mínimo comparable</small>
          ) : (
            b.fee > 0 && <small>Incluye {money(b.fee)} en viajes</small>
          )}
          {b.missing > 0 && <small>{b.missing} sin precio</small>}
          {b.estimated > 0 && <small>{b.estimated} de otra tienda</small>}
        </div>
        {active.length > 0 && (
          <div className="progressline">
            <progress value={done} max={active.length} />
            <span>
              {done} de {active.length} en cesta
            </span>
          </div>
        )}
      </section>
      <div className="actions">
        <button className="primary" onClick={add}>
          <Plus />
          Añadir producto
        </button>
        <button
          className="border"
          onClick={() => open("Ticket o etiqueta", Record)}
        >
          <ReceiptText />
          Ticket
        </button>
      </div>
      <Dashboard s={s} prices={prices} open={open} />
      {items.length === 0 ? (
        <>
          <div className="row section">
            <h2>Compra rápida</h2>
            <button className="link" onClick={add}>
              Ver catálogo
              <ChevronRight size={16} />
            </button>
          </div>
          <div className="quick">
            {["Leche", "Huevos", "Pan", "Arroz", "Tomate", "Pollo"].map(
              (name) => {
                const f = {
                    name,
                    unit:
                      name === "Leche" ? "l" : name === "Huevos" ? "ud" : "kg",
                  },
                  q = Object.values(prices.get(id(f)) || {}).sort(
                    (a, b) => a.cents - b.cents,
                  )[0];
                return (
                  <button
                    key={name}
                    onClick={() => open("Añadir producto", Add, { initial: f })}
                  >
                    <FoodIcon f={f} />
                    <div>
                      {name}
                      <small>
                        {q ? money(q.cents) + "/" + f.unit : "Consultar"}
                      </small>
                    </div>
                    <Plus size={17} />
                  </button>
                );
              },
            )}
          </div>
          <button className="planlink" onClick={() => go(1)}>
            <CalendarDays />
            <div>
              Planificar la semana
              <small>Al elegir los platos se añaden sus ingredientes.</small>
            </div>
            <ArrowRight />
          </button>
        </>
      ) : (
        <>
          {["Por comprar", "En cesta", "En casa"].map((title, i) => {
            const rows = items.filter(
              ([f]) => (has(w.pantry, f) ? 2 : has(w.done, f) ? 1 : 0) === i,
            );
            return (
              rows.length > 0 && (
                <section key={i}>
                  <h2 className="section">
                    {title} · {rows.length}
                  </h2>
                  <div className="list">
                    {rows.map(([f, n]) => {
                      let k = id(f),
                        q = b.picks[k],
                        estimate = q && store && q.store !== store;
                      return (
                        <div className="item" key={k}>
                          <button
                            className={"check c" + i}
                            aria-label={"Cambiar estado de " + f.name}
                            onClick={() => {
                              const a = i === 2 ? "pantry" : "done";
                              edit(
                                i === 2
                                  ? { [a]: toggle(w[a], f) }
                                  : purchasePatch(w, f, n, q),
                              );
                            }}
                          >
                            {i === 2 ? <House /> : i === 1 ? <Check /> : null}
                          </button>
                          <button
                            className="detail"
                            onClick={() => open(f.name, Detail, { f })}
                          >
                            <div>
                              {f.name}
                              <small>
                                {num(n)} {f.unit} ·{" "}
                                {i === 2
                                  ? "En casa"
                                  : s.pending[k]
                                    ? "Buscando…"
                                    : q
                                      ? (estimate ? "Referencia de " : "") +
                                        q.store +
                                        (q.lidlPlus ? " Plus" : "")
                                      : "Sin precio"}
                              </small>
                              {q && quantity(q, n) > n + 1e-6 && (
                                <small>
                                  Comprar {num(quantity(q, n))} {f.unit}
                                </small>
                              )}
                              {q &&
                                (now() - q.date > 604800 ||
                                  (s.reports[k] &&
                                    ![
                                      "ok",
                                      "national",
                                      "plus",
                                      "fallback",
                                    ].includes(s.reports[k][q.store]))) && (
                                  <small>Histórico · {fmt(q.date)}</small>
                                )}
                            </div>
                            {q && <b>{money(cost(q, n))}</b>}
                            <ChevronRight />
                          </button>
                        </div>
                      );
                    })}
                  </div>
                </section>
              )
            );
          })}
          <p>
            El total incluye lo que ya está en la cesta. Toca un producto para
            ver su historial o marcarlo en casa.
          </p>
        </>
      )}
    </>
  );
}
function Stores({ s, w, prices, store, setStore }) {
  return (
    <>
      {["", ...shops].map((shop) => {
        let b = bill(w, prices, s.profile.travel, shop);
        return (
          <button
            className="line"
            key={shop}
            onClick={() => {
              setStore(shop);
              close();
            }}
          >
            <div>
              {shop || "Mejor combinación"}
              <small>
                {shop
                  ? "+" + money(b.delta) + " en productos comparables"
                  : "Incluye desplazamientos"}
                {b.missing ? " · sin precio " + b.missing : ""}
                {b.estimated ? " · de otra tienda " + b.estimated : ""}
              </small>
            </div>
            <b>{money(b.total)}</b>
            {shop === store && <Check />}
          </button>
        );
      })}
      <p>
        Una referencia de otra tienda solo sirve para estimar el gasto.
        Comprueba las variedades y formatos.
      </p>
    </>
  );
}
function Units({ value, onChange }) {
  return (
    <div className="units">
      {["kg", "l", "ud"].map((u) => (
        <button
          type="button"
          className={value === u ? "selected" : ""}
          key={u}
          onClick={() => onChange(u)}
        >
          {u}
        </button>
      ))}
    </div>
  );
}
function Field({ label, value, set, type = "text", ...attrs }) {
  return (
    <label>
      {label}
      <input
        type={type}
        value={value}
        onChange={(e) => set(e.target.value)}
        {...attrs}
      />
    </label>
  );
}
function Amount(props) {
  return <Field inputMode="decimal" placeholder="0,00" {...props} />;
}
function Add({ s, w, initial }) {
  const [name, N] = useState(initial?.name || ""),
    [unit, U] = useState(initial?.unit || "kg"),
    [n, V] = useState(initial?.name === "Huevos" ? "6" : "1"),
    [code, C] = useState(""),
    [scan, S] = useState(false);
  const select = (f) => {
    N(f.name);
    U(f.unit);
  };
  function read(v) {
    S(false);
    if (!/^\d{6,18}$/.test(v)) return toast("Código de producto no válido");
    C(v);
    let f =
      s.profile.codes[v] || [...s.prices].reverse().find((q) => q.ean === v);
    if (f) {
      select(f);
      if (f.pack) V(num(f.pack));
    } else if (v.length >= 8) toast("Asocia el código escribiendo el producto");
  }
  function submit(e) {
    e.preventDefault();
    let f = { name: name.trim(), unit };
    if (!f.name || !valid(decimal(n))) return;
    if (code) profile({ codes: { ...s.profile.codes, [code]: f } });
    edit({
      extras: change(
        w.extras,
        f,
        (pairs(w.extras).find(([g]) => id(g) === id(f))?.[1] || 0) + decimal(n),
      ),
    });
    close();
    lookup(f);
  }
  return (
    <form onSubmit={submit}>
      <Field
        label="Producto"
        value={name}
        set={N}
        placeholder="Ej. Copos de avena"
        maxLength={80}
        required
      />
      <div className="cols">
        <Amount label="Cantidad" value={n} set={V} />
        <Units value={unit} onChange={U} />
      </div>
      <button type="button" className="link" onClick={() => S(!scan)}>
        <ScanBarcode />
        Escanear código de barras
      </button>
      {scan && <Scanner read={read} />}
      {code && <small>Código {code}</small>}
      <button className="primary" disabled={!valid(decimal(n)) || !name.trim()}>
        Añadir a mi compra
      </button>
      <h3>Catálogo</h3>
      {foods(s)
        .filter((f) => norm(f.name).includes(norm(name)))
        .map((f) => (
          <button
            className="line"
            type="button"
            key={id(f)}
            onClick={() => select(f)}
          >
            <FoodIcon f={f} />
            <div>{f.name}</div>
            {f.unit}
            <Plus />
          </button>
        ))}
    </form>
  );
}
function Scanner({ read }) {
  const ref = useRef(),
    [code, C] = useState(""),
    [error, E] = useState("");
  useEffect(() => {
    let active = true,
      controller;
    import("@zxing/browser")
      .then(async ({ BrowserMultiFormatReader }) => {
        if (!active) return;
        const reader = new BrowserMultiFormatReader();
        controller = await reader.decodeFromConstraints(
          { video: { facingMode: { ideal: "environment" } } },
          ref.current,
          (result, err, ctrl) => {
            if (result && active) {
              ctrl.stop();
              read(result.getText());
            }
          },
        );
        if (!active) controller.stop();
      })
      .catch(() => E("No hay cámara disponible. Introduce el código."));
    return () => {
      active = false;
      controller?.stop();
    };
  }, []);
  return (
    <>
      <video muted playsInline ref={ref} />
      {error}
      <Field label="Código manual" value={code} set={C} inputMode="numeric" />
      <button
        type="button"
        className="border"
        disabled={!/^\d{6,18}$/.test(code)}
        onClick={() => read(code)}
      >
        Usar código
      </button>
    </>
  );
}
async function recognize(file) {
  const { createWorker } = await import("tesseract.js");
  const path = new URL("./ocr/", document.baseURI).href;
  const worker = await createWorker("spa", 1, {
    workerPath: path + "worker.min.js",
    corePath: path + "tesseract-core-lstm.wasm.js",
    langPath: path.slice(0, -1),
    workerBlobURL: false,
  });
  try {
    const im = await createImageBitmap(file),
      scale = Math.min(1, 2200 / Math.max(im.width, im.height));
    const c = document.createElement("canvas");
    c.width = im.width * scale;
    c.height = im.height * scale;
    c.getContext("2d").drawImage(im, 0, 0, c.width, c.height);
    im.close();
    const { data } = await worker.recognize(c);
    return data.text
      .split("\n")
      .map((l) => l.trim())
      .filter(Boolean);
  } finally {
    await worker.terminate();
  }
}
function Record({ s, initial }) {
  const [rows, R] = useState([]),
    [status, T] = useState(""),
    [name, N] = useState(initial?.name || ""),
    [unit, U] = useState(initial?.unit || "kg"),
    [store, S] = useState(""),
    [chosen, C] = useState(false),
    [ticket, X] = useState(null),
    [result, Y] = useState(""),
    [date, D] = useState(iso(new Date())),
    [price, P] = useState(""),
    [n, V] = useState("1"),
    [pack, K] = useState(false);
  const cents = Math.round((decimal(price) * 100) / decimal(n));
  async function read(e) {
    let file = e.target.files[0];
    if (!file) return;
    e.target.value = "";
    T("Leyendo…");
    R([]);
    try {
      let lines = await recognize(file);
      R(lines);
      Y("");
      let shop = detectShop(lines),
        parsed = parseTicket(lines);
      X(
        parsed.items.length
          ? {
              ...parsed,
              items: parsed.items.map((it) => ({
                ...it,
                price: it.cents
                  ? (it.cents / 100).toFixed(2).replace(".", ",")
                  : "",
                on: it.cents > 0,
              })),
            }
          : null,
      );
      if (shop && !chosen) S(shop);
      T(
        !lines.length
          ? "No se detectó texto. Prueba otra foto."
          : (parsed.items.length
              ? parsed.items.length +
                " precios detectados. Revisa los marcados en naranja e importa."
              : "No se detectaron precios. Elige una línea y revisa los datos.") +
              (shop && chosen && shop !== store
                ? " El ticket parece de " +
                  shop +
                  "; se mantiene " +
                  store +
                  "."
                : !shop && !chosen
                  ? " No se reconoció el comercio: elígelo antes de guardar."
                  : ""),
      );
    } catch {
      T("No se pudo leer. Prueba otra imagen o escribe el precio.");
    }
  }
  function setItem(i, patch) {
    X({
      ...ticket,
      items: ticket.items.map((it, j) => (i === j ? { ...it, ...patch } : it)),
    });
  }
  function importTicket() {
    let time = new Date(date + "T12:00:00").getTime() / 1000 - 978307200,
      picked = ticket.items
        .map((it) => ({ ...it, cents: Math.round(decimal(it.price) * 100) }))
        .filter(
          (it) => it.on && it.name.trim() && it.cents > 0 && it.cents <= 1e7,
        );
    let sum = ticketSummary(picked, store, [...s.profile.history, ...s.prices]);
    recordMany(
      picked.map((it) => ({
        name: it.name.trim(),
        unit: it.unit,
        store,
        cents: it.cents,
        source: "Usuario · ticket",
        date: date === iso(new Date()) ? now() : time,
      })),
    );
    let changed = sum.up + sum.down;
    Y(
      [
        "Importados " +
          picked.length +
          " de " +
          ticket.items.length +
          " precios en " +
          store,
        sum.fresh + " nuevos",
        changed +
          " actualizados" +
          (changed ? " (" + sum.down + " bajan, " + sum.up + " suben)" : ""),
        sum.same + " mantenidos",
        ticket.items.length - picked.length + " sin importar",
      ].join(" · ") + ".",
    );
    X(null);
  }
  function select(l) {
    let match = [...l.matchAll(/\d+[.,]\d{2}(?!\d)/g)].pop();
    if (match) P(match[0]);
    let label = l
      .slice(0, match?.index ?? l.length)
      .replace(/^\d+\s+/, "")
      .trim();
    if (label && !initial) N(label);
  }
  function submit(e) {
    e.preventDefault();
    let time = new Date(date + "T12:00:00").getTime() / 1000 - 978307200;
    record({
      name: name.trim(),
      unit,
      store,
      cents,
      source: rows.length ? "Usuario · foto" : "Usuario · manual",
      date: date === iso(new Date()) ? now() : time,
      ...(pack ? { pack: decimal(n) } : {}),
    });
    if (!rows.length) close();
    else {
      T("Guardado · " + name + ". Elige otra línea.");
      N(initial?.name || "");
      P("");
      V("1");
      K(false);
    }
  }
  return (
    <form onSubmit={submit}>
      <div className="cols">
        {["Cámara", "Elegir foto"].map((l, i) => (
          <label className="file" key={l}>
            <Camera />
            {l}
            <input
              type="file"
              accept="image/*"
              capture={i ? undefined : "environment"}
              disabled={status === "Leyendo…"}
              onChange={read}
            />
          </label>
        ))}
      </div>
      <small>
        {status ||
          "Las fotos se leen en tu dispositivo. También puedes registrar el precio a mano."}
      </small>
      {result && <p className="notice">{result}</p>}
      {ticket && (
        <div className="ticket">
          <small>
            {ticket.total != null
              ? ticket.matches
                ? "La suma leída coincide con el total del ticket (" +
                  money(ticket.total) +
                  ")."
                : "La suma leída (" +
                  money(ticket.sum) +
                  ") no coincide con el total del ticket (" +
                  money(ticket.total) +
                  "). Revisa los importes."
              : "No se leyó el total del ticket: revisa los importes antes de importar."}
          </small>
          {ticket.items.map((it, i) => (
            <div
              className={"line" + (it.review || !it.price ? " review" : "")}
              key={i}
            >
              <input
                type="checkbox"
                aria-label={"Importar " + it.name}
                checked={it.on}
                onChange={(e) => setItem(i, { on: e.target.checked })}
              />
              <input
                aria-label="Producto"
                value={it.name}
                onChange={(e) => setItem(i, { name: e.target.value })}
              />
              <input
                aria-label={"Precio por " + it.unit}
                inputMode="decimal"
                value={it.price}
                placeholder="€"
                onChange={(e) =>
                  setItem(i, { price: e.target.value, on: true })
                }
              />
              <span>/{it.unit}</span>
            </div>
          ))}
          <button
            type="button"
            className="primary"
            onClick={importTicket}
            disabled={
              !store ||
              !ticket.items.some((it) => it.on && decimal(it.price) > 0)
            }
          >
            Importar{" "}
            {ticket.items.filter((it) => it.on && decimal(it.price) > 0).length}{" "}
            precios
          </button>
        </div>
      )}
      {rows.length > 0 && (
        <div className="ocr">
          {rows.map((r, i) => (
            <button type="button" key={i} onClick={() => select(r)}>
              {r}
            </button>
          ))}
        </div>
      )}
      <div className="cols">
        <label>
          Comercio
          <select
            value={store}
            onChange={(e) => {
              S(e.target.value);
              C(true);
            }}
          >
            <option value="" disabled>
              Elige comercio
            </option>
            {shops.map((x) => (
              <option key={x}>{x}</option>
            ))}
          </select>
        </label>
        <Field
          label="Fecha"
          value={date}
          type="date"
          max={iso(new Date())}
          set={D}
          required
        />
      </div>
      <Field
        label="Producto"
        list="products"
        value={name}
        set={(v) => {
          N(v);
          let f = foods(s).find((f) => norm(f.name) === norm(v));
          if (f) U(f.unit);
        }}
        required
      />
      <datalist id="products">
        {foods(s).map((f) => (
          <option key={id(f)} value={f.name} />
        ))}
      </datalist>
      <Units value={unit} onChange={U} />
      <div className="cols">
        <Amount label={"Cantidad (" + unit + ")"} value={n} set={V} />
        <Amount label="Importe total (€)" value={price} set={P} />
      </div>
      <label className="tick">
        <input
          type="checkbox"
          checked={pack}
          onChange={(e) => K(e.target.checked)}
        />
        Es un único envase indivisible
      </label>
      <button
        className="primary"
        disabled={
          !store ||
          !name.trim() ||
          !valid(decimal(n)) ||
          !(cents > 0 && cents <= 1e7)
        }
      >
        Guardar precio{" "}
        {cents > 0 && Number.isFinite(cents) ? money(cents) + "/" + unit : ""}
      </button>
    </form>
  );
}
const descriptions = {
  ok: "Precio encontrado",
  national: "Sin zona confirmada",
  fallback: "Otra zona",
  plus: "Solo Lidl Plus",
  members_only: "Requiere Lidl Plus",
  empty: "Sin coincidencia",
  catalog: "Catálogo",
  blocked_catalog: "Catálogo · bloqueo",
  blocked: "Consulta bloqueada",
  error: "No disponible",
};
function Detail({ s, w, f, prices }) {
  const k = id(f),
    report = s.reports[k],
    history = [...s.profile.history, ...s.prices]
      .filter((q) => id(q) === k)
      .sort((a, b) => b.date - a.date),
    extra = pairs(w.extras).find(([g]) => id(g) === k),
    list = Object.values(prices.get(k) || {}).sort((a, b) => a.cents - b.cents);
  const expiry = pairs(s.profile.expiry).find(([g]) => id(g) === k)?.[1],
    [date, D] = useState(iso(expiry ? fromTime(expiry) : plus(new Date(), 7))),
    [n, V] = useState(extra ? num(extra[1]) : "");
  const setExpiry = (v) => profile({ expiry: change(s.profile.expiry, f, v) });
  function remind() {
    let day = date.replaceAll("-", ""),
      uid = crypto.randomUUID();
    download(
      [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        "PRODID:-//Chef Compra//ES",
        "BEGIN:VEVENT",
        "UID:" + uid,
        "DTSTAMP:" +
          new Date().toISOString().replace(/[-:]/g, "").split(".")[0] +
          "Z",
        "DTSTART;VALUE=DATE:" + day,
        "SUMMARY:Caduca " + f.name.replace(/[\r\n;,]/g, " "),
        "BEGIN:VALARM",
        "TRIGGER:-PT15H",
        "ACTION:DISPLAY",
        "DESCRIPTION:Revisar caducidad",
        "END:VALARM",
        "END:VEVENT",
        "END:VCALENDAR",
        "",
      ].join("\r\n"),
      "caducidad.ics",
      "text/calendar",
    );
  }
  return (
    <>
      {basket(w).some(([g]) => id(g) === k) && (
        <button
          className="border"
          onClick={() => {
            edit({ pantry: toggle(w.pantry, f) });
            close();
          }}
        >
          <House />
          {has(w.pantry, f) ? "Volver a comprar" : "Ya lo tengo en casa"}
        </button>
      )}
      {extra && (
        <div className="row">
          <Amount
            label={"Cantidad manual (" + f.unit + ")"}
            value={n}
            set={V}
          />
          <button
            className="link"
            disabled={!valid(decimal(n))}
            onClick={() => {
              edit({ extras: change(w.extras, f, decimal(n)) });
              close();
            }}
          >
            Guardar
          </button>
          <button
            aria-label="Quitar cantidad manual"
            onClick={() => {
              edit({ extras: change(w.extras, f, 0) });
              close();
            }}
          >
            <Trash2 />
          </button>
        </div>
      )}
      <div className="actions">
        <button
          className="primary"
          onClick={() => open("Registrar precio", Record, { initial: f })}
        >
          <ReceiptText />
          Registrar precio
        </button>
        <button
          className="border"
          aria-label="Actualizar"
          disabled={s.pending[k]}
          onClick={() => lookup(f)}
        >
          <RefreshCw />
        </button>
      </div>
      <h3>{s.pending[k] ? "Buscando…" : "Precios por " + f.unit}</h3>
      {list.map((q) => (
        <div key={q.store} className="line">
          <div>
            {q.store}
            <small>
              {q.source} · {fmt(q.date)}
            </small>
          </div>
          <b>
            {money(q.cents)}
            <small>+{money(q.cents - list[0].cents)}</small>
          </b>
        </div>
      ))}
      {!list.length && <p>No hay precio comparable. Puedes registrar uno.</p>}
      {report && (
        <details>
          <summary>Resultado de las cinco tiendas</summary>
          {shops.map((x) => (
            <div className="line" key={x}>
              {x}
              <small>{descriptions[report[x]] || "Sin respuesta"}</small>
            </div>
          ))}
        </details>
      )}
      <details>
        <summary>Historial de precios · {history.length}</summary>
        {history.map((q, i) => (
          <div className="line" key={i}>
            <div>
              {q.store}
              <small>
                {fmt(q.date)} · {q.source}
              </small>
            </div>
            {money(q.cents)}
            <button
              aria-label="Borrar precio"
              onClick={() => {
                if (!confirm("¿Borrar este precio?")) return;
                if (s.profile.history.includes(q))
                  profile({
                    history: s.profile.history.filter((x) => x !== q),
                  });
                else save({ prices: s.prices.filter((x) => x !== q) });
              }}
            >
              <Trash2 size={17} />
            </button>
          </div>
        ))}
      </details>
      <details>
        <summary>Caducidad {expiry && fmt(expiry)}</summary>
        <Field label="Fecha" type="date" value={date} set={D} />
        <button
          className="primary"
          disabled={!date}
          onClick={() => {
            setExpiry(
              new Date(date + "T12:00:00").getTime() / 1000 - 978307200,
            );
            toast("Aviso guardado en la app");
          }}
        >
          Guardar aviso
        </button>
        <button className="link" disabled={!date} onClick={remind}>
          <CalendarPlus />
          Añadir al calendario
        </button>
        {expiry && (
          <button onClick={() => setExpiry(null)}>Quitar aviso</button>
        )}
      </details>
    </>
  );
}
function Prices({ s, prices, w }) {
  const [search, Q] = useState("");
  return (
    <>
      <div className="actions">
        <button
          className="primary"
          onClick={() => open("Ticket o etiqueta", Record)}
        >
          <Camera />
          Registrar precio
        </button>
        <button
          className="border"
          onClick={() => {
            catalog();
            basket(w).forEach(([f]) => lookup(f));
            toast("Actualizando la compra");
          }}
        >
          <RefreshCw />
          Actualizar
        </button>
      </div>
      {s.drops.length > 0 && (
        <details>
          <summary>Bajadas de precio · {s.drops.length}</summary>
          {s.drops.map((q, i) => (
            <button
              className="line"
              key={i}
              onClick={() =>
                open(q.name, Detail, { f: { name: q.name, unit: q.unit } })
              }
            >
              {q.name} · {q.store}
              <b>{money(q.cents)}</b>
            </button>
          ))}
          <button onClick={() => save({ drops: [] })}>
            Marcar como vistas
          </button>
        </details>
      )}
      {pairs(s.profile.expiry).map(([f, d]) => (
        <button
          className="line"
          key={id(f)}
          onClick={() => open(f.name, Detail, { f })}
        >
          <Bell />
          {f.name} · caduca {fmt(d)}
        </button>
      ))}
      <label className="search">
        <Search />
        <input
          placeholder="Buscar producto"
          value={search}
          onChange={(e) => Q(e.target.value)}
        />
      </label>
      <div className="list">
        {foods(s)
          .filter((f) => norm(f.name).includes(norm(search)))
          .map((f) => {
            let q = Object.values(prices.get(id(f)) || {}).sort(
              (a, b) => a.cents - b.cents,
            )[0];
            return (
              <button
                key={id(f)}
                className="line"
                onClick={() => open(f.name, Detail, { f })}
              >
                <FoodIcon f={f} />
                <div>
                  {f.name}
                  <small>{q?.store || "Sin precio"}</small>
                </div>
                {q && (
                  <b>
                    {money(q.cents)}/{f.unit}
                  </b>
                )}
                <ChevronRight />
              </button>
            );
          })}
      </div>
    </>
  );
}
function Menu({ w, s }) {
  return (
    <>
      <div className="actions">
        <button
          className="primary"
          onClick={() => open("Planificar semana", Generate)}
        >
          <SlidersHorizontal />
          Generar menú
        </button>
        <button className="border" onClick={() => open("Nueva receta", Recipe)}>
          <Plus />
          Receta
        </button>
      </div>
      <div className="days">
        {Array.from({ length: 7 }, (_, i) => {
          let d = plus(s.date, i);
          return (
            <section
              className={"list" + (iso(d) === iso(new Date()) ? " today" : "")}
              key={i}
            >
              <h3>
                {d.toLocaleDateString("es-ES", { weekday: "long" })} · {day(d)}
              </h3>
              {[0, 1].map((j) => {
                let baseSlot = i * 2 + j,
                  label = j ? "Cena" : "Comida";
                return (
                  <div key={j}>
                    {[
                      baseSlot,
                      ...Object.keys(w.meals)
                        .map(Number)
                        .filter((x) => x >= 14 && x % 14 === baseSlot),
                    ].map((slot) => {
                      let m = w.meals[slot],
                        label = j ? "Cena" : "Comida";
                      return (
                        <button
                          key={slot}
                          className="line"
                          onClick={() =>
                            open(label + " · " + day(d), Meal, { slot })
                          }
                        >
                          {j ? <Moon /> : <Sun />}
                          <div>
                            <small>
                              {label}
                              {m?.person && " · " + m.person}
                            </small>
                            {m?.dish || "Elegir plato"}
                          </div>
                          {m ? (
                            <>
                              <Users size={16} />
                              {m.people}
                            </>
                          ) : (
                            <Plus />
                          )}
                        </button>
                      );
                    })}
                    {w.meals[baseSlot] && (
                      <button
                        className="line"
                        onClick={() =>
                          open(label + " · " + day(d), Meal, {
                            slot: nextSlot(w.meals, baseSlot),
                          })
                        }
                      >
                        <Plus /> Otra {label.toLowerCase()}
                      </button>
                    )}
                  </div>
                );
              })}
            </section>
          );
        })}
      </div>
    </>
  );
}
function Nutrition({ ingredients }) {
  const m = macros(ingredients);
  return (
    <small>
      {m
        ? "≈ " +
          Math.round(m[0]) +
          " kcal · P " +
          num(m[1]) +
          " · HC " +
          num(m[2]) +
          " · G " +
          num(m[3]) +
          " g"
        : "Sin estimación nutricional"}
    </small>
  );
}
function People({ n, set }) {
  return (
    <div className="row">
      Personas
      <div className="units">
        <button disabled={n <= 1} onClick={() => set(n - 1)}>
          −
        </button>
        {n}
        <button disabled={n >= 30} onClick={() => set(n + 1)}>
          +
        </button>
      </div>
    </div>
  );
}
function Meal({ s, w, slot }) {
  let old = w.meals[slot],
    dishes = { ...base, ...s.profile.custom };
  if (old?.ingredients) dishes[old.dish] = old.ingredients;
  let [dish, D] = useState(old?.dish || Object.keys(dishes)[0]),
    [people, P] = useState(old?.people || 2),
    [person, N] = useState(old?.person || ""),
    ingredients = dishes[dish];
  function apply(remove) {
    let meals = { ...w.meals };
    if (remove) delete meals[slot];
    else meals[slot] = { dish, people, ingredients, person: person.trim() };
    edit({ meals });
    if (!remove) pairs(ingredients).forEach(([f]) => lookup(f));
    close();
  }
  return (
    <>
      <label>
        Plato
        <select value={dish} onChange={(e) => D(e.target.value)}>
          {Object.keys(dishes)
            .sort()
            .map((x) => (
              <option key={x}>{x}</option>
            ))}
        </select>
      </label>
      <People n={people} set={P} />
      <Field label="Para quién" placeholder="Todos" value={person} set={N} />
      <small>Por ración</small>
      <Nutrition ingredients={ingredients} />
      <h3>Ingredientes para {people}</h3>
      {pairs(ingredients).map(([f, n]) => (
        <div className="line" key={id(f)}>
          {f.name}
          <b>
            {num(n * people)} {f.unit}
          </b>
        </div>
      ))}
      <button className="primary" onClick={() => apply(false)}>
        Guardar y actualizar compra
      </button>
      {old && (
        <button className="danger" onClick={() => apply(true)}>
          Quitar plato
        </button>
      )}
    </>
  );
}
function Recipe({ s }) {
  const [dish, D] = useState(""),
    [name, N] = useState(""),
    [n, V] = useState(""),
    [unit, U] = useState("kg"),
    [a, A] = useState([]);
  return (
    <>
      <Field label="Nombre del plato" value={dish} set={D} />
      <h3>Ingredientes por persona</h3>
      {pairs(a).map(([f, n]) => (
        <div className="line" key={id(f)}>
          {f.name} · {num(n)} {f.unit}
          <button onClick={() => A(change(a, f, 0))}>
            <Trash2 />
          </button>
        </div>
      ))}
      <Field label="Ingrediente" value={name} set={N} list="ingredients" />
      <datalist id="ingredients">
        {foods(s).map((f) => (
          <option value={f.name} key={id(f)} />
        ))}
      </datalist>
      <div className="cols">
        <Amount label="Cantidad" value={n} set={V} />
        <Units value={unit} onChange={U} />
      </div>
      <button
        className="border"
        disabled={!valid(decimal(n)) || !name.trim()}
        onClick={() => {
          A(change(a, { name: name.trim(), unit }, decimal(n)));
          N("");
          V("");
        }}
      >
        Añadir ingrediente
      </button>
      <button
        className="primary"
        disabled={
          !a.length ||
          !dish.trim() ||
          !!name.trim() ||
          Object.keys({ ...base, ...s.profile.custom }).some(
            (x) => norm(x) === norm(dish),
          )
        }
        onClick={() => {
          profile({ custom: { ...s.profile.custom, [dish.trim()]: a } });
          pairs(a).forEach(([f]) => lookup(f));
          close();
          toast("Receta guardada");
        }}
      >
        Guardar receta
      </button>
    </>
  );
}
function Generate({ s, w, prices }) {
  const [prefs, setPrefs] = useState({
    person: "",
    cream: "",
    protein: "",
    lean: false,
    mild: false,
  });
  const changePref = (k, v) => setPrefs({ ...prefs, [k]: v });
  const [people, P] = useState(2),
    [budget, B] = useState("75"),
    [avoid, A] = useState(""),
    [prefer, F] = useState(""),
    [meals, M] = useState();
  useEffect(() => M(undefined), [people, budget, avoid, prefer, prefs]);
  return (
    <>
      <People n={people} set={P} />
      <Field
        label="Para quién"
        placeholder="Todos"
        value={prefs.person}
        set={(v) => changePref("person", v)}
      />
      <small>
        Se sustituye solo el menú de ese nombre. Las raciones se suman a la
        compra familiar.
      </small>
      <Amount label="Presupuesto semanal (€)" value={budget} set={B} />
      <Field
        label="Preferir"
        placeholder="Pollo, pasta"
        value={prefer}
        set={F}
      />
      <Field label="Excluir" placeholder="Leche, queso" value={avoid} set={A} />
      <h3>Por ración</h3>
      <label>
        Proteínas
        <select
          value={prefs.protein}
          onChange={(e) => changePref("protein", e.target.value)}
        >
          <option value="">Sin límite</option>
          <option value="medium">Media · 10 a &lt;20 g</option>
          <option value="high">Alta · ≥20 g</option>
        </select>
      </label>
      {[
        ["lean", "Baja en grasas · ≤10 g"],
        ["mild", "Sin picante"],
      ].map(([k, label]) => (
        <label key={k} className="tick">
          <input
            type="checkbox"
            checked={prefs[k]}
            onChange={(e) => changePref(k, e.target.checked)}
          />
          {label}
        </label>
      ))}
      <label>
        Crema de verduras
        <select
          value={prefs.cream}
          onChange={(e) => changePref("cream", e.target.value)}
        >
          <option value="">Sin añadir</option>
          {["Carrefour", "Dia", "Aldi"].map((x) => (
            <option key={x}>{x}</option>
          ))}
        </select>
      </label>
      {prefs.cream && (
        <small>
          200 ml el martes y el viernes para cenar, con pollo o lentejas.
        </small>
      )}
      <small>
        Sin límites se busca variedad. P proteínas · HC hidratos · G grasas.
        Estimación USDA con ingredientes declarados, pescado blanco para merluza
        y crema de Dia como referencia. El picante se filtra por nombre.
      </small>
      <p>
        Se comparan nombres e ingredientes con precio. Revisa los alérgenos por
        separado.
      </p>
      <button
        className="border"
        disabled={!valid(decimal(budget))}
        onClick={() =>
          M(
            generate(
              w,
              { ...base, ...s.profile.custom },
              prices,
              s.profile.travel,
              people,
              decimal(budget) * 100,
              avoid,
              prefer,
              prefs,
            ),
          )
        }
      >
        Proponer 14 platos
      </button>
      {meals === null && (
        <p>
          No encontré una combinación. Revisa el presupuesto, filtros y
          productos sin precio.
        </p>
      )}
      {meals && (
        <>
          <h3>
            Estimación ·{" "}
            {money(
              bill(updateWeek(w, { meals }), prices, s.profile.travel).total,
            )}
          </h3>
          {Array.from({ length: 7 }, (_, i) => (
            <div className="line" key={i}>
              {day(plus(s.date, i))}
              <div>
                {[0, 1].map((j) => {
                  const meal = personalMeal(meals, i * 2 + j, prefs.person);
                  return (
                    <div key={j}>
                      {meal.dish}
                      <Nutrition ingredients={meal.ingredients} />
                    </div>
                  );
                })}
              </div>
            </div>
          ))}
          <button
            className="primary"
            onClick={() => {
              edit({ meals });
              close();
            }}
          >
            Guardar menú de {prefs.person.trim() || "todos"}
          </button>
        </>
      )}
    </>
  );
}
function LinkData({ s, kind }) {
  const shared = kind === "week",
    field = shared ? "group" : "privateCode",
    code = s[field],
    [input, I] = useState(""),
    conflict = s.conflicts[kind];
  function link(code) {
    if (code && code === s[shared ? "privateCode" : "group"])
      return toast("Usa un código distinto para cada función");
    localStorage.removeItem("chef.sync." + kind);
    save({ [field]: code });
    show({
      conflicts: { ...s.conflicts, [kind]: null },
      status: { ...s.status, [kind]: "" },
    });
    tick();
  }
  return (
    <section className="settings">
      <h2>{shared ? "Lista familiar" : "Mis dispositivos"}</h2>
      <p>
        {shared
          ? "Comparte la compra y el menú de cada semana con tu familia. Introduce el código de la app de iOS o crea un grupo."
          : "Sincroniza recetas, precios manuales, códigos, preferencias y caducidades. Usa un código privado diferente al familiar."}
      </p>
      {code ? (
        <>
          <b>{s.status[kind] || "Conectando…"}</b>
          {conflict && (
            <>
              <p>Hay dos versiones. Selecciona la que quieres conservar.</p>
              <button className="border" onClick={() => resolve(kind, false)}>
                Usar la del servidor
              </button>
              <button
                className="danger"
                onClick={() => {
                  if (confirm("¿Sustituir la copia remota?"))
                    resolve(kind, true);
                }}
              >
                Usar la de este dispositivo
              </button>
            </>
          )}
          <details>
            <summary>Mostrar código privado</summary>
            <code>{code}</code>
            <button
              className="link"
              onClick={async () => {
                try {
                  await navigator.clipboard.writeText(code);
                  toast("Código copiado");
                } catch {
                  toast("Selecciona el código para copiarlo");
                }
              }}
            >
              <Copy />
              Copiar
            </button>
          </details>
          <button className="danger" onClick={() => link("")}>
            Desconectar
          </button>
        </>
      ) : (
        <>
          <Field
            label="Código"
            placeholder="Pega el código aquí"
            value={input}
            set={I}
          />
          <div className="cols">
            <button
              className="primary"
              disabled={
                !/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(
                  input.trim(),
                )
              }
              onClick={() => link(input.trim().toUpperCase())}
            >
              Vincular
            </button>
            <button
              className="border"
              onClick={() => link(crypto.randomUUID().toUpperCase())}
            >
              Crear código
            </button>
          </div>
        </>
      )}
    </section>
  );
}
function Settings({ s, w }) {
  const [cp, C] = useState(s.profile.cp),
    [travel, T] = useState(num(s.profile.travel / 100)),
    [lidl, L] = useState(s.profile.lidlPlus);
  useEffect(() => {
    C(s.profile.cp);
    T(num(s.profile.travel / 100));
    L(s.profile.lidlPlus);
  }, [s.profile.cp, s.profile.travel, s.profile.lidlPlus]);
  return (
    <div className="settingsgrid">
      <AboutLink open={open} />
      <section className="settings">
        <h2>Preferencias</h2>
        <Field label="Código postal" value={cp} inputMode="numeric" set={C} />
        <Amount label="Coste por tienda adicional (€)" value={travel} set={T} />
        <label className="tick">
          <input
            type="checkbox"
            checked={lidl}
            onChange={(e) => L(e.target.checked)}
          />{" "}
          Incluir ofertas Lidl Plus
        </label>
        <button
          className="primary"
          disabled={
            !/^(0[1-9]|[1-4]\d|5[0-2])\d{3}$/.test(cp) ||
            !travel ||
            !(decimal(travel) >= 0 && decimal(travel) <= 1000)
          }
          onClick={() => {
            profile({
              cp,
              travel: Math.round(decimal(travel) * 100),
              lidlPlus: lidl,
            });
            basket(w).forEach(([f]) => lookup(f));
            toast("Preferencias guardadas");
          }}
        >
          Guardar y actualizar
        </button>
        <p>
          Enviamos producto, unidad, código postal y preferencia Lidl Plus al
          consultar precios. Carrefour usa su catálogo general.
        </p>
      </section>
      <LinkData s={s} kind="week" />
      <LinkData s={s} kind="profile" />
      <section className="settings">
        <h2>Copias y acceso</h2>
        <p>
          Guarda la copia en un lugar privado. Incluye las semanas y precios de
          este dispositivo. Los códigos de vinculación quedan fuera.
        </p>
        <button
          className="link"
          onClick={() =>
            download(backup(), "Chef-" + iso(new Date()) + ".json")
          }
        >
          <Download />
          Exportar datos
        </button>
        <label className="file">
          Importar copia de Chef Compra
          <input
            type="file"
            accept=".json,application/json"
            onChange={async (e) => {
              try {
                let file = e.target.files[0];
                if (
                  file &&
                  confirm(
                    "¿Sustituir los datos locales por la copia y desvincular los códigos? Podrás vincularlos de nuevo.",
                  )
                ) {
                  restore(await file.text());
                  location.reload();
                }
              } catch {
                toast("Copia no válida");
              }
            }}
          />
        </label>
        <h3>Instalar en el iPhone</h3>
        <p>
          En Safari pulsa Compartir y Añadir a pantalla de inicio. Abre el icono
          antes de vincular los códigos. Guarda una copia antes de borrar los
          datos del navegador.
        </p>
      </section>
    </div>
  );
}
createRoot(document.getElementById("root")).render(<App />);
