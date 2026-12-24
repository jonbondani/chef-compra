import { mkdirSync, copyFileSync, readFileSync, writeFileSync } from "node:fs";
mkdirSync("public/ocr", { recursive: true });
for (let [src, name] of [
  ["tesseract.js/dist/worker.min.js", "worker.min.js"],
  [
    "tesseract.js-core/tesseract-core-lstm.wasm.js",
    "tesseract-core-lstm.wasm.js",
  ],
  [
    "@tesseract.js-data/spa/4.0.0_best_int/spa.traineddata.gz",
    "spa.traineddata.gz",
  ],
])
  copyFileSync("node_modules/" + src, "public/ocr/" + name);
copyFileSync("../ios/App/Prices.json", "src/seed.json");
copyFileSync(
  "../ios/App/Assets.xcassets/AppIcon.appiconset/Chef.png",
  "public/icon.png",
);
let recipes = {};
for (const [, dish, body] of readFileSync(
  "../ios/App/Model.swift",
  "utf8",
).matchAll(/"([^"\n]+)": \[([^\]]*ingredient[^\]]*)\]/g)) {
  recipes[dish] = Array.from(
    body.matchAll(/ingredient\("([^"]+)", ([\d.]+)(?:, "(\w+)")?\)/g),
    ([, name, n, unit = "kg"]) => [{ name, unit }, +n],
  ).flat();
}
if (Object.keys(recipes).length !== 12) throw Error("Revisar recetas de iOS");
writeFileSync("src/recipes.json", JSON.stringify(recipes));
const nutrition = readFileSync("../ios/App/Model.swift", "utf8").match(
  /nutritionJSON =\s*#"(.*)"#/,
)[1];
writeFileSync("src/nutrition.json", JSON.stringify(JSON.parse(nutrition)));
