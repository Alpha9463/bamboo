#import "/src/lib.typ" as bb

#let t = bb.from-cols((
  x: (1, 2, none),
  y: (1.5, none, 3.0),
  when: (datetime(year: 2026, month: 1, day: 2), none, none),
  s: ("a", "b", "c"),
))

// col with several names: one array each; missing values become `missing`.
#let (x, y, s) = bb.col(t, ("x", "y", "s"), missing: float.nan)
#assert.eq(x.slice(0, 2), (1, 2))
#assert(float.is-nan(x.last()))
#assert(float.is-nan(y.at(1)))
#assert.eq(s, ("a", "b", "c"))
#assert.eq(bb.col(t, ("x", "y")).at(1), (1.5, none, 3.0))
#assert.eq(bb.col(t, ("y",)), ((1.5, none, 3.0),)) // an array of one name still gives an array of columns
#assert.eq(bb.col(t, ()), ())
#assert.eq(bb.col(t, "y", missing: 0.0), (1.5, 0.0, 3.0))

// table: one header cell per column, one cell per value, truncation row when needed.
#let tab = bb.table(t)
#assert.eq(tab.func(), table)
#assert.eq(tab.children.len(), 1 + 3 * 4)
#let cut = bb.table(t, max-rows: 1)
#assert.eq(cut.children.len(), 1 + 4 + 1)
#assert.eq(bb.table(t, max-rows: none).children.len(), 1 + 3 * 4)
#assert.eq(bb.table(t, columns: (1fr,) * 4).columns, (1fr,) * 4)

#tab
#cut
#bb.table(t, format: (y: v => if v == none [n/a] else [#calc.round(v, digits: 1)]))

#assert(catch(() => bb.table(t, format: (nope: v => v))).contains("no column named \"nope\""))
#assert(catch(() => bb.table(t, max-rows: -1)).contains("max-rows"))
#assert(catch(() => bb.col(t, 1)).contains("bamboo.col: expected a column name or an array of names"))
#assert(catch(() => bb.col(t)).contains("bamboo.col: expected a column name"))
#assert(catch(() => bb.col(t, "x", "y")).contains("bamboo.col: expected a column name"))
#assert(catch(() => bb.col(t, ("x", "nope"))).contains("bamboo.col: no column named \"nope\""))

// A one-column frame renders, including truncation.
#bb.table(bb.from-cols((x: range(5))), max-rows: 2)

// Bools render as plain text, not as code.
#let bt = bb.table(bb.from-cols((b: (true, false))))
#assert(repr(bt).contains("[true]") and not repr(bt).contains("raw("), message: repr(bt))

// digits: fixed decimals for float columns; format wins; ints untouched.
#import "/src/output.typ": fixed
#assert.eq((fixed(2.5, 2), fixed(-1.005, 2), fixed(7.0, 0), fixed(float.inf, 2), fixed(1e-7, 2)), ("2.50", "−1.00", "7", "∞", "0.00"))
#let dt = bb.table(bb.from-cols((a: (1.5, none), b: (1, 2), c: (0.125, 2.0))), digits: 2, format: (c: v => [c]))
#assert(repr(dt).contains("[1.50]") and repr(dt).contains("[–]") and repr(dt).contains("[1]") and not repr(dt).contains("[0.13]"), message: repr(dt))
#assert(catch(() => bb.table(t, digits: -1)).contains("digits must be"))
// cols: an all-missing column gives NaN too.
#assert(bb.col(bb.from-cols((e: (none, none))), "e", missing: float.nan).all(v => v != v))
#assert.eq((fixed(-0.0, 2), fixed(-1e-10, 2), fixed(1.0 / 3, 16), fixed(-2.0, 15), fixed(1e15 + 0.25, 2), fixed(2.5, 0), fixed(0.004, 2)), ("0.00", "0.00", "0.3333333333333333", "−2.000000000000000", "1000000000000000.30", "3", "0.00"))
#assert.eq(fixed(-0.005, 2), "−0.01")
#assert.eq((fixed(-6e-16, 15), fixed(-0.25, 16)), ("0.000000000000000", "−0.2500000000000000"))
// Number columns are right-aligned unless align is given.
#let al = bb.table(bb.from-cols((s: ("a",), n: (1,), f: (1.5,))))
#assert.eq(al.align, (left, right, right))
#assert.eq(bb.table(bb.from-cols((s: ("a",), n: (1,))), align: center).align, center)

