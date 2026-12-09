// One benchmark operation per compile: `typst compile --input op=<op> --input file=<csv> ops.typ`.
#import "/src/lib.typ" as bb

#let op = sys.inputs.at("op", default: "load")
#let src = path(sys.inputs.at("file", default: "data_10k.csv"))
#let t = bb.read-csv(src, engine: if op == "load-typst" { "typst" } else { "plugin" })
#let regions = bb.from-cols((region: ("EU", "US", "APAC", "LATAM"), zone: ("emea", "amer", "apac", "amer")))

#let out = {
  if op in ("load", "load-typst") { t }
  else if op == "filter" { bb.filter(t, r => r.price != none and r.price > 250) }
  else if op == "filter-formula" { bb.filter(t, "price > 250") }
  else if op == "mutate" { bb.mutate(t, total: r => if r.price == none { none } else { r.price * r.qty }) }
  else if op == "mutate-formula" { bb.mutate(t, total: "price * qty") }
  else if op == "mutate-window" { bb.mutate(t, by: "region", run: bb.cumsum("qty"), r: bb.rank("price"), avg: bb.rolling(bb.mean("price"), 5), total: bb.sum("qty")) }
  else if op == "value-counts" { bb.value-counts(t, "region", "city") }
  else if op == "replace" { bb.replace(t, region: (EU: "Europe", US: "United States")) }
  else if op == "sort" { bb.sort(t, "region", "price", desc: true) }
  else if op == "group-small" { bb.group-by(t, "region", "city", total: bb.sum("price"), avg: bb.mean("score"), n: bb.count()) }
  else if op == "group-large" { bb.group-by(t, "note", n: bb.count(), total: bb.sum("price")) }
  else if op == "join-lookup" { bb.join(t, regions, on: "region", how: "left") }
  else if op == "join-full" { bb.join(t, bb.select(t, "id", "score"), on: "id", how: "full") }
  else if op == "join-semi" { bb.join(t, bb.select(t, "id", "score"), on: "id", how: "semi") }
  else if op == "join-1to1" { bb.join(t, bb.select(t, "id", "score"), on: "id") }
  else if op == "pivot" { bb.pivot(t, "region", columns: "city", value: bb.sum("price")) }
  else if op == "distinct" { bb.distinct(t, "region", "city") }
  else if op == "distinct-all" { bb.distinct(t) }
  else if op == "unpivot" { bb.unpivot(t, "price", "score", names-to: "k", values-to: "v") }
  else if op == "concat" { bb.concat(t, t) }
  else if op == "fill-missing" { bb.fill-missing(t, price: 0, score: 0.0) }
  else if op == "drop-missing" { bb.drop-missing(t) }
  else if op == "describe" { bb.describe(t) }
  else if op == "corr" { bb.corr(t) }
  else if op == "ols" { bb.ols(t, "score", "price", "qty", "units").summary }
  else if op == "hist" { bb.hist(t, "price", bins: 30) }
  else if op == "box-stats" { let b = bb.box-stats(t, "price", by: "region"); bb.from-cols((n: b.values().map(v => v.median))) }
  else { panic("unknown op " + op) }
}

#bb.nrow(out)
