# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## Unreleased

### Added

- Frames: `from-cols`, `from-rows`, `is-frame`, `names`, `schema`, `nrow`, `col`, `rows`.
- `read-csv` loads a CSV file with typed columns, using the Rust plugin or a pure-Typst engine that gives identical results (only messages about malformed CSV are worded differently).
- Verbs that work directly or as `pipe` steps: `select`, `drop`, `rename`, `filter`, `mutate`, `sort`, `head`, `tail`, `group-by` and `join` (inner, left, full, semi, anti).
- Aggregations for `group-by`: `count`, `sum`, `mean`, `median`, `quantile`, `var`, `sd`, `min`, `max`, `n-unique`, `first`, `last` and custom `agg`.
- Output: `table` renders a frame with Typst's `table()`; `cols` hands columns to plotting packages such as Lilaq.
- Rust plugin that parses CSV into typed columns (int, float, bool, date, datetime, str),
  with configurable missing-value tokens and per-column type overrides.
