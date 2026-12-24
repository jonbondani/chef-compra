import React, { useState } from "react";
import {
  ChevronRight,
  Info,
  History,
  ChartNoAxesCombined,
  RefreshCw,
} from "lucide-react";
import { archive, analytics, id, shops, plus, key } from "./model";
import { save, current, toast } from "./store";
const money = (n) =>
  (n / 100).toLocaleString("es-ES", { style: "currency", currency: "EUR" });
const stamp = (d) =>
  new Date(d).toLocaleString("es-ES", {
    dateStyle: "short",
    timeStyle: "short",
  });
const day = (d) =>
  d.toLocaleDateString("es-ES", { day: "numeric", month: "short" });
const release = __RELEASE__;
export function About({ s, upgrade, apply }) {
  const [status, set] = useState("");
  async function check() {
    set("Comprobando…");
    try {
      const r = await fetch("./version.json?t=" + Date.now(), {
        cache: "no-store",
      });
      if (!r.ok) throw Error();
      const latest = await r.json();
      const reg = await navigator.serviceWorker?.getRegistration();
      await reg?.update();
      if (reg?.waiting)
        return set("Nueva versión disponible. Pulsa Actualizar ahora.");
      set(
        latest.build > release.build || reg?.installing
          ? "Actualización disponible. Espera al aviso o vuelve a abrir la app."
          : "Tienes la última versión publicada.",
      );
    } catch {
      set("No se pudo comprobar. Revisa la conexión.");
    }
  }
  return (
    <div className="about">
      <div className="line">
        <img
          width="58"
          style={{ borderRadius: 15 }}
          src="./chef-192.png"
          alt=""
        />
        <div>
          Versión {release.version} ({release.build})
          <small>
            Publicada el{" "}
            {new Date(release.date + "T12:00").toLocaleDateString("es-ES")}
          </small>
        </div>
      </div>
      <button
        className="primary"
        onClick={() => (upgrade ? apply(upgrade) : check())}
      >
        <RefreshCw />
        {upgrade ? "Actualizar ahora" : "Comprobar actualizaciones"}
      </button>
      <p role="status">{status}</p>
      <h3>Última sincronización</h3>
      {["week", "profile"].map((k) => {
        const linked = k === "week" ? s.group : s.privateCode;
        const date = linked && localStorage.getItem("chef.sync." + k);
        return (
          <div className="line" key={k}>
            <div>
              {k === "week" ? "Lista familiar" : "Mis dispositivos"}
              <small>
                {linked ? s.status[k] || "Pendiente" : "Sin vincular"}
              </small>
            </div>
            {date ? stamp(+date) : "—"}
          </div>
        );
      })}
      <h3>Historial de novedades</h3>
      {release.releases.map((r) => (
        <div className="line" key={r.version}>
          <div>
            {r.version} ·{" "}
            {new Date(r.date + "T12:00").toLocaleDateString("es-ES")}
            <small>{r.notes}</small>
          </div>
        </div>
      ))}
    </div>
  );
}
export function AboutLink({ open }) {
  return (
    <button
      className="line aboutlink"
      onClick={() => open("Acerca de Chef Compra", About)}
    >
      <Info />
      <div>
        Acerca de Chef Compra
        <small>Versión {release.version} · Novedades y sincronización</small>
      </div>
      <ChevronRight />
    </button>
  );
}
function Correct({ p, slot }) {
  const [paid, set] = useState(p.paid != null ? String(p.paid / 100) : ""),
    [shop, S] = useState(p.store || "");
  const n = Number(paid.replace(",", "."));
  return (
    <details>
      <summary>
        {p.food.name}{" "}
        {p.amount
          ? Number(p.amount.toFixed(3)).toLocaleString("es-ES") +
            " " +
            p.food.unit
          : ""}
        <small>
          {p.store || "Sin tienda"} ·{" "}
          {p.paid != null
            ? money(p.paid) + " pagado"
            : p.estimate != null
              ? money(p.estimate) + " estimado"
              : "Sin importe"}
          {p.date ? " · " + stamp((p.date + 978307200) * 1000) : ""}
        </small>
      </summary>
      <label>
        Comercio
        <select value={shop} onChange={(e) => S(e.target.value)}>
          <option value="">Sin tienda</option>
          {shops.map((x) => (
            <option key={x}>{x}</option>
          ))}
        </select>
      </label>
      <label>
        Total pagado (€)
        <input
          inputMode="decimal"
          placeholder="Importe de la línea del ticket"
          value={paid}
          onChange={(e) => set(e.target.value)}
        />
      </label>
      <button
        className="link"
        disabled={paid.trim() !== "" && !(n >= 0 && n <= 100000)}
        onClick={() => {
          const { weeks } = current(),
            w = weeks[slot];
          const purchases = [
            ...(w.purchases || []).filter((x) => id(x.food) !== id(p.food)),
            {
              ...p,
              store: shop || undefined,
              paid: paid.trim() ? Math.round(n * 100) : undefined,
            },
          ];
          save({ weeks: { ...weeks, [slot]: { ...w, purchases } } });
          toast("Importe actualizado");
        }}
      >
        Guardar importe
      </button>
    </details>
  );
}
export function HistoryView({ s }) {
  const weeks = archive(s.weeks);
  return (
    <>
      <p>
        Productos marcados en cesta. Toca una línea para confirmar el importe
        pagado. Las estimaciones excluyen desplazamientos.
      </p>
      {!weeks.length && (
        <p>Marca un producto como comprado para empezar el historial.</p>
      )}
      {weeks.map(({ slot, lines, date, paid, estimate, missing }) => (
        <section className="weeklog" key={slot}>
          <h3>
            {day(date)} – {day(plus(date, 6))} {plus(date, 6).getFullYear()}
          </h3>
          <b>{money(paid)} confirmado</b>
          <small>
            {money(estimate)} estimado sin confirmar · {missing} sin importe
          </small>
          {lines.map((p) => (
            <Correct key={id(p.food)} p={p} slot={slot} />
          ))}
        </section>
      ))}
    </>
  );
}
function Analysis({ s, prices }) {
  const [query, Q] = useState("");
  const rows = analytics([...s.prices, ...s.profile.history], prices).filter(
    (r) => r.f.name.toLowerCase().includes(query.toLowerCase()),
  );
  return (
    <>
      <p>
        Último precio registrado por comercio. La diferencia es por kg, litro o
        unidad. Comprueba las variedades y formatos. Los cambios comparan la
        misma referencia con su primer registro de los 30 días anteriores.
      </p>
      <input
        placeholder="Buscar producto"
        value={query}
        onChange={(e) => Q(e.target.value)}
      />
      {!rows.length && <p>Sin precios para esta búsqueda.</p>}
      {rows.map(({ f, list, spread, changes }) => (
        <details key={id(f)}>
          <summary>
            {f.name} · desde {money(list[0].cents)}/{f.unit}
            <small>
              {list[0].store} ·{" "}
              {list.length > 1
                ? money(spread) + " de diferencia"
                : "Una tienda"}{" "}
              ·{" "}
              {changes.length
                ? changes.filter((c) => c.delta < 0).length +
                  " bajadas, " +
                  changes.filter((c) => c.delta > 0).length +
                  " subidas"
                : "Sin serie comparable"}
            </small>
          </summary>
          {list.map((q) => {
            const c = changes.find((x) => x.q === q);
            return (
              <div key={q.store} className="barrow">
                <div className="row">
                  {q.store}
                  <b>{money(q.cents)}</b>
                </div>
                <div className="track">
                  <div
                    style={{
                      width: (100 * q.cents) / list.at(-1).cents + "%",
                      background: q === list[0] ? "#08734a" : "#a7c7b5",
                    }}
                  />
                </div>
                <small>
                  {q.source} · {day(new Date((q.date + 978307200) * 1000))}
                </small>
                {c && (
                  <small>
                    {c.delta > 0 ? "+" : ""}
                    {money(c.delta)} (
                    {((100 * c.delta) / c.before.cents).toFixed(1)} %) desde{" "}
                    {day(new Date((c.before.date + 978307200) * 1000))}
                  </small>
                )}
              </div>
            );
          })}
        </details>
      ))}
    </>
  );
}
export function Dashboard({ s, prices, open }) {
  const w = archive(s.weeks)[0],
    rows = analytics([...s.prices, ...s.profile.history], prices);
  const changes = rows.flatMap((r) => r.changes);
  return (
    <div className="insights">
      <button onClick={() => open("Historial de compras", HistoryView)}>
        <span>
          <History />
          <ChevronRight />
        </span>
        Historial de compras
        <small>
          {w
            ? day(w.date) + " · " + w.lines.length + " en cesta"
            : "Sin compras aún"}
        </small>
      </button>
      <button onClick={() => open("Análisis de precios", Analysis)}>
        <span>
          <ChartNoAxesCombined />
          <ChevronRight />
        </span>
        Análisis de precios
        <small>
          {changes.some((c) => c.delta)
            ? changes.filter((c) => c.delta < 0).length +
              " bajadas · " +
              changes.filter((c) => c.delta > 0).length +
              " subidas"
            : rows.filter((r) => r.list.length > 1).length +
              " productos comparados"}
        </small>
      </button>
    </div>
  );
}