// number and percent formats
#let nf(f, v) = f(v).text
#assert.eq(nf(bb.number(digits: 2, thousands: ","), 1234567.891), "1,234,567.89")
#assert.eq(nf(bb.number(thousands: ","), -1234567), "−1,234,567")
#assert.eq(nf(bb.number(thousands: ","), 123), "123")
#assert.eq(nf(bb.number(digits: 1, thousands: ".", decimal: ","), 1234.56), "1.234,6")
#assert.eq(nf(bb.number(thousands: " "), 1000.5), "1 000.5")
#assert.eq(nf(bb.number(digits: 0, thousands: ","), 999.6), "1,000")
#assert.eq(nf(bb.number(thousands: ","), float.inf), "∞")
#assert.eq(nf(bb.number(), none), "–")
#assert.eq(nf(bb.number(digits: 2, prefix: "$", suffix: " USD"), 5), "$5.00 USD")
#assert.eq(bb.number(prefix: [*x*])(5), [#""#([*x*])#"5"#""])
#assert.eq(nf(bb.percent(), 0.256), "26%")
#assert.eq(nf(bb.percent(digits: 1), 0.256), "25.6%")
#assert.eq(nf(bb.percent(digits: 1, decimal: ","), -0.5), "−50,0%")
#assert(catch(() => bb.number(digits: -1)).contains("digits must be"))
#assert(catch(() => bb.number()("x")).contains("expected a number"))
#assert(catch(() => bb.percent(decimal: 1)).contains("decimal must be text"))

// totals, group and highlight
#let rep-t = bb.from-cols((region: ("N", "N", "S"), units: (10, 20, 30), price: (1.5, 2.5, none)))
#let tt1 = bb.table(rep-t, totals: (units: bb.sum("units"), price: bb.mean("price")))
#assert(repr(tt1).contains("[Total]") and repr(tt1).contains("[60]") and repr(tt1).contains("[2]"), message: repr(tt1))
#assert.eq(tt1.children.len(), 1 + 3 * 3 + 1 + 3) // header, rows, hline, totals
#assert(repr(bb.table(rep-t, totals: (region: [Gesamt], units: bb.sum("units")))).contains("[Gesamt]"))
#assert(repr(bb.table(rep-t, totals: (units: bb.count()), format: (units: bb.number(digits: 1)))).contains("3.0"))
#let tg = bb.table(rep-t, group: "region")
#assert.eq(tg.columns, (auto, auto))
#assert.eq(tg.children.len(), 1 + 2 + 3 * 2) // header, two group rows, rows
#let th = bb.table(rep-t, highlight: (units: v => if v > 15 { red }))
#assert.eq(th.children.filter(c => c.func() == table.cell and c.has("fill") and c.fill == red).len(), 2)
#tt1
#tg
#th
#assert(catch(() => bb.table(rep-t, totals: (units: 5))).contains("must be an aggregation"))
#assert(catch(() => bb.table(rep-t, totals: (units: bb.mean("region")))).contains("needs a column of type"))
#assert(catch(() => bb.table(rep-t, totals: ("units",))).contains("totals must be a dictionary"))
#assert(catch(() => bb.table(rep-t, group: "region", totals: (region: bb.count()))).contains("isn't shown"))
#assert(catch(() => bb.table(rep-t, group: "nope")).contains("no column named"))
#assert(catch(() => bb.table(bb.select(rep-t, "units"), group: "units")).contains("needs another column"))
#assert(catch(() => bb.table(rep-t, highlight: (units: red))).contains("must be a function"))
// review fixes
#assert.eq(nf(bb.number(digits: 0, thousands: ","), 9007199254740993), "9,007,199,254,740,993")
#assert.eq(nf(bb.number(digits: 2), 7), "7.00")
#assert(catch(() => bb.percent(digits: none)).contains("digits must be a non-negative integer"))
#assert(catch(() => bb.table(rep-t, highlight: (units: v => v > 2))).contains("must return a fill"))
#assert(catch(() => bb.table(rep-t, group: "region", totals: (region: [x]))).contains("isn't shown"))
#assert(catch(() => bb.table(rep-t, group: "region", highlight: (region: v => red))).contains("can't be highlighted"))
#assert.eq(nf(bb.number(digits: 2, prefix: "$"), -5), "−$5.00")
#assert.eq(bb.number(prefix: [*x*])(-5), [#"−"#([*x*])#"5"#""])
#bb.table(bb.from-cols((year: (1, 1, 2), x: (1, 2, 4))), group: "year", format: (year: v => v + 1))
#assert(repr(bb.table(bb.from-cols((x: (1, 2, 4))), digits: 2, totals: (x: bb.mean("x")))).contains("[2.33]"))

