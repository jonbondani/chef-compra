import { chromium, webkit } from "playwright";
import assert from "node:assert/strict";
import fs from "node:fs";
const root = process.argv[2] || "http://127.0.0.1:4381/";
const browser = process.env.WK
  ? await webkit.launch()
  : await chromium.launch({ channel: "chrome", headless: true });
try {
  const ctx = await browser.newContext({
    viewport: { width: 390, height: 844 },
    locale: "es-ES",
  });
  const p = await ctx.newPage();
  const errors = [];
  p.on("pageerror", (e) => {
    errors.push(e.message);
    console.log(e.message);
  });
  p.on("response", (r) => {
    if (r.status() >= 400) console.log(r.status(), r.url());
  });
  if (root.includes("127.0.0.1")) {
    await ctx.route("**/prices.php", (r) =>
      r.fulfill({ json: JSON.parse(fs.readFileSync("src/seed.json")) }),
    );
    await ctx.route("**/search.php", (r) =>
      r.fulfill({ json: { prices: [], status: {} } }),
    );
  }
  p.setDefaultTimeout(7500);
  await p.goto(root);
  const click = (s) =>
    p
      .getByText(s, { exact: !["Arroz", "Elegir plato"].includes(s) })
      .first()
      .click();
  await p.getByText("Compra rápida").waitFor();
  for (const width of [390, 768, 1440]) {
    await p.setViewportSize({ width, height: 844 });
    await p.screenshot({ path: "../../../work/view" + width + ".png" });
    assert(
      await p.evaluate(
        () => document.documentElement.scrollWidth <= innerWidth,
      ),
    );
  }
  await p.setViewportSize({ width: 390, height: 844 });
  await click("Arroz");
  await click("Añadir a mi compra");
  await click("Menú");
  await click("Elegir plato");
  await click("Guardar y actualizar compra");
  await click("Compra");
  await p
    .getByText(/1,16 kg/)
    .first()
    .waitFor();
  await click("Mejor combinación");
  await p.getByRole("dialog").getByText("Lidl").click();
  await click("Arroz");
  await click("Ya lo tengo en casa");
  await click("Precios");
  await click("Registrar precio");
  const image = await p.evaluate(() => {
    let c = document.createElement("canvas");
    c.width = 800;
    c.height = 320;
    let ctx = c.getContext("2d");
    ctx.fillStyle = "#fff";
    ctx.fillRect(0, 0, 800, 320);
    ctx.font = "42px Arial";
    ctx.fillStyle = "#111";
    ctx.fillText("MERCADONA", 50, 80);
    ctx.fillText("ARROZ     2,35", 50, 170);
    ctx.fillText("LECHE     0,95", 50, 245);
    return c.toDataURL().split(",")[1];
  });
  await p
    .locator("input[type=file]")
    .last()
    .setInputFiles({
      name: "ticket.png",
      mimeType: "image/png",
      buffer: Buffer.from(image, "base64"),
    });
  await p.locator(".ocr button").first().waitFor({ timeout: 30000 });
  console.log("OCR", await p.locator(".ocr").innerText());
  await p.getByRole("button", { name: "Cerrar" }).click();
  await click("Ajustes");
  await p.getByText("Mis dispositivos").waitFor();
  await p.evaluate(() => navigator.serviceWorker.ready.then(() => true));
  await ctx.setOffline(true);
  await p.reload();
  await p
    .getByText(/1,16 kg/)
    .first()
    .waitFor();
  assert.deepEqual(errors, []);
  console.log(
    "OK · compra, menú, despensa, OCR, persistencia y arranque sin red",
  );
} finally {
  await browser.close();
}
