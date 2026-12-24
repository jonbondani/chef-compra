import { chromium } from "playwright";
import assert from "node:assert/strict";
const browser = await chromium.launch({ channel: "chrome" });
try {
  const p = await browser.newPage();
  p.setDefaultTimeout(10000);
  p.on("dialog", (d) => d.accept());
  await p.goto(process.argv[2]);
  await p.getByText("Ajustes", { exact: true }).click();
  await p.locator("input[type=file]").setInputFiles(process.argv[3]);
  await p.waitForFunction(
    () =>
      JSON.parse(localStorage.getItem("chefCompra.v1") || "{}").profile?.custom
        ?.Propia,
  );
  await p.reload();
  const data = await p.evaluate(() =>
    JSON.parse(localStorage.getItem("chefCompra.v1")),
  );
  assert.equal(data.profile.history[0].cents, 125);
  assert.equal(data.profile.codes["12345678"].name, "Arroz");
  assert.equal(data.weeks["2026-12-21"].meals[1].people, 2);
  console.log("OK · copia de Swift importada y recuperada");
} finally {
  await browser.close();
}
