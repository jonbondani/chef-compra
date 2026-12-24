self.addEventListener("install", (e) =>
  e.waitUntil(
    caches
      .open(version)
      .then((c) =>
        c.addAll(files.map((f) => new Request(f, { cache: "reload" }))),
      ),
  ),
);
self.addEventListener("message", (e) => {
  if (e.data === "update") self.skipWaiting();
});
self.addEventListener("activate", (e) =>
  e.waitUntil(
    (async () => {
      for (const k of await caches.keys())
        if (k.startsWith("chef-") && k !== version) await caches.delete(k);
      await clients.claim();
    })(),
  ),
);
self.addEventListener("fetch", (e) => {
  const u = new URL(e.request.url);
  if (!u.href.startsWith(self.registration.scope) || e.request.method !== "GET")
    return;
  const name =
    u.pathname.slice(new URL(self.registration.scope).pathname.length) ||
    "index.html";
  if (files.includes(name))
    e.respondWith(
      caches
        .open(version)
        .then(async (c) => (await c.match(name)) || fetch(e.request)),
    );
});
