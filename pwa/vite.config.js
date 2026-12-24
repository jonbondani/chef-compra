import fs from "node:fs";
export default {
  base: "./",
  define: { __RELEASE__: fs.readFileSync("public/version.json", "utf8") },
  build: { target: "safari16" },
};
