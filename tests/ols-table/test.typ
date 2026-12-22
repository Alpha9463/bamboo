#import "/src/lib.typ" as bb

#let t = bb.from-cols((
  x: (1, 2, 3, 4, 5, 6, 7, 8),
  z: (3, 1, 4, 1, 5, 9, 2, 6),
  y: (2.1, 3.9, 6.2, 7.8, 10.1, 12.2, 13.8, 16.1),
))
#let a = bb.ols(t, "y", "x")
#let b = bb.ols(t, "y", "z", "x")
#let c = bb.ols(t, "y", "z", intercept: false)

#let tab(it) = it.body.children.first().body // the table, then its note
#let text-of(c) = if type(c) == str { c } else if c.has("text") { c.text } else if c.has("body") { text-of(c.body) } else if c.has("child") { text-of(c.child) } else if c.has("children") { c.children.map(text-of).join(default: "") } else if c.func() == linebreak { "/" } else { " " }
#let cells(it) = tab(it).children.filter(c => c.func() not in (table.header, table.hline)).map(text-of)
#let heads(it) = tab(it).children.find(c => c.func() == table.header).children.map(text-of)
#let num(v, d: 3) = text-of(bb.number(digits: d)(v))
#let se(fit, term) = bb.rows(fit.summary).find(r => r.term == term).std-error

// one column per model, terms in the order they first appear, blank where a model lacks one
#let two = bb.ols-table(a, b, c)
#assert.eq(heads(two).slice(1), ("(1)", "(2)", "(3)"))
#let cs = cells(two)
#assert.eq(cs.len(), 4 * (3 + 3)) // intercept, x, z; then n, R², adjusted R²
#assert.eq(range(3).map(i => cs.at(4 * i)), ("intercept", "x", "z"))
#assert.eq(cs.at(3), "") // no intercept in the third model
#assert.eq(cs.at(9), "") // no z in the first
#assert.eq(cs.at(5), num(a.coef.x) + "***/(" + num(se(a, "x")) + ")")
// checked with NumPy and SciPy: p = 0.81 for the first intercept and 0.0039 for z
#assert.eq(cs.at(1), "0.036/(0.140)")
#assert.eq(cs.at(10), "0.063**/(0.012)")
#assert.eq(cs.slice(12, 16), ("n", "8", "8", "8"))
#assert.eq(cs.at(17), num(a.r2))
#assert.eq(cs.at(22), num(b.adj-r2))

// stars: the smaller the p-value, the more; a p-value must be below the level
#let fake(p) = (..a, summary: bb.from-cols((term: ("x",), estimate: (1.0,), std-error: (0.5,), t-value: (2.0,), p-value: (p,))))
#let est(p, ..o) = cells(bb.ols-table(fake(p), ..o)).at(1)
#assert.eq((0.2, 0.05, 0.049, 0.01, 0.009, 0.0009).map(p => est(p)), ("", "", "*", "*", "**", "***").map(s => "1.000" + s + "/(0.500)"))
#assert.eq(est(0.07, stars: (0.01, 0.1, 0.05)), "1.000*/(0.500)") // in any order
#assert.eq(est(0.0001, stars: none), "1.000/(0.500)")
// a perfect fit has no p-value, so no stars
#let exact = bb.from-cols((x: (1, 2, 3), y: (0, 0, 0)))
#let flat = cells(bb.ols-table(bb.ols(exact, "y", "x")))
#assert(not flat.at(1).contains("*"))
#assert.eq(flat.at(7), "–") // R² of a constant y

// options
#let opt = bb.ols-table(a, b, headers: ([Base], "Full"), labels: (x: [Units], intercept: "Constant"), digits: 1, stats: (n: [Rows], sigma: $sigma$), note: [Own note])
#assert.eq(heads(opt).slice(1), ("Base", "Full"))
#assert.eq(cells(opt).at(0), "Constant")
#assert.eq(cells(opt).at(3), "Units")
#assert.eq(cells(opt).len(), 3 * (3 + 2))
#assert.eq(cells(opt).last(), num(b.sigma, d: 1))
#assert(repr(opt).contains("Own note"))
#let note-of(it) = text-of(it.body.children.last()).replace(" ", "")
#assert.eq(note-of(two), "Standarderrorsinbrackets.*p<0.05,**p<0.01,***p<0.001")
// the note follows the levels' size, not the order given; a repeated level counts once
#assert.eq(note-of(bb.ols-table(a, stars: (0.01, 0.1, 0.05, 0.1))), "Standarderrorsinbrackets.*p<0.1,**p<0.05,***p<0.01")
#assert.eq(tab(two).stroke, none)
#assert.eq(note-of(bb.ols-table(a, stars: none)), "Standarderrorsinbrackets.")
#assert.eq(bb.ols-table(a, note: none).body.func(), table) // nothing but the table
#assert.eq(tab(bb.ols-table(a, stroke: 1pt)).stroke, stroke(1pt))

#two
#opt
#figure(two, caption: [Models]) <fig>
#context assert.eq(query(<fig>).first().kind, table)

#assert(catch(() => bb.ols-table()).contains("give at least one fit"))
#assert(catch(() => bb.ols-table(a.summary)).contains("result of ols"))
#assert(catch(() => bb.ols-table((a, b))).contains("spread"))
#assert(catch(() => bb.ols-table(a, b, headers: ([A],))).contains("one header per fit"))
#assert(catch(() => bb.ols-table(a, headers: [A])).contains("headers must be an array"))
#assert(catch(() => bb.ols-table(a, labels: (w: [W]))).contains("no term named \"w\" (terms: \"intercept\", \"x\")"))
#assert(catch(() => bb.ols-table(a, labels: ("x",))).contains("labels must be a dictionary"))
#assert(catch(() => bb.ols-table(a, digits: -1)).contains("digits must be"))
#assert(catch(() => bb.ols-table(a, stars: (0.05))).contains("stars must be an array"))
#assert(catch(() => bb.ols-table(a, stars: (5,))).contains("between 0 and 1"))
#assert(catch(() => bb.ols-table(a, stats: (f: [F]))).contains("stats can show"))
#assert(catch(() => bb.ols-table(a, note: 5)).contains("note must be text or content"))

// the note stays close to the table whatever spacing the document gives blocks
#let height(it) = measure(it, width: 10cm).height
#context assert.eq(height({ set block(spacing: 3em); two }), height(two))
