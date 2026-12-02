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
