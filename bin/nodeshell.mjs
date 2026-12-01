#!/usr/bin/env node
import { spawnSync } from 'node:child_process';
import { existsSync, statSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, extname, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import repl from 'node:repl';

const die = (msg, code = 2) => {
  console.error(`nodeshell: ${msg}`);
  process.exit(code);
};

const SCRIPT_EXT = new Set(['.js', '.mjs', '.cjs']);
const INPUT_TYPES = new Set(['module', 'commonjs']);
const DEFAULT_INPUT_TYPE = 'module';
const DEFAULT_PROMPT = 'node> ';

const HELP = `Usage: nodeshell [options]
nodeshell -c <script.{js,mjs,cjs}> [args...]
nodeshell -c "<js code>" [args...]

Starts an interactive Node.js REPL when run with no arguments, or with -i, -l, or -.

Options:
-i, -l, -          Start an interactive REPL (loads the rc file).
--norc             Start an interactive REPL without loading the rc file.
-c <target>        Run a script file (.js, .mjs, .cjs) or inline JavaScript code.
-t, --input-type   Module type for inline -c code: module (default) or commonjs.
                   Only valid with inline -c code.
-h, --help         Show this help message and exit.

rc file lookup (first match wins):
~/.noderc
~/.noderc.mjs
$XDG_CONFIG_HOME/noderc (default ~/.config/noderc)
$XDG_CONFIG_HOME/noderc.mjs
$XDG_CONFIG_HOME/node/noderc
$XDG_CONFIG_HOME/node/noderc.mjs

Named exports and default-export properties of the rc file are available as globals
in the REPL. Set PROMPT in the rc file to change the prompt (default: "node> ").

Examples:
nodeshell
nodeshell --norc
nodeshell -c ./task.mjs arg1 arg2
nodeshell -c "import os from 'node:os'; console.log(os.hostname())"
nodeshell -t commonjs -c "console.log(require('node:os').hostname())"
`;

function findRc() {
  const home = homedir();
  const xdg = process.env.XDG_CONFIG_HOME || join(home, '.config');
  const candidates = [
    join(home, '.noderc'),
    join(home, '.noderc.mjs'),
    join(xdg, 'noderc'),
    join(xdg, 'noderc.mjs'),
    join(xdg, 'node', 'noderc'),
    join(xdg, 'node', 'noderc.mjs'),
  ];
  return candidates.find((p) => existsSync(p)) ?? null;
}

function run(nodeArgs) {
  const r = spawnSync(process.execPath, nodeArgs, { stdio: 'inherit' });
  process.exit(r.status ?? 1);
}

// Import the rc file and expose its exports as globals so the REPL can use them.
async function loadRcIntoGlobal(rcPath) {
  let ns;
  try {
    ns = await import(pathToFileURL(rcPath).href);
  } catch (err) {
    console.error(`nodeshell: failed to load rc file ${rcPath}: ${err?.message ?? err}`);
    return;
  }

  // Named exports: live bindings via getters, so later reassignments in the rc file stay visible.
  for (const name of Object.keys(ns)) {
    if (name === 'default') continue;
    Object.defineProperty(globalThis, name, {
      get: () => ns[name],
                          set: (v) => { ns[name] = v; },
                          configurable: true,
                          enumerable: true,
    });
  }

  // Default export: if it is an object or function (e.g. CommonJS module.exports),
  // copy its properties too, without overwriting named exports.
  const def = ns.default;
  if (def && (typeof def === 'object' || typeof def === 'function')) {
    for (const key of Object.keys(def)) {
      if (key in ns) continue;
      if (Object.prototype.hasOwnProperty.call(globalThis, key)) continue;
      globalThis[key] = def[key];
    }
  }
}

// Resolve the prompt: PROMPT from the rc file (named export or default-export property), else default.
function resolvePrompt() {
  const value = globalThis.PROMPT;
  if (value === undefined) return DEFAULT_PROMPT;
  if (typeof value === 'string') return value;
  if (typeof value === 'function') return value();
  console.error('nodeshell: PROMPT must be a string or function, using default');
  return DEFAULT_PROMPT;
}

async function runInteractive({ norc }) {
  console.log(`Welcome to Node.js ${process.version} (v8 engine version ${process.versions.v8}).`);
  console.log(`Type ".help" for more information.\n`);

  if (!norc) {
    const rc = findRc();
    if (rc) await loadRcIntoGlobal(rc);
  }

  const r = repl.start({
    prompt: norc ? DEFAULT_PROMPT : resolvePrompt(),
    useGlobal: true,
    ignoreUndefined: true,
  });
  r.on('exit', () => process.exit(0));
}

const argv = process.argv.slice(2);
let interactive = argv.length === 0; // login shells started by login(1) pass no arguments
let script = null;
let scriptArgs = [];
let inputType = null; // null = not specified by the user
let norc = false;

for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (a === '-i' || a === '-l' || a === '-') {
    interactive = true;
  } else if (a === '--norc') {
    norc = true;
  } else if (a === '-t' || a === '--input-type') {
    inputType = argv[++i];
    if (inputType === undefined) die(`${a} requires a value: module or commonjs`);
  } else if (a.startsWith('--input-type=')) {
    inputType = a.slice('--input-type='.length);
  } else if (a === '-h' || a === '--help') {
    console.log(HELP);
    process.exit(0);
  } else if (a === '-c') {
    script = argv[i + 1];
    scriptArgs = argv.slice(i + 2);
    if (script === undefined) die('-c requires a script path or JavaScript code');
    break;
  } else {
    die(`unsupported option: ${a}`);
  }
}

if (script && interactive) die('-c cannot be combined with -i or -l');

if (norc && script !== null) die('--norc only applies to interactive sessions');

// --norc on its own starts an interactive session without the rc file.
if (norc && script === null) interactive = true;

if (inputType !== null && !INPUT_TYPES.has(inputType)) {
  die(`invalid --input-type: ${inputType} (expected module or commonjs)`);
}

if (inputType !== null && (script === null || SCRIPT_EXT.has(extname(script)))) {
  die('-t/--input-type only applies to inline code passed with -c');
}

if (script !== null) {
  if (SCRIPT_EXT.has(extname(script))) {
    // -c path-to-script.{js,mjs,cjs}
    const path = resolve(script);
    if (!existsSync(path) || !statSync(path).isFile()) die(`no such file: ${script}`);
    run([path, ...scriptArgs]);
  } else {
    // -c "js instructions; separated; by semicolons" (ESM by default)
    if (script.trim() === '') die('-c requires a script path or JavaScript code');
    run([`--input-type=${inputType ?? DEFAULT_INPUT_TYPE}`, '--eval', script, ...scriptArgs]);
  }
}

if (interactive) await runInteractive({ norc });
