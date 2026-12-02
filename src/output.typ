#import "frame.typ": fail, expect-frame, expect-columns

#let show-value(v) = if v == none { [–] } else if type(v) == datetime { v.display() } else if type(v) == bool { if v [true] else [false] } else { [#v] }

/// Renders a frame with Typst's `table()`. Its header repeats on every page.
///
/// - format: per-column functions from value to content, e.g. `(price: v => [\$#v])`.
/// - max-rows: rows to show before truncating (default 50; `none` shows all). Large tables are
///   slow and memory-hungry to lay out, so summarise before displaying.
/// - ..args: passed to `table()` (e.g. `columns`, `align`, `stroke`).
#let table(t, format: (:), max-rows: 50, ..args) = {
  expect-frame("table", t)
  if args.pos().len() > 0 { fail("table", "extra cells can't be added; use named table() arguments only") }
  if type(format) != dictionary { fail("table", "format must be a dictionary of column name to function") }
  expect-columns("table", t, format.keys())
  for (name, f) in format { if type(f) != function { fail("table", "format for " + repr(name) + " must be a function") } }
  if max-rows != none and (type(max-rows) != int or max-rows < 0) { fail("table", "max-rows must be a non-negative integer or none") }

  let names = t.cols.keys()
  if names.len() == 0 { fail("table", "the frame has no columns") }
  let shown = if max-rows == none { t.n } else { calc.min(max-rows, t.n) }
  let fmts = names.map(n => format.at(n, default: show-value))
  // slice and zip the columns: a per-row closure capturing the frame would hash it on every row
  let body = array.zip(..names.map(n => t.cols.at(n).slice(0, shown))).map(vals => vals.zip(fmts).map(((v, f)) => [#f(v)])).flatten()
  let more = if shown < t.n { (std.table.cell(colspan: names.len())[… #(t.n - shown) more rows],) } else { () }
  std.table(
    ..((columns: names.len()) + args.named()),
    std.table.header(..names.map(n => [#n])),
    ..body,
    ..more,
  )
}

/// Columns ready for plotting, e.g. `lq.plot(..bb.cols(t, "x", "y"))`.
/// Missing values in numeric columns become `float.nan`, which Lilaq skips.
#let cols(t, ..names) = {
  expect-frame("cols", t)
  if names.named().len() > 0 { fail("cols", "unexpected argument " + repr(names.named().keys().first())) }
  let names = names.pos()
  if names.len() == 0 { fail("cols", "name at least one column") }
  expect-columns("cols", t, names)
  names.map(n => {
    let c = t.cols.at(n)
    if t.schema.at(n) in (int, float) { c.map(v => if v == none { float.nan } else { v }) } else { c }
  })
}
