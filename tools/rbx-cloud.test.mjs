import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { withTestPlace } from "./rbx-cloud.mjs";
import { withTemporaryPlace } from "./lib/toolchain.mjs";

const cwd = fileURLToPath(new URL("../", import.meta.url));
const project = "default.project.json";

test("overlapping local checks clean up only their own output", async () => {
  let first, second;
  await withTemporaryPlace(async (one) => {
    first = one;
    fs.writeFileSync(one, "running");
    await assert.rejects(withTemporaryPlace((two) => {
      second = two;
      assert.notEqual(path.dirname(one), path.dirname(two));
      fs.writeFileSync(two, "partial");
      throw new Error("interrupted check");
    }), /interrupted check/);
    assert.equal(fs.existsSync(path.dirname(second)), false);
    assert.equal(fs.readFileSync(one, "utf8"), "running");
  });
  assert.equal(fs.existsSync(path.dirname(first)), false);
});

test("a supplied place never enters the cleanup path", async () => {
  const place = path.join(cwd, "owner.rbxl");
  assert.equal(await withTestPlace({ place }, (file) => file), place);
});

for (const scenario of ["success", "build failure", "consumer failure"]) {
  test(`temporary Rojo output is isolated and removed after ${scenario}`, async () => {
    let built;
    const run = withTestPlace({
      cwd,
      project: scenario === "build failure" ? "missing-test-project.project.json" : project,
      log: (message) => { built = message.split(" -> ").at(-1); },
    }, async (file) => {
      await Promise.resolve();
      assert.equal(file, built);
      assert.ok(fs.statSync(file).size > 0);
      if (scenario === "consumer failure") throw new Error("mock failure");
      return 42;
    });
    if (scenario === "success") assert.equal(await run, 42);
    else await assert.rejects(run, scenario === "build failure" ? /rojo build failed/ : /mock failure/);
    assert.equal(path.dirname(path.dirname(built)), path.resolve(os.tmpdir()));
    assert.equal(fs.existsSync(path.dirname(built)), false);
  });
}
