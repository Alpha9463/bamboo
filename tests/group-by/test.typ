#import "/src/lib.typ" as bb

#let t = bb.from-cols((
  region: ("EU", "US", "EU", none, "US", "EU"),
  rev: (10, 20, 5, 7, none, 1),
  price: (1.5, 2.0, 2.5, 1.0, 3.0, 4.0),
))

#let g = bb.group-by(t, "region",
  n: bb.count(),
  n-rev: bb.count("rev"),
  total: bb.sum("rev"),
  avg: bb.mean("rev"),
  med: bb.median("price"),
  lo: bb.min("price"),
  hi: bb.max("price"),
  sd: bb.sd("price"),
  var: bb.var("price"),
  q: bb.quantile("price", 0.25),
  kinds: bb.n-unique("rev"),
  first: bb.first("rev"),
  last: bb.last("rev"),
  spread: bb.agg("price", vs => calc.max(..vs) - calc.min(..vs)),
)
// Groups are sorted by key, missing key last.
#assert.eq(bb.col(g, "region"), ("EU", "US", none))
#assert.eq(bb.col(g, "n"), (3, 2, 1))
#assert.eq(bb.col(g, "n-rev"), (3, 1, 1))
#assert.eq(bb.col(g, "total"), (16, 20, 7))
#assert.eq(bb.col(g, "avg"), (16 / 3, 20.0, 7.0))
#assert.eq(bb.col(g, "med"), (2.5, 2.5, 1.0))
#assert.eq(bb.col(g, "lo"), (1.5, 2.0, 1.0))
#assert.eq(bb.col(g, "hi"), (4.0, 3.0, 1.0))
#assert.eq(bb.col(g, "var").first(), 19 / 12) // sample variance of 1.5, 2.5, 4
#assert.eq(bb.col(g, "sd").first(), calc.sqrt(19 / 12))
#assert.eq(bb.col(g, "var").last(), none) // fewer than two values
#assert.eq(bb.col(g, "q").first(), 2.0) // type 7: 1.5 + 0.5 * (2.5 - 1.5)
#assert.eq(bb.col(g, "kinds"), (3, 1, 1))
#assert.eq(bb.col(g, "first"), (10, 20, 7))
#assert.eq(bb.col(g, "last"), (1, 20, 7))
#assert.eq(bb.col(g, "spread").first(), 2.5)
#assert.eq(bb.schema(g).region, str)

// Several keys; no keys means one group; pipe form.
#let two = bb.group-by(t, "region", "rev", n: bb.count())
#assert.eq(bb.nrow(two), 6)
#assert.eq(bb.rows(bb.group-by(t, total: bb.sum("rev"))), ((total: 43),))
#assert.eq(bb.pipe(t, bb.group-by("region", n: bb.count())), bb.group-by(t, "region", n: bb.count()))
#assert.eq(bb.nrow(bb.group-by(bb.head(t, 0), "region", n: bb.count())), 0)

// Errors.
#assert(catch(() => bb.group-by(t, "region")).contains("at least one aggregation"))
#assert(catch(() => bb.group-by(t, "region", x: 1)).contains("must be an aggregation"))
#assert(catch(() => bb.group-by(t, "region", total: bb.sum("region"))).contains("sum(\"region\") needs a column of type int or float"))
#assert(catch(() => bb.group-by(t, "region", region: bb.count())).contains("already a key column"))
#assert(catch(() => bb.group-by(t, "nope", n: bb.count())).contains("no column named \"nope\""))
#assert(catch(() => bb.quantile("price", 2)).contains("from 0 to 1"))

