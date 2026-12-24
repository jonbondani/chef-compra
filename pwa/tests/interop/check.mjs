import { channel } from "../../src/sync.js";
import fs from "node:fs";
const ch = await channel("TEST", "test");
for (let file of ["week", "profile"]) {
  let path = process.argv[2] + "/" + file;
  let data = await ch.open(fs.readFileSync(path));
  if (file === "week") {
    data.week.done.push(data.week.extras[0]);
    data.week.meals[1].people = 4;
  } else data.profile.cp = "28002";
  fs.writeFileSync(path, await ch.seal(data));
}
