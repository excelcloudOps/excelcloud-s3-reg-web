import { cp, mkdir, rm, writeFile } from "node:fs/promises";

await rm("dist", { recursive: true, force: true });
await mkdir("dist", { recursive: true });
await cp("website", "dist", { recursive: true });
await writeFile("dist/build-info.json", JSON.stringify({
  repository: process.env.GITHUB_REPOSITORY ?? "local",
  commit: process.env.GITHUB_SHA ?? "local",
  runNumber: process.env.GITHUB_RUN_NUMBER ?? "0",
  builtAt: new Date().toISOString()
}, null, 2));
console.log("Static website assembled in dist/.");
