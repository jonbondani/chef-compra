import fs from "node:fs";
const assets = fs
  .readdirSync("dist", { recursive: true })
  .filter(
    (x) =>
      fs.statSync("dist/" + x).isFile() &&
      x !== "sw.js" &&
      x !== "version.json",
  );
fs.writeFileSync(
  "dist/sw.js",
  'const version="chef-' +
    Date.now() +
    '",files=' +
    JSON.stringify(assets) +
    ";\n" +
    fs.readFileSync("sw.js"),
);
