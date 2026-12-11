#!/usr/bin/env node
// Every @acme/ui subpath export is documented in the component library page.
// CI runs it last in `pnpm lint:ws`, so it never hides sherif output. It
// replaced an edit-time hook.
import { readFileSync } from "node:fs";

const read = (p) => readFileSync(new URL(`../${p}`, import.meta.url), "utf8");
const DOC = "internal-docs/frontend/component-library.md";
const doc = read(DOC);
const exports = Object.keys(
  JSON.parse(read("packages/ui/package.json")).exports ?? {},
);
const missing = exports
  .filter((key) => key !== ".")
  .map((key) => key.replace(/^\.\//, ""))
  .filter((base) => {
    const escaped = base.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    return !new RegExp(`(\\./|@acme/ui/)${escaped}([^a-zA-Z0-9-]|$)`, "m").test(
      doc,
    );
  });

if (missing.length > 0) {
  console.error(`@acme/ui exports missing from ${DOC}:`);
  for (const base of missing) console.error(`  ./${base}`);
  console.error("Document each one there, or remove the dangling export.");
  process.exit(1);
}
