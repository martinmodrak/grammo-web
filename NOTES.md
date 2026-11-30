# Notes

## Node

Node v26.13.0 LTS ("Lithium"), linux-x64, from the official nodejs.org tarball
with its SHA-256 checked. It is unpacked in
`~/.local/lib/node-v26.13.0-linux-x64/`, with `node`, `npm` and `npx` symlinked
into `~/.local/bin`, which is already on `PATH`. This lives in the container's
home directory, so it has to be repeated if the container is rebuilt.

To remove it: delete that directory and the three symlinks.

## Compiler JS interface (step 0)

Read at `grammo` commit `313013f` ("JS frontend dummy"). Toolchain: OCaml 5.5.0,
dune 3.24.2, js_of_ocaml 6.5.0. Updated for `grammo` commit `aacdde0`. Items
marked *to confirm* are expectations that have not been run yet.

### Exports

`bin/grammo_js.ml` calls `Js.export "grammoc" object%js ... end`, so the only
exported name is `grammoc`, with one method:

```ts
grammoc.compile(src: string): { error: string | null, code: string | null }
```

`src` goes straight into `Js.to_string`, so it must be a real JS string.

`Js.export` writes to js_of_ocaml's `jsoo_exports` object. That should be
`module.exports` under CommonJS `require` and the global object otherwise, so
`self.grammoc` after `importScripts` in a worker. The `require` case is confirmed;
the worker case is still *(to confirm in step 9)*.

### Returned object

| Outcome | `error` | `code` |
|---|---|---|
| Success | `null` | string |
| Parse or lexer error | string | `null` |

Both are JS `null` when absent (`Js.null`), and both fields are always present.
The two are currently mutually exclusive. There is no warnings field.

**On success `code` is not Stan.** `lib/driver/JS.ml` returns
`Ast.show_program` of the processed AST, which is a debug dump. No Stan
generation is wired up for the JS path yet.

### Errors and exceptions

Returned as `{ error, code: null }`, from `Parse.program_of_string`:

- Syntax errors (Menhir `HandlingError`)
- `Lexer.Error` (unexpected character, identifier ending in `_`)
- `Surface.Error` (unknown type name)

The string is `"Parse error: " ^ pos ^ msg`, with `pos` as
`startLine:startCol-endLine:endCol`. There is **no separator between `pos` and
`msg`**, giving e.g. `Parse error: 1:0-1:3syntax error in state N\nSee
parser.messages...`. Syntax errors expose only a parser state number plus a
developer hint about regenerating `parser.messages`.

**Exceptions.** `compile_string` has no catch-all, so these raise. A catch-all
in `bin/grammo_js.ml` (commit `2652899`) turns them into
`{ error: "Compilation error: <Exn.to_string>", code: null }`, for example
`Compilation error: (Invalid_argument "Unknown argument names used")`:

| Source | Trigger |
|---|---|
| `Process.ml:27` `Invalid_argument` | Unknown block class, e.g. `foo(y)` |
| `Process.ml:35` `Invalid_argument` | Unknown argument name |
| `Process.ml:41` `Invalid_argument` | Too many positional arguments |
| `Process.ml:136` `Invalid_argument` | Grouping terms, e.g. `(1 + x1 \| group)` |
| `lexer.mll` `INT (int_of_string n)` `Failure` | Integer literal too large to fit |
| `Parse.ml` `assert false` on `Rejected` | Should be unreachable |

All of these except the unreachable `assert false` were run in Node against a
release build and came back as returned errors.

### Line and column base

From `Location.pos_from_lexing`:

- Lines are **1-based** (`pos_lnum`).
- Columns are **0-based** (`pos_cnum - pos_bol`).
- The end position is exclusive (`lexeme_end_p`).
- Columns count **UTF-8 bytes**, not characters. CodeMirror offsets are UTF-16,
  so non-ASCII text before an error on the same line will shift the column. This
  only matters once code locations are added.

Locations are only available embedded in the error string.

### Dune target

- Stanza: `(executable (name grammo_js) (modes js) ...)` in `bin/dune`, with
  `js_of_ocaml-ppx`, `grammo.driver` and `js_of_ocaml`.
- Target: `bin/grammo_js.bc.js`, confirmed with `dune rules`.
- Output: `grammo/_build/default/bin/grammo_js.bc.js`.
- `dune-project` is `(lang dune 3.21)`. There is no `js_of_ocaml` flags stanza,
  so the profile's defaults apply.

### Release build (step 1)

Run in `grammo/`, with the local opam switch active:

```sh
dune build --profile release bin/grammo_js.bc.js
```

Output: `grammo/_build/default/bin/grammo_js.bc.js`, about 1.9 MB. It was checked
from a clean state at `aacdde0` by adding `--build-dir=<empty dir>`, which leaves
the real `_build` alone.