// data bars and sparklines
#let bt = bb.from-cols((region: ("N", "S", "E"), units: (10, -20, none), q1: (1, 2, 3), q2: (2.5, none, 1), q3: (4, 1, 1)))
#let tb = bb.table(bt, bars: ("units",), sparklines: (trend: ("q1", "q2", "q3")))
#assert.eq(tb.columns.len(), 6)
#assert.eq(tb.children.len(), 1 + 3 * 6) // header, then 5 values and a sparkline per row
#assert.eq(tb.align.last(), horizon)
#assert(repr(tb.children.first()).contains("[trend]"))
#let tb2 = bb.table(bt, bars: (units: green), group: "region", totals: (units: bb.sum("units")), sparklines: (t: ("q1", "q3")))
#assert.eq(tb2.children.len(), 1 + 3 + 3 * 5 + 1 + 5) // header, group rows, rows, hline, totals
#tb
#tb2
#bb.sparkline((3, 5, none, 4, none, 8, 9)) #bb.sparkline((2, 2)) #bb.sparkline(()) #bb.sparkline((1,), width: 1em)
#assert(catch(() => bb.table(bt, bars: ("region",))).contains("bars need a number column, but \"region\" has type str"))
#assert(catch(() => bb.table(bt, bars: (units: 5))).contains("must be a color"))
#assert(catch(() => bb.table(bt, bars: ("nope",))).contains("no column named \"nope\""))
#assert(catch(() => bb.table(bt, bars: "units")).contains("bars must name number columns"))
#assert(catch(() => bb.table(bt, bar-width: 0pt, bars: ("units",))).contains("bar-width must be a positive length"))
#assert(catch(() => bb.table(bt, group: "region", bars: ("region",))).contains("can't have bars"))
#assert(catch(() => bb.table(bt, sparklines: (units: ("q1", "q2")))).contains("would clash with a column"))
#assert(catch(() => bb.table(bt, sparklines: (t: ("q1",)))).contains("at least two columns"))
#assert(catch(() => bb.table(bt, sparklines: (t: ("q1", "region")))).contains("needs number columns, but \"region\""))
#assert(catch(() => bb.table(bt, sparklines: ("q1", "q2"))).contains("sparklines must be a dictionary"))
#assert(catch(() => bb.sparkline(5)).contains("expected an array of numbers"))
#assert(catch(() => bb.sparkline(("a",))).contains("must be numbers or none"))
#assert(catch(() => bb.sparkline((1, 2), height: -1pt)).contains("height must be a positive length"))
#bb.sparkline((1, float.nan, 3)) #bb.sparkline((5, none)) #bb.sparkline((1, 3, 2), stroke: 3pt + red)
#assert(catch(() => bb.sparkline((1, 2), stroke: none)).contains("stroke must be a stroke"))
#assert(catch(() => bb.table(bt, bars: (1,))).contains("found int"))
#bb.table(bb.from-cols((v: (-9223372036854775807 - 1, 5))), bars: ("v",))
#bb.table(bb.from-cols((n: ("a", "b"), v: (10, -4))), bars: ("v",), columns: (1cm, 1.5cm))
#bb.sparkline((1, 2, 3), width: 2pt, height: 2pt) #bb.sparkline((-9223372036854775807 - 1, 9223372036854775807))
#bb.table(bt, bars: ("units", "q1"), align: (left, center, right, left, left, left), sparklines: (t: ("q1", "q3")))
#bb.sparkline((1, 5, 2, 8), stroke: 0.3em + red) #bb.sparkline((1, 5, 2), width: 3em, height: 1.5em)
#[
  #set text(lang: "ar")
  #bb.table(bb.from-cols((v: (10, 50, -75))), bars: ("v",), bar-width: 2cm, columns: (8cm,), format: (v: x => if x == 50 [50 is a rather wide label] else [#x]), align: start)
]
#bb.table(bb.from-cols((v: (10, 50))), bars: ("v",), columns: (1.5cm,), align: right, format: (v: x => if x == 50 [a rather wide label for fifty] else [#x]))

