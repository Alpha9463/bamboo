# bamboo

**B**ring **A**ny **M**essy **B**unch **O**f **O**bservations.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./thumbnail-dark.svg">
  <img src="./thumbnail-light.svg" alt="bamboo">
</picture>

Typed data frames for Typst: load CSV data with real types, filter, sort, group and join it,
then hand the result to `table()` or [Lilaq](https://typst.app/universe/package/lilaq) plots.
Heavy steps run in a small Rust (WebAssembly) plugin; everything else is plain Typst.

**Status:** early development, not yet usable.

## Planned usage

```typ
#import "@preview/bamboo:0.1.0" as bb

#let sales = bb.read-csv(path("sales.csv"))

#let summary = bb.pipe(sales,
  bb.filter(r => r.year >= 2024),
  bb.group-by("region", total: bb.sum("revenue")),
  bb.sort("total", desc: true),
)

#bb.table(summary)
```

## Documentation

See the [manual](docs/manual.pdf). It will document each function as it is released.

## Development

See [CONTRIBUTING.md](CONTRIBUTING.md) for setup, the test workflow, and commit and branch rules.

## License

[MIT](LICENSE)
