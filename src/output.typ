#import "frame.typ": fail, expect-frame, expect-columns, numeric, type-name
#import "agg.typ": is-agg, expect-input, input-of

// A float with exactly `d` decimals, e.g. 2.5 → "2.50" (infinities and NaN as is).
// Halves round away from zero. Past about 15 significant digits rounding adds noise, so
// there the shortest form is cut (not rounded) to `d` decimals instead.
#let fixed(v, d) = {
  if v != v or calc.abs(v) == float.inf { return str(v) }
  if calc.abs(v) < 0.5 * calc.pow(10.0, -d) { v = 0.0 } // no "−0.00"
  let s = if d > 14 or calc.abs(v) * calc.pow(10.0, d) >= 9e15 { str(v) } else { str(calc.round(v, digits: d)) }
  let (whole, frac) = if s.contains(".") { s.split(".") } else { (s, "") }
  if d == 0 { return whole }
  frac = frac.slice(0, calc.min(d, frac.len()))
  // cutting (not rounding) can leave only zeros behind a minus sign
  if whole == "−0" and frac.trim("0") == "" { whole = "0" }
  whole + "." + frac + "0" * (d - frac.len())
}

// A number as text: `digits` decimals (none: as `str` writes it), the integer part grouped
// in threes by `thousands`, and `decimal` for the point. Minus signs are typographic (−).
#let number-text(v, digits, thousands, decimal) = {
  // ints exactly, without a detour through float
  let s = if type(v) == int { str(v) + if digits != none and digits > 0 { "." + "0" * digits } else { "" } }
    else if digits == none { str(v) } else { fixed(v, digits) }
  if s.contains("∞") { return s }
  let sign = if s.starts-with("−") { "−" } else { "" }
  let body = s.slice(sign.len())
  let (whole, frac) = if body.contains(".") { body.split(".") } else { (body, none) }
  if thousands != none and whole.len() > 3 {
    let cs = whole.clusters()
    let first = calc.rem(cs.len(), 3)
    let groups = if first > 0 { (cs.slice(0, first).join(),) } else { () }
    for i in range(first, cs.len(), step: 3) { groups.push(cs.slice(i, i + 3).join()) }
    whole = groups.join(thousands)
  }
  sign + whole + if frac == none { "" } else { decimal + frac }
}

#let check-number-args(fn, digits, thousands, decimal) = {
  if digits != none and (type(digits) != int or digits < 0) { fail(fn, "digits must be a non-negative integer or none") }
  if thousands != none and type(thousands) != str { fail(fn, "thousands must be text or none, e.g. \",\"") }
  if type(decimal) != str { fail(fn, "decimal must be text, e.g. \",\"") }
}