// Zero rows: aggregation columns keep sensible types.
#let none-left = bb.group-by(bb.head(t, 0), "region", s: bb.sum("rev"), m: bb.mean("rev"), n: bb.count(), lo: bb.min("price"), u: bb.n-unique("rev"))
#assert.eq(bb.nrow(none-left), 0)
#assert.eq(bb.schema(none-left), (region: str, s: int, m: float, n: int, lo: float, u: int))
// Every key missing: the key keeps its type.
#let nokey = bb.from-cols((k: (1, 2), v: (3, 4)))
#let nokey = bb.mutate(nokey, k: (none, none))
#assert.eq(bb.schema(bb.group-by(bb.filter(t, r => r.rev == none), "rev", n: bb.count())).rev, int)
// An all-missing column (typed str) can still be summed.
#let blank = bb.read-csv(bytes("g,x\na,\nb,\n"))
#assert.eq(bb.col(bb.group-by(blank, "g", s: bb.sum("x"), m: bb.mean("x")), "s"), (0, 0))
// n-unique counts distinct values; -0.0 and 0.0 are one value and one group.
#assert.eq(bb.col(bb.group-by(bb.from-cols((v: (1, 2, 2, none, 1))), u: bb.n-unique("v")), "u"), (2,))
#assert.eq(bb.nrow(bb.group-by(bb.from-cols((k: (-0.0, 0.0))), "k", n: bb.count())), 1)
// Content keys keep first-seen order.
#assert.eq(bb.col(bb.group-by(bb.from-cols((k: ([q], [p], [q]))), "k", n: bb.count()), "n"), (2, 1))
#assert(catch(() => bb.agg(none, vs => 1)).contains("bamboo.agg: the column name must be a string"))
#assert(catch(() => bb.quantile("rev", float.nan)).contains("q must be a number"))

// Only count works without a column.
#assert(catch(() => bb.sum(none)).contains("bamboo.sum: the column name must be a string, found none"))
#assert(catch(() => bb.max(none)).contains("bamboo.max: the column name must be a string"))
// Result types match the declared types.
#assert.eq(bb.schema(bb.group-by(t, q: bb.quantile("rev", 0))).q, float)
#let fl = bb.from-cols((g: ("a", "b"), x: (1.5, none)))
#let fl = bb.filter(fl, r => r.x == none)
#assert.eq(bb.schema(bb.group-by(fl, "g", s: bb.sum("x"))).s, float)
#assert.eq(bb.col(bb.group-by(fl, "g", s: bb.sum("x")), "s"), (0.0,))

// Integer overflow gives a bamboo error; mean, var and median work in floats.
#let big = bb.from-cols((a: (9223372036854775807, 1)))
#assert(catch(() => bb.group-by(big, s: bb.sum("a"))).contains("bamboo.sum: the sum of \"a\" is too large for an integer"))
#assert.eq(bb.col(bb.group-by(bb.from-cols((a: (9223372036854775807, -9223372036854775807))), m: bb.median("a"), v: bb.mean("a")), "m"), (0.0,))
#assert.eq(bb.col(bb.group-by(bb.from-cols((v: (-0.0, 0.0, 1.0))), u: bb.n-unique("v")), "u"), (2,))
// A sum whose total fits is exact even when a partial sum in row order would overflow.
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (9000000000000000000, 9000000000000000000, -9000000000000000000))), s: bb.sum("x")), "s"), (9000000000000000000,))