// bars beside their values
#let side(a, ..args) = bb.table(bt, bars: (units: (align: a, fill: green)), ..args)
#assert.eq(side(auto), bb.table(bt, bars: (units: green)))
#assert.eq(bb.table(bt, bars: (units: (:))), bb.table(bt, bars: ("units",)))
#assert.eq(side(left).align.at(1), right) // the header and totals stay with the values
#assert.eq(side(right).align.at(1), left)
#assert.eq(side(start).align.at(1), end)
#context {
  // beside, a column is wider by the widest value and the gap; both sides take the same room
  let extra = measure(side(left)).width - measure(side(auto)).width
  assert(calc.abs(extra - measure[−20].width - 0.5em.to-absolute()) < 0.01pt, message: repr(extra))
  assert(calc.abs(measure(side(right)).width - measure(side(left)).width) < 0.01pt)
}
// with the bar on the right, a missing value and a total end where the values do, and an
// indent doesn't move values onto their bars; the marks are drawn at each value's end
#[
  #set par(first-line-indent: (amount: 2em, all: true))
  #let mark(v) = [#if v == none [–] else [#v]#box[#metadata(none)<value-end>]]
  #bb.table(bb.from-cols((v: (120.0, -20.0, none, float.inf, 1000.0))), bars: (v: (align: right)), format: (v: mark), totals: (v: bb.min("v")))
]
#context {
  let ends = query(<value-end>).map(m => m.location().position().x)
  assert.eq(ends.len(), 6)
  assert(ends.all(x => calc.abs(x - ends.first()) < 0.01pt), message: repr(ends))
  // no indent: the values end one value's width (and the cell's inset) into the table
  assert(calc.abs(ends.first() - here().position().x - measure[1000].width - 5pt) < 0.01pt, message: repr(ends))
}
#side(left, icons: (units: "arrows"), totals: (units: bb.sum("units")))
#side(right, columns: (1cm, 1.5cm, 1cm, 1cm, 1cm)) // narrow: the bars shrink
#side(left, columns: (1cm, 0.5cm, 1cm, 1cm, 1cm))
#side(left, max-rows: 0)
#[#set text(lang: "ar"); #side(start)]
#assert(catch(() => side(center)).contains("must be left, right, start, end or auto, found center"))
#assert(catch(() => side("left")).contains("must be left, right, start, end or auto"))
#assert(catch(() => bb.table(bt, bars: (units: (color: red)))).contains("can set fill and align, found \"color\""))
#assert(catch(() => bb.table(bt, bars: (units: (fill: 5)))).contains("must be a color"))

// p-values: a table format, and in running text with the p
#for (p, s) in ((0.188, "0.188"), (0.0496, "0.050"), (0.001, "0.001"), (0.00099999, "<0.001"), (0, "<0.001"), (1, "1.000"), (0.9999, ">0.999"), (0.9994, "0.999"), (none, "–")) {
  assert.eq(nf(bb.p-value(), p), s)
}
#assert.eq(nf(bb.p-value(digits: 2, decimal: ","), 0.004), "<0,01")
#assert.eq(nf(bb.p-value(digits: 1), 0.97), ">0.9")
#assert.eq(bb.p-value(0.188), box($p #sym.eq #"0.188"$))
#assert.eq(bb.p-value(1e-9, digits: 4), box($p #sym.lt #"0.0001"$))
#assert.eq(bb.p-value(0.9999, decimal: ","), box($p #sym.gt #"0,999"$))
#assert.eq(nf(bb.p-value(digits: 14), 0.12345678901234), "0.12345678901234")
#assert.eq(bb.p-value(none), [–])
#bb.p-value(0.03) #bb.p-value(0.0003) #bb.table(bb.from-cols((p: (0.5, 1e-5, none))), format: (p: bb.p-value()))
#assert(catch(() => bb.p-value(1.2)).contains("between 0 and 1, found 1.2"))
#assert(catch(() => bb.p-value(-0.1)).contains("between 0 and 1"))
#assert(catch(() => bb.p-value(float.nan)).contains("between 0 and 1"))
#assert(catch(() => bb.p-value("a")).contains("expected a number, found str"))
#assert(catch(() => bb.p-value(0.1, 0.2)).contains("expected one p-value"))
#assert(catch(() => bb.p-value(float.inf)).contains("between 0 and 1"))
#assert(catch(() => bb.p-value(digits: 0)).contains("digits must be"))
#assert(catch(() => bb.p-value(digits: 15)).contains("from 1 to 14"))
#assert(catch(() => bb.p-value(decimal: 1)).contains("decimal must be text"))
#assert(catch(() => bb.p-value(digit: 2)).contains("unexpected argument"))
#assert(catch(() => bb.table(bb.from-cols((p: (0.5,))), format: (p: bb.p-value))).contains("call it to make a format"))

