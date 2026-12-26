# Contributing

Thanks for helping. This file covers setup, how work flows into `main`, and the rules every change follows.

## Setup

You need:

- [Typst](https://github.com/typst/typst) 0.15 or later
- [Rust](https://rustup.rs) (the version is pinned in `rust-toolchain.toml`; rustup installs it automatically)
- [just](https://github.com/casey/just) and [tytanic](https://github.com/typst-community/tytanic) 0.4 (`tt`)

Then run:

```sh
just hooks   # enable the commit message check
just test    # build the plugin, run the Rust and Typst tests
just lint    # rustfmt and clippy for the plugin
```

## Project layout

| Path | Contents |
|---|---|
| `src/` | The Typst package. `src/lib.typ` is the public API. |
| `src/bamboo.wasm` | Built from `plugin/` by `just plugin`. Never committed or edited by hand. |
| `plugin/` | The Rust plugin (CSV parsing and other heavy kernels). |
| `tests/` | tytanic tests, one folder per test. |
| `bench/` | Benchmark scripts. Generated data is not committed. |
| `docs/` | The manual and thumbnail sources. |
| `examples/` | The example report linked from the README: source, data and the PDF `just doc` builds (commit it when it changes). |
| `scripts/` | Packaging scripts from the package template (Apache-2.0, see `scripts/README.md`). |

## Workflow

1. Open or pick an issue, so work isn't duplicated.
2. Branch from `main` using the naming rule below.
3. Commit in small, reviewable steps following the commit rules.
4. Open a pull request using the template. CI must pass; it also checks the branch name and every commit message.
5. `main` only receives reviewed changes.

## Branch names

`<type>/<short-description>`, in lowercase with hyphens, optionally with the issue number:

- `feat/group-by`
- `fix/42-csv-bom`
- `docs/manual-joins`

`<type>` is one of the commit types below.

## Commit messages

This project uses [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/):

```
<type>(<optional scope>): <summary>

<optional body: what and why, wrapped at 72 characters>
```

| Type | Use for |
|---|---|
| `feat` | A new user-facing feature |
| `fix` | A bug fix |
| `perf` | A speed or memory improvement with no behaviour change |
| `refactor` | A code change with no behaviour change |
| `test` | Adding or fixing tests only |
| `docs` | Manual, README or comments only |
| `build` | Build setup, dependencies, the plugin toolchain |
| `ci` | GitHub workflows |
| `chore` | Anything else (repo housekeeping) |
| `revert` | Reverting an earlier commit |

Checked automatically, by `.githooks/commit-msg` locally and by CI on every pull request commit:

- The header looks like `type(scope): summary`, using a type from the table, with one space after the colon.
- The scope, if given, is lowercase letters, digits and hyphens, e.g. `plugin`, `load`, `verbs`, `output`, `ci`.
- A `!` may go right before the colon to mark a breaking change (`feat(verbs)!: …`).
- The header is at most 72 characters and has no trailing period.
- A blank line separates the header from the body.

Exceptions:

- Merge commits made by git or GitHub (`Merge branch '…`, `Merge pull request #…`, `Merge remote-tracking branch '…`) are allowed as-is.
- Write reverts as `revert: <original header>`, not git's default `Revert "…"`. `git revert` skips the commit-msg hook, so run `git revert --no-commit <commit>` and then `git commit`, or reword with `git commit --amend`.
- `fixup!`, `squash!` and `amend!` commits are fine locally, but must be squashed before merging (CI rejects them).

Pull request titles follow the same rules, since they become the header when squash-merging; the merge-commit exception doesn't apply to them.

Checked in review:

- Use the imperative mood ("add", not "added").
- A breaking change is marked with `!` and explains the migration in the body.

## Tests

- Every bug fix comes with a test that fails without the fix.
- Each tytanic test lives in its own folder under `tests/`. Use compile-only tests with `assert` for logic. Use `assert-panic` and `catch` to check error messages.
- Anything the Rust plugin computes must also have a pure-Typst path. Tests must show both give identical results. The exception is `fit`: a search has to survive errors such as a division by zero, which stop a Typst document, so its tests compare with NIST and SciPy instead.
- Rust unit tests live next to the code in `plugin/src/` and run with `just test`.

## Performance rules for Typst code

- **Never pass a whole column to a function that runs once per row.** Typst hashes
  function arguments on every call, so `range(n).map(i => cols.map(c => c.at(i)))`
  is quadratic: about 37 s instead of 0.2 s at 50k rows. Build per-row values with
  `array.zip(..cols)` or a `for` loop instead.
- **Don't create a closure that captures a column inside a per-group or per-row loop.**
  Each new closure hashes what it captures, so `groups.map(m => m.map(i => col.at(i)))`
  is quadratic too. Use a `for` loop inside the outer closure.
- **Sort with flat keys.** Comparing nested arrays is about 100× slower than flat
  ones, so build one flat key array per row.
- **Avoid a closure call per cell in hot paths.** Typst memoises every closure call and
  keeps about 1 KB per call, so `col.map(v => …)` over a large column costs memory as
  well as time. Prefer a `for` loop or a built-in that takes no closure (`.map(repr)`,
  `.map(float)`, `zip`, `join`, `in`, `sorted`, `calc.min(..xs)`); this cut `describe`
  from 1 GB to 125 MB at 50k rows.
- **Don't use `dedup` on data.** It compares every pair of values, so it is quadratic;
  count distinct values through dictionary keys instead. It is fine on short lists
  such as column names.
- Check changes with the benchmarks in `bench/` (see `bench/bench.py`).

## Plugin rules

The plugin runs inside Typst's WebAssembly interpreter, including in the typst.app web app:

- **Never panic.** Return `Err(String)` with a message that names the column and row. A panic shows users only "wasm unreachable instruction executed".
- **No WASI.** Avoid crates that need randomness, clocks, threads or the filesystem.
- **Size budget: 1 MB** for `src/bamboo.wasm` (checked in CI). Don't add heavy crates.
- **Don't run `wasm-opt -Os`.** Its output can crash Typst 0.15.1 (typst/typst#8749).
- **Keep `just lint` clean** (rustfmt and clippy with warnings as errors).
- **Keep `opt-level = 3`.** Under the interpreter it is about 1.6× faster than `"z"` for about 2% more size.

## Changelog and releases

- Add user-facing changes under `Unreleased` in `CHANGELOG.md`, in [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) style.
- Releases follow [Semantic Versioning](https://semver.org). Pushing a tag `vX.Y.Z` that matches `version` in `typst.toml` runs the release workflow.
- When raising the version, also change it in the README's GitHub links (`blob/vX.Y.Z/…`). Universe's package check fails on links to `main`.
- Before the first release, set the repository variable `REGISTRY_FORK` (your fork of typst/packages) and the secret `REGISTRY_TOKEN` (a token that can push to that fork). Until `REGISTRY_FORK` is set, the workflow builds the release but doesn't publish it.