// Quantiles next to an infinity give it (as R; NumPy gives NaN); undefined results are missing.
#let infs = bb.read-csv(bytes("g,x\na,1\na,2\na,1e400\n"))
#assert.eq(bb.col(bb.group-by(infs, "g", m: bb.median("x"), q: bb.quantile("x", 1), lo: bb.quantile("x", 0.25)), "m"), (2.0,))
#assert.eq(bb.col(bb.group-by(infs, "g", q: bb.quantile("x", 1)), "q"), (float.inf,))
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (float.inf, -float.inf))), m: bb.mean("x"), s: bb.sum("x")), "m"), (none,))
// A sum that fits is exact even with huge parts; one that doesn't is an error.
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (5000000000000000000, -5000000000000000000, 7))), s: bb.sum("x")), "s"), (7,))
// Aggregations check their arguments and need names.
#assert(catch(() => bb.quantile("x")).contains("bamboo.quantile: expected a column name and a quantile from 0 to 1, e.g. quantile(\"x\", 0.9)"))
#assert(catch(() => bb.sum()).contains("bamboo.sum: expected a column name, e.g. sum(\"x\")"))
#assert(catch(() => bb.group-by(t, "region", bb.count())).contains("bamboo.group-by: aggregations need names, e.g. n: bamboo.count()"))
// Quantiles next to -inf too, and an exact 64-bit sum at the limit.
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (-float.inf, 1.0))), m: bb.median("x")), "m"), (-float.inf,))
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (-float.inf, 1.0, 2.0))), q: bb.quantile("x", 0.25)), "q"), (-float.inf,))
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (-float.inf, float.inf))), m: bb.median("x")), "m"), (none,))
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (9223372036854775806, 1))), s: bb.sum("x")), "s"), (9223372036854775807,))
#assert(catch(() => bb.group-by(bb.from-cols((x: (9223372036854775807, 1))), s: bb.sum("x"))).contains("is too large for an integer"))
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (-9223372036854775807, -1))), s: bb.sum("x")), "s"), (-9223372036854775807 - 1,))
#assert(catch(() => bb.quantile(q: 0.5, "x")).contains("expected a column name and a quantile from 0 to 1, without names, e.g. quantile(\"x\", 0.9)"))
#assert.eq(bb.col(bb.group-by(bb.from-cols((v: ("a", "b", "a", none))), u: bb.n-unique("v")), "u"), (2,))
// A sum whose total fits is exact whatever the row order; huge opposite values interpolate.
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (9223372036854775807, 1, -1))), s: bb.sum("x")), "s"), (9223372036854775807,))
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (-1.7e308, 1.7e308))), m: bb.median("x")), "m"), (0.0,))
#assert(catch(() => bb.sum(1, 2)).contains("bamboo.sum: expected a column name, e.g."))
// More than 10,000 values on the exact path (Typst caps while loops at 10,000 rounds).
#let alt = range(10001).map(i => if calc.even(i) { 1000000000000000 } else { -1000000000000000 })
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: alt)), s: bb.sum("x")), "s"), (1000000000000000,))

// value-counts: most common first, ties in key order, missing values counted
#let vc = bb.from-cols((k: ("b", "a", none, "b", "a", "c", "b"), m: (1, 1, 1, 2, 1, 1, 1)))
#assert.eq(bb.col(bb.value-counts(vc, "k"), "k"), ("b", "a", "c", none))
#assert.eq(bb.col(bb.value-counts(vc, "k"), "count"), (3, 2, 1, 1))
#assert.eq(bb.col(bb.value-counts(vc), "count"), (2, 2, 1, 1, 1))
#assert.eq(bb.names(bb.value-counts(vc)), ("k", "m", "count"))
#assert.eq(bb.pipe(vc, bb.value-counts("k")), bb.value-counts(vc, "k"))
#assert.eq(bb.nrow(bb.value-counts(bb.head(vc, 0), "k")), 0)
#assert(catch(() => bb.value-counts(bb.rename(vc, count: "m"), "count")).contains("rename the column"))