// accounting formats
#assert.eq(nf(bb.number(thousands: ",", negative: "parens"), -1234.5), "(1,234.5)")
#assert.eq(nf(bb.number(prefix: "$", digits: 2, negative: "parens"), -5), "($5.00)")
#assert.eq(nf(bb.number(prefix: "$", negative: "parens"), 5), "$5")
#assert.eq(nf(bb.percent(negative: "parens"), -0.25), "(25%)")
#assert.eq(nf(bb.percent(digits: 1), -0.0001), "0.0%") // no sign once rounded to zero
#assert.eq(bb.number(negative-fill: red)(-3), text(fill: red, "−3"))
#assert.eq(bb.percent(negative: "parens", negative-fill: red)(-0.5), text(fill: red, "(50%)"))
#assert.eq(nf(bb.number(negative-fill: red), 3), "3")
#assert.eq(bb.number(prefix: [\$], negative: "parens")(-3), [(#[\$]#"3"#"")])
#assert(catch(() => bb.number(negative: "brackets")).contains("negative must be \"minus\""))
#assert(catch(() => bb.percent(negative-fill: 3)).contains("negative-fill must be a color"))

// colour scales, icons and header groups
#let st = bb.from-cols((r: ("a", "b", "c"), x: (0, 5, 10), y: (-4, 0, 2), z: (1.5, none, 3.0)))
#let fills-of(tab) = tab.children.filter(c => c.func() == table.cell and c.has("fill")).map(c => c.fill)
#let bw = gradient.linear(white, black)
#assert.eq(fills-of(bb.table(st, scale: (x: bw))), (0%, 50%, 100%).map(p => bw.sample(p)))
#assert.eq(fills-of(bb.table(st, scale: (x: bw), scale-range: (0, 5))), (0%, 100%, 100%).map(p => bw.sample(p))) // clamped
#assert.eq(fills-of(bb.table(st, scale: (x: bw, y: bw), scale-range: "all")), (4, 0, 9, 4, 14, 6).map(k => bw.sample(k / 14 * 100%))) // one range, -4 to 10
#assert.eq(fills-of(bb.table(st, scale: (y: bw))), (0%, 2 / 3 * 100%, 100%).map(p => bw.sample(p)))
#let dv = fills-of(bb.table(st, scale: (y: "diverging")))
#assert.eq(dv.len(), 3)
#assert.eq(dv.at(1).components().last(), 0%) // 0 is the clear middle of a diverging scale
#assert.eq(fills-of(bb.table(st, scale: ("z",))).len(), 2) // no fill for a missing value
#assert.eq(fills-of(bb.table(st, scale: (x: bw), highlight: (x: v => if v == 5 { red }))), (bw.sample(0%), red, bw.sample(100%)))
#assert.eq(fills-of(bb.table(bb.from-cols((x: (3, 3))), scale: (x: bw))), (bw.sample(50%),) * 2)
#let ict = bb.table(st, icons: (y: "arrows", x: "dots"))
#assert.eq(ict.children.len(), 1 + 3 * 4)
#assert(repr(ict).contains("polygon") and repr(ict).contains("circle"))
#let hg = bb.table(st, header-groups: (Values: ("x", "y")), sparklines: (t: ("x", "y")))
#let hcells = hg.children.first().children
#assert.eq(hcells.len(), 4 + 2) // r, Values, z, t on top; then x and y
#assert.eq((hcells.at(0).rowspan, hcells.at(1).colspan), (2, 2))
#assert.eq(bb.table(st, header-groups: ("Last two": ("z", "t")), sparklines: (t: ("x", "y"))).children.first().children.len(), 4 + 2)
#ict
#hg
#bb.table(st, scale: ("x", "y"), icons: (y: "arrows"), bars: ("y",), header-groups: (Values: ("x", "y")), format: (y: bb.number(negative: "parens", negative-fill: red)))
#assert(catch(() => bb.table(st, scale: ("r",))).contains("colour scales need a number column, but \"r\""))
#assert(catch(() => bb.table(st, scale: (x: red))).contains("must be auto, \"diverging\" or a gradient"))
#assert(catch(() => bb.table(st, scale: (1,))).contains("scale must name number columns"))
#assert(catch(() => bb.table(st, scale: ("x",), scale-range: (5, 1))).contains("two increasing numbers"))
#assert(catch(() => bb.table(st, scale: ("x",), scale-range: "row")).contains("scale-range must be"))
#assert(catch(() => bb.table(st, icons: (x: "flags"))).contains("must be \"arrows\" or \"dots\""))
#assert(catch(() => bb.table(st, icons: ("x",))).contains("icons must be a dictionary"))
#assert(catch(() => bb.table(st, group: "r", icons: (r: "dots"))).contains("isn't shown"))
#assert(catch(() => bb.table(st, header-groups: (A: ("x", "z")))).contains("needs adjacent columns"))
#assert(catch(() => bb.table(st, header-groups: (A: ("x", "y"), B: ("y", "z")))).contains("in two header groups"))
#assert(catch(() => bb.table(st, header-groups: (A: ("x", "nope")))).contains("no column named \"nope\""))
#assert(catch(() => bb.table(st, header-groups: (A: "x"))).contains("needs an array of column names"))
#assert(catch(() => bb.table(st, group: "r", header-groups: (A: ("r", "x")))).contains("isn't shown"))