/// A `format` function for numbers: `digits` decimals (default: as Typst shows the value),
/// digits grouped by `thousands` (e.g. `","`), `decimal` for the point, and `prefix` and
/// `suffix` around it, e.g. `number(digits: 2, thousands: ",", prefix: "$")`; a minus sign
/// goes before the prefix. Missing values show as "–".
#let number(digits: none, thousands: none, decimal: ".", prefix: "", suffix: "") = {
  check-number-args("number", digits, thousands, decimal)
  v => if v == none { [–] } else if type(v) not in numeric {
    fail("number", "expected a number, found " + type-name(v))
  } else {
    let s = number-text(v, digits, thousands, decimal)
    // the sign before the prefix: −$5.00, not $−5.00
    let sign = if s.starts-with("−") { "−" } else { "" }
    let s = s.slice(sign.len())
    // one piece of text when it can be, so it reads (and compares) as plain text
    if type(prefix) == str and type(suffix) == str { [#(sign + prefix + s + suffix)] } else { [#sign#prefix#s#suffix] }
  }
}

/// A `format` function that shows fractions as percentages: 0.256 as "25.6%" with
/// `digits: 1` (default 0). `thousands` and `decimal` are as for `number`.
#let percent(digits: 0, thousands: none, decimal: ".") = {
  // none would show float noise such as 28.999999999999996%
  if type(digits) != int { fail("percent", "digits must be a non-negative integer") }
  check-number-args("percent", digits, thousands, decimal)
  v => if v == none { [–] } else if type(v) not in numeric {
    fail("percent", "expected a number, found " + type-name(v))
  } else { [#(number-text(v * 100, digits, thousands, decimal) + "%")] }
}

#let show-value(v) = if v == none { [–] } else if type(v) == datetime { v.display() } else if type(v) == bool { if v [true] else [false] } else { [#v] }

// A length above zero, such as 2cm or 1em (`.abs` alone is 0pt for 1em).
#let positive-length(v) = type(v) == length and v.abs >= 0pt and v.em >= 0 and (v.abs > 0pt or v.em > 0)

/// A small line chart of numbers, for a table cell or running text: `sparkline((3, 5, 4, 8))`.
/// Each line is scaled to its own smallest and largest value; `none` (and infinity) leaves a
/// gap, and the last value (and any value with gaps on both sides) gets a dot. `stroke` sets
/// the line, e.g. `1pt + green`.
#let sparkline(values, width: 2cm, height: 1em, stroke: 0.8pt + rgb("#3a6ea5")) = {
  if type(values) != array { fail("sparkline", "expected an array of numbers, found " + type-name(values)) }
  for v in values { if v != none and type(v) not in numeric { fail("sparkline", "the values must be numbers or none, found " + type-name(v)) } }
  for (name, v) in (("width", width), ("height", height)) {
    if not positive-length(v) { fail("sparkline", name + " must be a positive length, e.g. 2cm") }
  }
  if stroke == none or stroke == auto or type(stroke) not in (length, color, gradient, tiling, dictionary, std.stroke) {
    fail("sparkline", "stroke must be a stroke such as 1pt + green, found " + type-name(stroke))
  }
  // NaN and infinity leave gaps, like none
  let vs = values.map(v => if v == none or v != v or calc.abs(float(v)) == float.inf { none } else { v })
  let present = vs.filter(v => v != none)
  let (lo, hi) = if present.len() == 0 { (0, 0) } else { (calc.min(..present), calc.max(..present)) }
  let n = vs.len()
  let thickness = std.stroke(stroke).thickness
  if thickness == auto { thickness = 1pt }
  // each value's point as a share of the box (none for gaps), and which get a dot: worked
  // out before `context`, so only the lengths are resolved at layout (em is known only there)
  let pts = ()
  let dots = ()
  let last = none
  for (i, v) in vs.enumerate() {
    if v == none { pts.push(none); continue }
    // floats, so the span of the largest ints doesn't overflow
    pts.push((
      if n < 2 { 0.5 } else { i / (n - 1) },
      if hi == lo { 0.5 } else { (float(hi) - float(v)) / (float(hi) - float(lo)) },
    ))
    // gaps on both sides (the last value gets its dot below)
    if vs.at(i - 1, default: none) == none or i == 0 {
      if vs.at(i + 1, default: none) == none and vs.slice(i + 1).any(w => w != none) { dots.push(i) }
    }
    last = i
  }
  if last != none { dots.push(last) }
  let paint = std.stroke(stroke).paint
  if paint == auto { paint = black }
  context {
    let (width, height) = (width.to-absolute(), height.to-absolute())
    // the dot's radius, at least the line's thickness so the line doesn't hide it; the line
    // keeps clear of the box's edges by it (a box smaller than the dot shrinks it)
    let r = calc.min(calc.max(1.2pt, thickness.to-absolute()), width / 2, height / 2)
    let xy(f) = (r + (width - 2 * r) * f.at(0), r + (height - 2 * r) * f.at(1))
    box(width: width, height: height, {
      let segs = ()
      for (i, f) in pts.enumerate() {
        if f == none { continue }
        segs.push(if i > 0 and pts.at(i - 1) != none { curve.line(xy(f)) } else { curve.move(xy(f)) })
      }
      place(curve(stroke: stroke, ..segs))
      for i in dots {
        let (x, y) = xy(pts.at(i))
        place(dx: x - r, dy: y - r, circle(radius: r, fill: paint, stroke: none))
      }
    })
  }
}

// A value with a bar behind it, `frac` of `width` long. The value's box is `width` wide, or
// the value's width if wider, and sits where the cell's alignment puts it; the bar starts
// where a `width`-wide box would, so every bar of a column shares a start and a scale. (A
// share of the cell would stretch an auto-sized column.)
#let bar-cell(body, frac, fill, width) = layout(size => {
  // no wider than a fixed-width column (every cell of a column has the same width, so the
  // bars still share a scale); in an auto-sized column `size` is the whole page width
  let width = calc.min(width.to-absolute(), size.width)
  // a value wider than the cell wraps inside it
  let w = calc.min(size.width, calc.max(width, measure(body).width))
  // a `width`-wide slot placed as the cell aligns its content (place resolves start and end
  // by the text's direction, also when only `lang` sets it), with the bar at its left
  let x = align.alignment.x
  box(width: w, {
    place(horizon + if x == none { start } else { x }, box(width: width, align(left, box(width: frac * width, height: 0.8em, fill: fill))))
    body
  })
})