// weighted-mean, mode and each
#let gw = bb.from-cols((g: ("a", "a", "b", "b", "c"), p: (10, 20, 5.5, none, 1), u: (1, 3, 2, 9, 0), s: ("x", "y", "y", "y", "z")))
#let r = bb.group-by(gw, "g", wm: bb.weighted-mean("p", "u"), m: bb.mode("s"), ..bb.each(("p", "u"), bb.sum), ..bb.each(("p", "u"), bb.max, suffix: "-max"))
#assert.eq(bb.col(r, "wm"), (17.5, 5.5, none))
#assert.eq(bb.col(r, "m"), ("x", "y", "z"))
#assert.eq(bb.names(r), ("g", "wm", "m", "p", "u", "p-max", "u-max"))
#assert.eq(bb.col(bb.group-by(bb.from-cols((v: (3, 1, 3, 1, 2))), m: bb.mode("v")), "m"), (1,))
#assert.eq(bb.col(bb.group-by(bb.from-cols((v: (none,))), m: bb.mode("v")), "m"), (none,))
#assert.eq(bb.schema(bb.group-by(bb.head(gw, 0), "g", wm: bb.weighted-mean("p", "u"))).wm, float)
#assert(catch(() => bb.group-by(gw, w: bb.weighted-mean("p", "s"))).contains("but \"s\" has type str"))
#assert(catch(() => bb.group-by(gw, w: bb.weighted-mean("p", "nope"))).contains("no column named \"nope\""))
#assert(catch(() => bb.weighted-mean("p")).contains("expected a column name and a column of weights, e.g. weighted-mean(\"x\", \"w\")"))
// in mutate (per group), rolling and table totals
#assert.eq(bb.col(bb.mutate(gw, w: bb.weighted-mean("p", "u"), by: "g"), "w"), (17.5, 17.5, 5.5, 5.5, none))
#assert.eq(bb.col(bb.mutate(gw, w: bb.rolling(bb.weighted-mean("p", "u"), 2)), "w"), (none, 17.5, 14.2, 5.5, none))
#assert(repr(bb.table(gw, totals: (p: bb.weighted-mean("p", "u")))).contains("[13.5]"))

// se, iqr, skew, kurtosis, confidence intervals, cagr (scipy.stats / numpy)
#let sx = bb.from-cols((x: (2.1, 3.4, 1.9, 5.6, 4.4, 3.3, 7.8, 2.2, 3.9, 4.1, none)))
#let close(a, b) = assert(calc.abs(a - b) < 1e-12, message: repr((a, b)))
#let st = bb.rows(bb.group-by(sx, se: bb.se("x"), iqr: bb.iqr("x"), sk: bb.skew("x"), ku: bb.kurtosis("x"),
  lo: bb.ci-low("x"), hi: bb.ci-high("x"), hi90: bb.ci-high("x", level: 0.9), cg: bb.cagr("x"))).first()
#close(st.se, 0.5688292069388373)
#close(st.iqr, 1.85)
#close(st.sk, 1.1430330957880075)
#close(st.ku, 1.505943494186126)
#close(st.lo, 2.5832189351144867)
#close(st.hi, 5.1567810648855135)
#close(st.hi90, 4.912728175712173)
#close(st.cg, 0.07717174079267064)
#let few = bb.rows(bb.group-by(bb.from-cols((x: (1, 2, 2))), se: bb.se("x"), sk: bb.skew("x"), ku: bb.kurtosis("x"), lo: bb.ci-low("x"))).first()
#assert.eq(few.ku, none)
#assert(few.sk < 0)
#let flat = bb.rows(bb.group-by(bb.from-cols((x: (3, 3, 3, 3))), sk: bb.skew("x"), ku: bb.kurtosis("x"), lo: bb.ci-low("x"))).first()
#assert.eq((flat.sk, flat.ku, flat.lo), (0.0, 0.0, 3.0))
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (1,))), se: bb.se("x")), "se"), (none,))
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (0, 5, 10))), c: bb.cagr("x")), "c"), (none,))
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (4, none, 1))), c: bb.cagr("x")), "c"), (-0.5,))
#assert(catch(() => bb.ci-low("x", level: 95)).contains("level must be"))
// review fixes: infinities and equal floats
#assert.eq(bb.col(bb.group-by(bb.from-cols((x: (1.0, 2.0, float.inf, 3.0))), s: bb.skew("x"), k: bb.kurtosis("x")), "s"), (none,))
#let eq = bb.rows(bb.group-by(bb.from-cols((x: (0.3,) * 10)), s: bb.skew("x"), k: bb.kurtosis("x"))).first()
#assert.eq((eq.s, eq.k), (0.0, 0.0))
#assert.eq(bb.rows(bb.group-by(bb.from-cols((x: (float.inf,) * 4)), s: bb.skew("x"), k: bb.kurtosis("x"))).first(), (s: none, k: none))