// subtotals, merge, row-fill, striped, top and bottom
#let mt = bb.from-cols((g: ("a", "a", "b", "b", "b"), k: ("x", "x", "x", "y", "y"), u: (1, 2, 3, 4, 5)))
#let sub = bb.table(mt, group: "g", subtotals: (u: bb.sum("u")), totals: (u: bb.sum("u")))
#assert.eq(sub.children.len(), 1 + 2 + 5 * 2 + 2 * 2 + 1 + 2) // header, headings, rows, subtotals, hline, totals
#assert(repr(sub).contains("[Subtotal]") and repr(sub).contains("[3]") and repr(sub).contains("[12]"))
#assert(repr(bb.table(mt, group: "g", subtotals: (k: [Sum], u: bb.mean("u")))).contains("[Sum]"))
#let cut-sub = bb.table(mt, group: "g", subtotals: (u: bb.sum("u")), max-rows: 4)
#assert.eq(cut-sub.children.len(), 1 + 2 + 4 * 2 + 2 + 1) // only group a is complete
#let mg = bb.table(mt, merge: ("g", "k"))
#let spans = mg.children.filter(c => c.func() == table.cell and c.has("rowspan")).map(c => c.rowspan)
#assert.eq(spans, (2, 2, 3, 2)) // k: x x / x / y y, its run of x breaking where g changes (a one-row cell is plain)
#assert.eq(mg.children.len(), 1 + 5 + 2 + 3) // header, u, then g's and k's merged cells
#assert.eq(bb.table(mt, merge: "k", group: "g").children.filter(c => c.func() == table.cell and c.has("rowspan")).map(c => c.rowspan), (2, 2))
#let fills2(tab) = tab.children.filter(c => c.func() == table.cell and c.has("fill") and c.fill != none).map(c => c.fill)
#assert.eq(fills2(bb.table(mt, striped: yellow)).len(), 2 * 3)
#assert.eq(fills2(bb.table(mt, row-fill: r => if r.g == "b" and r.u > 3 { blue })), (blue,) * 6)
#assert.eq(fills2(bb.table(mt, merge: ("g",), striped: yellow)), (yellow,) * 4) // g's merged cells take none
#assert.eq(fills2(bb.table(mt, top: (u: 2))).len(), 2)
#assert.eq(fills2(bb.table(bb.from-cols((u: (5, 5, 1, 3))), top: (u: (1, blue)), bottom: (u: (2, red)))), (blue, blue, red, red))
#assert.eq(fills2(bb.table(mt, top: (u: 2), highlight: (u: v => if v == 5 { red }), striped: yellow)).slice(0, 2), (yellow, yellow))
#assert.eq(fills2(bb.table(mt, top: (u: 0))).len(), 0)
#sub
#mg
#bb.table(mt, merge: ("g",), striped: true, top: (u: 1), bottom: (u: 1), sparklines: (s: ("u", "u")), row-fill: r => if r.k == "y" { green.transparentize(80%) })
#assert(catch(() => bb.table(mt, subtotals: (u: bb.sum("u")))).contains("subtotals need group"))
#assert(catch(() => bb.table(mt, group: "g", subtotals: (u: 3))).contains("the subtotal for \"u\" must be an aggregation"))
#assert(catch(() => bb.table(mt, merge: 3)).contains("merge must name columns"))
#assert(catch(() => bb.table(mt, merge: ("nope",))).contains("no column named"))
#assert(catch(() => bb.table(mt, group: "g", merge: ("g",))).contains("can't be merged"))
#assert(catch(() => bb.table(mt, row-fill: red)).contains("row-fill must be a function"))
#assert(catch(() => bb.table(mt, row-fill: r => 3)).contains("row-fill must return a fill"))
#assert(catch(() => bb.table(mt, striped: "yes")).contains("striped must be true, false or a fill"))
#assert(catch(() => bb.table(mt, top: (u: -1))).contains("must be a count such as 3"))
#assert(catch(() => bb.table(mt, top: (u: (2, 3)))).contains("must be a color"))
#assert(catch(() => bb.table(mt, bottom: (k: 2))).contains("bottom highlights need a number column"))
#assert(catch(() => bb.table(mt, top: ("u",))).contains("top must be a dictionary"))
#assert.eq(fills2(bb.table(bb.from-cols((u: (1, 5, 3))), row-fill: r => if r.u > 2 { yellow })), (yellow, yellow))
#assert.eq(fills2(bb.table(mt, merge: ("g",), fill: yellow)).len(), 0) // merged cells don't set fill: none over table()'s
#assert(catch(() => bb.table(st, header-groups: (A: ("x", "x")))).contains("named twice in header group"))
#[
  #set text(dir: rtl)
  #bb.table(st, icons: (x: "dots", y: "arrows"), bars: ("y",))
]
#bb.table(st, icons: (z: "dots"), align: left)

