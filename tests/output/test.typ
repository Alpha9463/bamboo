#import "/src/lib.typ" as bb

#let t = bb.from-cols((
  x: (1, 2, none),
  y: (1.5, none, 3.0),
  when: (datetime(year: 2026, month: 1, day: 2), none, none),
  s: ("a", "b", "c"),
))

// cols: numeric missing values become NaN (Lilaq skips them); others are untouched.
#let (x, y, s) = bb.cols(t, "x", "y", "s")
#assert.eq(x.slice(0, 2), (1, 2))
#assert(float.is-nan(x.last()))
#assert(float.is-nan(y.at(1)))
#assert.eq(s, ("a", "b", "c"))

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
#assert(catch(() => bb.cols(t)).contains("at least one column"))

// A one-column frame renders, including truncation.
#bb.table(bb.from-cols((x: range(5))), max-rows: 2)

// Bools render as plain text, not as code.
#let bt = bb.table(bb.from-cols((b: (true, false))))
#assert(repr(bt).contains("[true]") and not repr(bt).contains("raw("), message: repr(bt))
