const bytes = (s) => new TextEncoder().encode(s);
const sha = (s) => crypto.subtle.digest("SHA-256", bytes(s));
export async function channel(code, slot) {
  const token = Array.from(
    new Uint8Array(await sha("chef:" + code + slot)),
    (x) => x.toString(16).padStart(2, "0"),
  ).join("");
  const key = await crypto.subtle.importKey(
    "raw",
    await sha(code),
    "AES-GCM",
    false,
    ["encrypt", "decrypt"],
  );
  async function seal(value) {
    const iv = crypto.getRandomValues(new Uint8Array(12));
    const data = await crypto.subtle.encrypt(
      { name: "AES-GCM", iv },
      key,
      bytes(JSON.stringify(value)),
    );
    return new Uint8Array([...iv, ...new Uint8Array(data)]);
  }
  async function open(data) {
    const plain = await crypto.subtle.decrypt(
      { name: "AES-GCM", iv: data.slice(0, 12) },
      key,
      data.slice(12),
    );
    return JSON.parse(new TextDecoder().decode(plain));
  }
  const headers = { Authorization: "Bearer " + token };
  return {
    open,
    seal,
    token,
    async get() {
      let r = await fetch("./family.php", { headers, cache: "no-store" });
      if (r.status === 204) return null;
      if (r.status !== 200) throw Error("Sin conexión");
      return open(await r.arrayBuffer());
    },
    async put(value) {
      let r = await fetch("./family.php", {
        method: "POST",
        headers: { ...headers, "X-Revision": String(value.revision - 1) },
        body: await seal(value),
      });
      if (r.status !== 204) throw Error("Sincronización pendiente");
    },
  };
}
export function canonical(v) {
  if (Array.isArray(v)) return v.map(canonical);
  if (v && typeof v === "object")
    return Object.fromEntries(
      Object.keys(v)
        .sort()
        .map((k) => [k, canonical(v[k])]),
    );
  return v;
}
export const equal = (a, b) =>
  JSON.stringify(canonical(a)) === JSON.stringify(canonical(b));