// labels: header text or content per column, sparkline columns included
#let heads(tab) = tab.children.first().children.map(c => if c.func() == table.cell { c.body } else { c })
#let lb = bb.table(st, labels: (x: [Price (€)], z: $R^2$, t: "Trend"), sparklines: (t: ("x", "y")), format: (x: bb.number(digits: 1)), totals: (x: bb.sum("x")))
#assert.eq(heads(lb), ([#"r"], [Price (€)], [#"y"], [#$R^2$], [#"Trend"]))
#assert(repr(lb).contains("[15.0]")) // the other options still use the column's own name
// in both header rows, with header-groups naming columns, not labels
#assert.eq(heads(bb.table(st, labels: (r: [Row], y: [Why]), header-groups: (V: ("x", "y")))), ([#[Row]], [#"V"], [#"z"], [#"x"], [Why]))
#assert.eq(heads(bb.table(st, labels: (x: "Same", y: "Same", z: []))), ([#"r"], [#"Same"], [#"Same"], []))
#lb
#assert(catch(() => bb.table(st, labels: (nope: [A]))).contains("no column named \"nope\""))
#assert(catch(() => bb.table(st, labels: ("A", "B"))).contains("labels must be a dictionary"))
#assert(catch(() => bb.table(st, labels: (x: 3))).contains("the label for \"x\" must be text or content, found int"))
#assert(catch(() => bb.table(st, group: "r", labels: (r: [Row]))).contains("isn't shown"))
