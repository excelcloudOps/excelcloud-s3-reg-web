import { access, readFile } from "node:fs/promises";

const required = [
  "website/index.html",
  "website/confirmation.html",
  "website/assets/styles.css",
  "website/assets/app.js",
  "website/assets/confirmation.js"
];

for (const file of required) await access(file);
for (const page of ["website/index.html", "website/confirmation.html"]) {
  const html = await readFile(page, "utf8");
  for (const token of ["<!doctype html>", "<meta name=\"viewport\"", "</html>"]) {
    if (!html.toLowerCase().includes(token.toLowerCase())) throw new Error(`${page} is missing ${token}`);
  }
  if (/http:\/\//i.test(html)) throw new Error(`${page} contains an insecure HTTP URL`);
}
console.log("Site validation passed.");
