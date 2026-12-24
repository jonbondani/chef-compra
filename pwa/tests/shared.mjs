import { chromium } from "playwright";
import { channel } from "../src/sync.js";
import { createHash } from "node:crypto";
import { key, monday } from "../src/model.js";
import fs from "node:fs";
const root = process.argv[2];
if (!root) throw Error("Falta URL de prueba");
const b = await chromium.launch({ channel: "chrome" });
try {
  const [a, c] = await Promise.all([b.newPage(), b.newPage()]);
  const group = crypto.randomUUID().toUpperCase(),
    personal = crypto.randomUUID().toUpperCase();
  if (process.argv[3]) {
    const ids = [];
    for (const [code, slot] of [
      [group, key(monday())],
      [personal, "profile-v1"],
    ]) {
      const { token } = await channel(code, slot);
      ids.push(createHash("sha256").update(token).digest("hex"));
    }
    fs.writeFileSync(process.argv[3], ids.join("\n"));
  }
  for (const p of [a, c]) {
    p.setDefaultTimeout(20000);
    p.on("pageerror", console.error);
    await p.goto(root);
    await p.getByText("Ajustes", { exact: true }).click();
    for (const [i, code] of [group, personal].entries()) {
      let section = p.locator(".settings").nth(i + 1);
      await section.locator("input").fill(code);
      await section.getByText("Vincular").click();
    }
  }
  await a.getByText("Compra", { exact: true }).click();
  await a.locator(".quick button").first().click();
  await a.getByText("Añadir a mi compra").click();
  await a.getByText("Ajustes", { exact: true }).click();
  await a.getByLabel("Coste por tienda adicional").fill("1,75");
  await a.getByText("Guardar y actualizar").click();
  await c.getByLabel("Coste por tienda adicional").evaluate((e) => e.blur());
  await c.waitForFunction(
    () =>
      JSON.parse(localStorage.getItem("chefCompra.v1")).profile.travel === 175,
  );
  await c.getByText("Compra", { exact: true }).click();
  await c.locator(".item .check").first().click();
  await a.getByText("Compra", { exact: true }).click();
  await a.locator(".check.c1").waitFor();
  console.log("OK · dos navegadores, perfil y lista de ida y vuelta");
} finally {
  await b.close();
}
