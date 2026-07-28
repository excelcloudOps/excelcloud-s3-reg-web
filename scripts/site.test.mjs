import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

test("registration page links to confirmation page logic", async () => {
  const js = await readFile("website/assets/app.js", "utf8");
  assert.match(js, /confirmation\.html/);
});

test("both pages have titles", async () => {
  for (const file of ["website/index.html", "website/confirmation.html"]) {
    const html = await readFile(file, "utf8");
    assert.match(html, /<title>.+<\/title>/s);
  }
});