### Example DSL programs

| Where | Program | Expected result |
|---|---|---|
| `src/examples.js` | `data { df = {...} }` + `normal(data = df, y, sigma, mu = ~x1)` | Valid |
| `src/examples.js` | `aaa` | Invalid |
| `grammo/lib/driver/CLI.ml:304` (`cli_parse`) | Same model plus `(1 + x1 \| group)` | Parses, then **throws** (grouping terms) |

`test/parsing` and `test/test_codegen.ml` are empty. The files in
`R_tests/customized_stan/` are Stan, not Grammo.

## Mismatches with `Claude.md`

### Compiler contract

1. **`code` holds an AST dump, not Stan.** Intentional placeholder, confirmed by
   the user. Treat it as valid output for now.
2. **Non-parse failures threw instead of returning `{ error }`.** Fixed by the
   catch-all in `bin/grammo_js.ml` (commit `2652899`).
3. **The function is `grammoc.compile`, not a bare `compile`.** Only affects the JS
   glue.

Compatible but worth knowing:

- `code` and `error` are never both set today. The contract allows it, so the
  Elm decoder should still handle it.
- No warnings are produced, so `Compiled.warnings` will always be `[]`.
- The error message has no `pos`/`msg` separator, which is cosmetic.

### Environment and instructions

4. **Node and npm were not installed in the container**, while `Claude.md` says
   to use whichever LTS is there. Resolved with a local install, see below.
5. **File and directory names differ from the docs.** The docs say `CLAUDE.md`,
   `PLAN.md` and `web/`. The real names are `Claude.md`, `Plan.md` and
   `grammo-web/`. `Claude.md` also mentions `web/dist/`, assumed to mean
   `grammo-web/dist/`.
6. **Plan step 2 has a truncated sentence** ("taken from , and prints").
   Assumed to mean `Examples.md`.

## Frontend tooling (step 4)

Versions are pinned exactly in `package.json`: vite 8.3.6, vite-plugin-elm 3.0.1,
elm 0.19.3-0, elm-format 0.8.8, elm-test 0.19.3-0.

- **`npm audit` reports 3 high-severity issues**, all from `cross-spawn` via
  `node-elm-compiler`, a dependency of vite-plugin-elm. It only runs at
  development time and is not bundled into the site.


## Elm decoder (step 7)

Updated for the `{ error, steps }` result introduced in `grammo` commit
`838e3c6`. The JS shape is documented at the top of `bin/grammo_js.ml`.

`Compiler.decoder` keeps every step as `{ label, output }`, in pipeline order.
`output` is `Nothing` for a step that was not reached. Diagnostics are the
top-level `error`, followed by the `errors` of each `stan` step, prefixed with
that step's label.

An unknown `kind` decodes to `Unknown` instead of failing, so the compiler can
add kinds without breaking the frontend. `Compiler.fromValue` shows a decode
failure as a single diagnostic with no steps. The tests use neutral sample
strings, because the decoder only depends on the JSON shape.

## Output tabs

The output pane has one tab per step, labelled with the step's `label`. Steps
that were not reached are disabled. `dot` steps show their DOT source; drawing
the graph would need a new dependency.

- Clicking a tab stores its label in `chosenStep`, and that tab stays selected
  across compiles while the result has a step with that label. Until then, or if
  the label disappears, the last step with output is shown.
- There is one output editor, and switching tabs only changes its `value`. The
  note above it is always rendered and hidden when empty, so the editor keeps its
  position among its siblings and Elm never recreates it.

Keep `Main.elm` importing a local module: vite-plugin-elm 3.0.1 generates
`accept([""])` without one, and Vite then returns 500 for `Main.elm`.

## Real compiler (step 8)

`npm run build:compiler` runs the release build and copies the result to
`public/grammo.js`. Run it once before `npm run dev`, and again after changing
the compiler. `npm run build` runs it automatically.

- The copy uses `cp -f` because dune's output is read-only, so a plain `cp`
  would fail when overwriting an earlier copy.
- Vite copies everything in `public/` to `dist/` unchanged, and the compiler is
  never bundled.
- `scripts/smoke.mjs` was removed at the user's request, so `npm test` is only
  elm-test and no longer needs the compiler built.

## Web Worker (step 9, deferred)

The compiler stays synchronous on the main thread for now. A trial worker
compiled valid and invalid programs correctly in headless Chromium when messaged
directly, so `importScripts` and passing the result object both work.

## Code editor (step 11)

`codemirror` 6.0.2 is pinned in `package.json`. Elm passes text in through the
`value` property and receives edits from the `editor-change` event's `detail`.

Elm handles the event synchronously, so its model is current by the next render
and the `value` it sets matches the document. The setter skips that no-op, which
is what keeps the cursor still.

## Testing in headless Chromium