/// Renders a frame with Typst's `table()`. Its header repeats on every page.
///
/// - format: per-column functions from value to content, e.g. `(price: v => [\$#v])`;
///   they also receive `none` for missing values.
/// - digits: decimals to show for float columns, e.g. `digits: 2` shows 2.50 (default
///   `none`: as Typst displays them). A `format` function for a column takes precedence.
/// - max-rows: rows to show before truncating (default 50; `none` shows all). Large tables are
///   slow and memory-hungry to lay out, so summarise before displaying.
/// - totals: a bold row at the end, written `column: aggregation` over all rows, e.g.
///   `(units: sum("units"))`, shown with the column's format. The first column shows "Total", or the text given for it,
///   e.g. `(region: [Gesamt], units: sum("units"))`.
/// - group: a column whose values become full-width heading rows wherever they change (sort
///   by it first); the column itself is left out.
/// - highlight: per-column functions from a present value to a cell fill or `none`, e.g.
///   `(profit: v => if v < 0 { red.lighten(70%) })`.
/// - bars: number columns to draw a bar behind each value in, scaled to the column's largest
///   absolute value: `("units",)`, or with a fill, `(units: green.lighten(60%))`. Negative
///   values get a red bar. `bar-width` is the longest bar (default 2.5cm); bars follow the
///   column's alignment, so they line up when it is left, centred or right.
/// - sparklines: new columns, shown last, each a small line chart of a row's values in the
///   columns named, e.g. `(trend: ("Q1", "Q2", "Q3", "Q4"))` after a `pivot`.
/// - ..args: passed to `table()` (e.g. `columns`, `align`, `stroke`). By default number
///   columns are right-aligned and others left-aligned.
#let table(t, format: (:), digits: none, max-rows: 50, totals: none, group: none, highlight: (:), bars: (:), bar-width: 2.5cm, sparklines: (:), ..args) = {
  expect-frame("table", t)
  if args.pos().len() > 0 { fail("table", "extra cells can't be added; use named table() arguments only") }
  if type(format) != dictionary { fail("table", "format must be a dictionary of column name to function") }
  expect-columns("table", t, format.keys())
  for (name, f) in format {
    if type(f) != function { fail("table", "format for " + repr(name) + " must be a function, found " + type-name(f)) }
    for (k, maker) in (("number", number), ("percent", percent)) {
      if f == maker { fail("table", "format for " + repr(name) + " is bamboo." + k + " itself; call it to make a format, e.g. " + k + "() or " + k + "(digits: 2)") }
    }
  }
  if digits != none and (type(digits) != int or digits < 0) { fail("table", "digits must be a non-negative integer or none") }
  if max-rows != none and (type(max-rows) != int or max-rows < 0) { fail("table", "max-rows must be a non-negative integer or none") }

  if type(highlight) != dictionary { fail("table", "highlight must be a dictionary of column name to function") }
  expect-columns("table", t, highlight.keys())
  for (name, f) in highlight { if type(f) != function { fail("table", "highlight for " + repr(name) + " must be a function") } }
  if group != none {
    if type(group) != str { fail("table", "group must name one column") }
    expect-columns("table", t, (group,))
    if t.cols.len() == 1 { fail("table", "group needs another column to show") }
    if group in highlight { fail("table", "the group column isn't shown, so it can't be highlighted") }
  }

  let names = t.cols.keys().filter(n => n != group)
  if names.len() == 0 { fail("table", "the frame has no columns") }

  if type(bars) == array {
    for n in bars { if type(n) != str { fail("table", "bars must name number columns, e.g. bars: (\"units\",), found " + type-name(n)) } }
    bars = bars.map(n => (n, auto)).to-dict()
  }
  if type(bars) != dictionary { fail("table", "bars must name number columns, e.g. bars: (\"units\",) or bars: (units: green.lighten(60%))") }
  expect-columns("table", t, bars.keys())
  if not positive-length(bar-width) { fail("table", "bar-width must be a positive length, e.g. 3cm") }
  // each bar column's fill and the largest absolute value it is scaled to
  let bar-of = (:)
  for (name, fill) in bars {
    if name == group { fail("table", "the group column isn't shown, so it can't have bars") }
    if t.schema.at(name) not in numeric and t.cols.at(name).any(v => v != none) { fail("table", "bars need a number column, but " + repr(name) + " has type " + repr(t.schema.at(name))) }
    if fill != auto and type(fill) not in (color, gradient, tiling) { fail("table", "the bar fill for " + repr(name) + " must be a color such as green.lighten(60%), or auto") }
    let top = 0
    // floats, so the smallest int's absolute value doesn't overflow
    for v in t.cols.at(name) { if v != none { let a = calc.abs(float(v)); if a != float.inf and a > top { top = a } } }
    // see-through fills keep the value readable on light and dark pages
    bar-of.insert(name, (fill: if fill == auto { rgb("#3a6ea5").transparentize(60%) } else { fill }, top: top))
  }
  if type(sparklines) != dictionary { fail("table", "sparklines must be a dictionary of new column to the columns it draws, e.g. (trend: (\"Q1\", \"Q2\", \"Q3\"))") }
  for (name, cols) in sparklines {
    if name in names or name == group { fail("table", "the sparkline column " + repr(name) + " would clash with a column; give it another name") }
    if type(cols) != array or cols.len() < 2 { fail("table", "sparkline " + repr(name) + " needs an array of at least two columns, e.g. (\"Q1\", \"Q2\", \"Q3\")") }
    expect-columns("table", t, cols)
    for c in cols { if t.schema.at(c) not in numeric and t.cols.at(c).any(v => v != none) { fail("table", "sparkline " + repr(name) + " needs number columns, but " + repr(c) + " has type " + repr(t.schema.at(c))) } }
  }
  let spark-names = sparklines.keys()
  let width = names.len() + spark-names.len()
  let shown = if max-rows == none { t.n } else { calc.min(max-rows, t.n) }
  let float-value(v) = if v == none { show-value(v) } else { [#fixed(v, digits)] }
  let fmt-of(n) = format.at(n, default: if digits != none and t.schema.at(n) == float { float-value } else { show-value })
  let fmts = names.map(fmt-of)
  let fills = names.map(n => highlight.at(n, default: none))

  // the totals row, one cell per shown column
  let total-row = if totals == none { () } else {
    if type(totals) != dictionary { fail("table", "totals must be a dictionary of column name to aggregation, e.g. (units: bamboo.sum(\"units\"))") }
    expect-columns("table", t, totals.keys())
    let label = [Total]
    for (name, a) in totals {
      if name == group { fail("table", "the group column isn't shown, so it can't have a total") }
      if name == names.first() and type(a) in (str, content) { label = a; continue }
      if not is-agg(a) { fail("table", "the total for " + repr(name) + " must be an aggregation such as bamboo.sum(\"x\")" + if name == names.first() { ", or its label" } else { "" } + ", found " + type-name(a) + if type(a) == function { " (call it: " + repr(a) + "(\"x\"), not " + repr(a) + ")" } else { "" }) }
      expect-input("table", t, a)
    }
    let cells = names.zip(fmts).map(((n, f)) => {
      let a = totals.at(n, default: none)
      if is-agg(a) {
        let v = (a.reduce)(input-of(t, a))
        // `digits` also applies to a float total, such as a mean, in an int column
        let f = if n not in format and digits != none and type(v) == float { float-value } else { f }
        [#f(v)]
      }
      else if n == names.first() { label } else { [] }
    })
    (std.table.hline(),) + cells.map(c => std.table.cell(strong(c))) + spark-names.map(_ => [])
  }

  // a loop over zipped columns, not a per-row closure capturing the frame (which would hash
  // it on every row)
  let body = ()
  let gvals = if group == none { none } else { t.cols.at(group) }
  let gfmt = if group == none { none } else { fmt-of(group) }
  let prev = none
  // each sparkline's values per row, zipped once (not looked up per row through a closure)
  let spark-rows = spark-names.map(k => array.zip(..sparklines.at(k).map(c => t.cols.at(c).slice(0, shown))))
  for (i, vals) in array.zip(..names.map(n => t.cols.at(n).slice(0, shown))).enumerate() {
    if group != none and (i == 0 or gvals.at(i) != prev) {
      body.push(std.table.cell(colspan: width, strong[#gfmt(gvals.at(i))]))
      prev = gvals.at(i)
    }
    for (((v, f), h), n) in vals.zip(fmts).zip(fills).zip(names) {
      let fill = if h != none and v != none { h(v) }
      if type(fill) not in (type(none), color, gradient, tiling) {
        fail("table", "highlight for " + repr(n) + " must return a fill such as red.lighten(70%) or none, found " + type-name(fill))
      }
      let b = bar-of.at(n, default: none)
      let shown-v = if b != none and v != none and calc.abs(float(v)) != float.inf {
        bar-cell([#f(v)], if b.top == 0 { 0 } else { calc.abs(float(v)) / b.top }, if v < 0 { red.transparentize(55%) } else { b.fill }, bar-width)
      } else { [#f(v)] }
      body.push(if fill == none { shown-v } else { std.table.cell(fill: fill, shown-v) })
    }
    for rows in spark-rows { body.push(sparkline(rows.at(i))) }
  }
  let more = if shown < t.n { (std.table.cell(colspan: width)[… #(t.n - shown) more rows],) } else { () }
  std.table(
    ..((columns: width, align: names.map(n => if t.schema.at(n) in numeric { right } else { left }) + spark-names.map(_ => horizon)) + args.named()),
    std.table.header(..(names + spark-names).map(n => [#n])),
    ..body,
    ..more,
    ..total-row,
  )
}
