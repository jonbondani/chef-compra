import { webkit } from "playwright";
import assert from "node:assert/strict";
const b = await webkit.launch();
try {
  const p = await b.newPage({
    viewport: { width: 390, height: 844 },
    locale: "es-ES",
  });
  p.setDefaultTimeout(12000);
  const errors = [];
  p.on("pageerror", (e) => errors.push(e.message));
  let url = process.argv[2] || "http://127.0.0.1:4381/";
  if (url.startsWith("http://127")) {
    await p.route("**/prices.php", (r) => r.fulfill({ json: [] }));
    await p.route("**/search.php", (r) =>
      r.fulfill({ json: { prices: [], status: {} } }),
    );
  }
  await p.goto(url);
  await p.getByText("Compra rápida").waitFor();
  await p.evaluate(() => navigator.serviceWorker.ready.then(() => true));
  await p.screenshot({ path: "../../../work/home11.png" });
  await p.locator(".quick button").filter({ hasText: "Arroz" }).click();
  await p.getByText("Añadir a mi compra").click();
  await p.locator(".check").click();
  await p.locator(".insights button").first().click();
  await p.locator(".weeklog summary").click();
  await p.getByLabel("Total pagado").fill("2,71");
  await p.getByText("Guardar importe").click();
  await p.getByText(/2,71.*confirmado/).waitFor();
  await p.reload();
  await p.locator(".insights button").first().click();
  await p.getByText(/2,71.*confirmado/).waitFor();
  const close = () => p.getByRole("button", { name: "Cerrar" }).click();
  await close();
  await p.locator(".insights button").last().click();
  await p.locator("dialog input").fill("Arroz");
  await p.locator("dialog summary").first().click();
  await p.locator(".barrow").first().waitFor();
  await close();
  await p.getByText("Ajustes", { exact: true }).click();
  await p.locator(".aboutlink").click();
  await p.getByText("Comprobar actualizaciones").click();
  await p.getByText(/Tienes la última versión/).waitFor();
  await p.screenshot({ path: "../../../work/about11.png" });
  assert.deepEqual(errors, []);
  console.log("OK historial, corrección, persistencia, análisis y versión");
} finally {
  await b.close();
}