The container has no fonts. Without any, Chromium measures text as zero width
and typing misbehaves badly, in both a textarea and CodeMirror. A headless
browser here needs a font and a `FONTCONFIG_FILE` pointing at it.

## Compile shortcut (step 13)

Elm handles Ctrl/Cmd+Enter with `Browser.Events.onKeyDown`, wherever the focus
is. `editor.js` only stops CodeMirror's default `Mod-Enter` from inserting a
blank line. Its binding returns true, which claims the key without stopping the
event from reaching Elm's listener on `document`.

## Example picker (step 17)

The programs live in `src/examples.js` and reach Elm as flags. That file is the
one to edit (`Examples.md`, used for the initial content, has been removed). Names must be
unique, because the picker looks examples up by name.

The placeholder `<option>` uses `attribute "value" ""`, not `value ""`. Elm sets
properties before adding children, so the property has no effect on an option
that has no text yet. The option's value would then be its label, and the
dropdown would go blank after each choice.

## Graph rendering (step 14)

`<dot-graph>` in `src/graph.js` draws `dot` steps with `@viz-js/viz` 3.31.0,
which is Graphviz compiled to WebAssembly. Elm sets its `dot` property, and
invalid DOT shows Graphviz's error message in place of the drawing.

- The library is loaded with `import()` the first time a graph is shown. Vite
  puts it in its own chunk, `assets/viz-*.js`, of about 1.4 MB (490 KB gzipped).
  `vite build` warns that this chunk is over 500 kB, which is expected.
- The drawing fits the pane by default. Clicking it toggles actual size with
  scrolling, which large graphs need to be readable.
- The output editor and the graph are both always rendered, and `hidden` picks
  one. `style.css` restates `[hidden] { display: none !important; }` because
  the `display: block` on custom elements would otherwise override it.

## Stan highlighting (step 16)

No maintained CodeMirror 6 Stan mode exists. npm has none, and
`@codemirror/legacy-modes` 6.5.5 has no Stan mode. `src/stan-language.js` is a
`StreamLanguage` mode whose word lists and number rules come from stanc3's
`src/frontend/lexer.mll`. It highlights block names, keywords, types, `target`
and `jacobian`, constraint names inside `<…>`, numbers, strings, comments and
operators. Function names are not highlighted.

`<code-editor>` has a `language` property, `"stan"` or `""`, held in a
CodeMirror `Compartment`, so the output editor switches highlighting when the
tab changes without being recreated.

## Grammo highlighting (step 19)

`src/grammo-language.js` is a `StreamLanguage` mode following
`grammo/lib/frontend/lexer.mll` and `parser.mly`; the input editor sets
`language` to `"grammo"`.

- `data` is the only keyword. `numeric`, `int` and `factor` are coloured as
  types only after `:`, because they are not reserved words.
- A name before `(` is a block; a name before `:`, or before `=` outside any
  parentheses, is a definition. Open parentheses are counted across lines,
  because a call may span several.
- Identifiers ending in `_` and characters the lexer rejects are shown in red,
  since the compiler would reject them too.

Update this mode when the lexer or parser gains new syntax.

## Sub-path build (step 20)

`vite.config.js` sets `base: "./"`, so every URL in `dist/` is relative and the
build works under any sub-path without naming the repository. The lazily loaded
Graphviz chunk is found through `import.meta.url`, which is also relative.

Checked by serving `dist/` only under `/grammo-web/`, as a GitHub Pages project
site does. Before the change the JS and CSS were requested from `/assets/` and
returned 404. After it, everything loads from `/grammo-web/`, and the bare
`/grammo-web` works once redirected to `/grammo-web/`.

A relative base relies on that trailing slash: from `/grammo-web` without one,
`./assets/` would resolve to `/assets/`. GitHub Pages adds the slash itself.

## GitHub Pages (step 21)

The site is published from a committed `docs/` folder, because GitHub Pages
can't build the OCaml compiler.

To deploy:

1. Commit any `grammo` changes first, so the deployed compiler matches a commit.
2. Run `npm run build:pages`. This runs `npm run build`, replaces `docs/` with a
   copy of `dist/`, and adds `docs/.nojekyll`.
3. Commit `docs/` and push.

One-time setup on GitHub: Settings → Pages → "Deploy from a branch", branch
`main`, folder `/docs`. The site is then at
`https://martinmodrak.github.io/grammo-web/`.

- `.nojekyll` makes GitHub Pages serve the files as they are, without running
  Jekyll over them.
- `docs/` is about 3.7 MB, mostly `grammo.js` (1.9 MB) and the Graphviz chunk
  (1.4 MB). Built file names change with their content, so each deploy that
  changes the app or compiler adds roughly that much to the repository history.
- `.gitignore` ignores `public/grammo.js` but not `docs/grammo.js`, which must
  be committed.
