root := justfile_directory()

export TYPST_ROOT := root

[private]
default:
  @just --list --unsorted

# build the Rust plugin into src/bamboo.wasm
plugin:
  cargo build --manifest-path plugin/Cargo.toml --release --target wasm32-unknown-unknown
  cp plugin/target/wasm32-unknown-unknown/release/bamboo_plugin.wasm src/bamboo.wasm

# check plugin formatting and lints
lint:
  cargo fmt --manifest-path plugin/Cargo.toml --check
  cargo clippy --manifest-path plugin/Cargo.toml --all-targets -- -D warnings
  cargo clippy --manifest-path plugin/Cargo.toml --target wasm32-unknown-unknown --release -- -D warnings

# generate the manual, thumbnails and example report
doc: plugin
  typst compile --root . docs/manual.typ docs/manual.pdf
  typst compile --root . docs/thumbnail.typ thumbnail-light.svg
  typst compile --root . --input theme=dark docs/thumbnail.typ thumbnail-dark.svg
  typst compile --root . examples/report.typ examples/report.pdf

# run test suite (Rust unit tests, then Typst tests)
test *args: plugin
  cargo test --manifest-path plugin/Cargo.toml
  tt run --no-fail-fast {{ args }}

# update test cases
update *args: plugin
  tt update {{ args }}

# package the library into the specified destination folder
package target: plugin
  ./scripts/package "{{target}}"

# install the library with the "@local" prefix
install: (package "@local")

# install the library with the "@preview" prefix (for pre-release testing)
install-preview: (package "@preview")

[private]
remove target:
  ./scripts/uninstall "{{target}}"

# uninstalls the library from the "@local" prefix
uninstall: (remove "@local")

# uninstalls the library from the "@preview" prefix (for pre-release testing)
uninstall-preview: (remove "@preview")

# enable the repo's git hooks (commit message check)
hooks:
  git config core.hooksPath .githooks

# run ci suite
ci: lint test doc
