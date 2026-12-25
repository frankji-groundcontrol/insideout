// Bundles the worker into the web app. The result is committed, so building or
// running the app needs no Node; `--check` fails when it no longer matches.
// The licences of everything bundled are written next to it.
import { build } from "esbuild";
import { builtinModules } from "node:module";
import { mkdir, readdir, readFile, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";

const here = (p) => fileURLToPath(new URL(p, import.meta.url));
const dir = here("../web/coach/");

// Pi's compaction is part of its command-line agent, so its files name Node's
// modules at the top. None is used on the paths src/compact.js takes: each gets
// a stand-in that loads, and says so if something does call it. just-bash gets
// none: it has a browser build.
const noNode = {
  name: "no-node",
  setup(b) {
    const names = builtinModules.filter((m) => !m.startsWith("_") && m !== "zlib").join("|");
    const standIn = ({ path, importer }) => (importer.includes("/just-bash/") ? undefined : { path, namespace: "no-node" });
    b.onResolve({ filter: new RegExp(`^(node:)?(${names})$`) }, standIn);
    b.onResolve({ filter: /^\.{1,2}\/(.*\/)?config\.js$/ }, (a) => (a.importer.includes("/pi-coding-agent/dist/") ? standIn(a) : undefined)); // finds itself on disk
    b.onResolve({ filter: /^@earendil-works\/pi-ai\/compat$/ }, standIn); // every provider's client
    // The same for the globals `global` and `process`, in those packages only.
    b.onLoad({ filter: /node_modules\/(@earendil-works\/pi-coding-agent|cross-spawn|isexe|path-key|shebang-command|which)\/.*\.js$/ }, async ({ path }) => ({
      contents: `const global = globalThis, process = { env: {}, versions: {}, argv: [], platform: "browser", execPath: "", cwd: () => "/" };\n${await readFile(path, "utf8")}`,
    }));
    b.onLoad({ filter: /./, namespace: "no-node" }, ({ path }) => ({
      contents: `const standIn = new Proxy({}, {
        get: (_, name) => name === "__esModule" ? false : () => { throw new Error("not in a browser: ${path} " + String(name)); },
        getPrototypeOf: () => standIn, // esbuild copies a module's names, and this has none to copy
      });
      module.exports = standIn;`,
    }));
  },
};

const { outputFiles, metafile } = await build({
  absWorkingDir: here("."),
  entryPoints: ["src/worker.js"],
  bundle: true,
  minify: true,
  format: "iife",
  platform: "browser",
  target: "es2022",
  // just-bash's browser build still names node:zlib (vercel-labs/just-bash#510).
  alias: { "node:zlib": "./src/zlib-stub.js" },
  plugins: [noNode],
  define: { "import.meta.url": '"file:///coach/worker.js"' },
  legalComments: "eof",
  metafile: true,
  write: false,
});

// Pi's packages declare MIT but carry no text; this line is from its repository.
const PI = "Copyright (c) 2026 Earendil Inc.";

async function licences() {
  const mit = (await readFile(here("node_modules/turndown/LICENSE"), "utf8")).replace(/^Copyright.*$/m, PI);
  const used = Object.entries(metafile.outputs)[0][1].inputs;
  const packages = new Set(Object.keys(used).map((f) => /^.*node_modules\/(@[^/]+\/)?[^/]+/.exec(f)?.[0]).filter(Boolean));
  const texts = [];
  for (const path of [...packages].sort()) {
    const { name, version, license } = JSON.parse(await readFile(here(`${path}/package.json`)));
    const files = (await readdir(here(path))).filter((f) => /^(licen[cs]e|notice)/i.test(f)).sort();
    const text = await Promise.all(files.map((f) => readFile(here(`${path}/${f}`), "utf8")));
    texts.push(`${name} ${version} (${license})\n\n${text.join("\n").trim() || (name.startsWith("@earendil-works/") ? mit.trim() : missing(name))}\n`);
  }
  // E-mail addresses are left out, as in THIRD_PARTY_NOTICES.md.
  return Buffer.from(`Software bundled in worker.js\n\n${texts.join(`\n${"-".repeat(72)}\n\n`)}`.replace(/ <[^<>\s]+@[^<>\s]+>/g, ""));
}

function missing(name) {
  throw new Error(`${name} has no licence file: find its text before shipping it`);
}

const built = { "worker.js": outputFiles[0].contents, "LICENSES.txt": await licences() };
await mkdir(dir, { recursive: true });
for (const [name, content] of Object.entries(built)) {
  if (!process.argv.includes("--check")) await writeFile(dir + name, content);
  else if (!Buffer.from(content).equals(await readFile(dir + name))) {
    console.error(`client/web/coach/${name} does not match its source: run \`npm run build\``);
    process.exit(1);
  }
}
console.log(`worker.js: ${(built["worker.js"].length / 1e6).toFixed(2)} MB`);
