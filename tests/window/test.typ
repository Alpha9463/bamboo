#import "/src/lib.typ" as bb

#let t = bb.from-cols((
  g: ("a", "b", "a", "b", "a", "a"),
  x: (1, 5, none, 2, 4, 4),
  y: (1.5, none, 2.5, 0.0, -1.0, 3.0),
))
#let c(t, name) = bb.col(t, name)

// cumsum: missing values give none and the total carries on; by: restarts per group
#assert.eq(c(bb.mutate(t, s: bb.cumsum("x")), "s"), (1, 6, none, 8, 12, 16))
#assert.eq(c(bb.mutate(t, s: bb.cumsum("x"), by: "g"), "s"), (1, 5, none, 7, 5, 9))
#assert.eq(bb.schema(bb.mutate(t, s: bb.cumsum("y"))).s, float)
#assert.eq(c(bb.mutate(bb.from-cols((v: (-0.0,))), s: bb.cumsum("v")), "s"), (-0.0,))
#assert(catch(() => bb.mutate(bb.from-cols((v: (9223372036854775807, 1))), s: bb.cumsum("v"))).contains("too large for an integer"))

// lag, lead, diff and pct-change, also within groups
#assert.eq(c(bb.mutate(t, p: bb.lag("x")), "p"), (none, 1, 5, none, 2, 4))
#assert.eq(c(bb.mutate(t, p: bb.lag("x", 2)), "p"), (none, none, 1, 5, none, 2))
#assert.eq(c(bb.mutate(t, p: bb.lag("x", 9)), "p"), (none,) * 6)
#assert.eq(c(bb.mutate(t, p: bb.lead("x")), "p"), (5, none, 2, 4, 4, none))
#assert.eq(c(bb.mutate(t, p: bb.lag("x"), by: "g"), "p"), (none, none, 1, 5, none, 4))
#assert.eq(c(bb.mutate(t, p: bb.lead("x"), by: "g"), "p"), (none, 2, 4, none, 4, none))
#assert.eq(c(bb.mutate(t, d: bb.diff("x")), "d"), (none, 4, none, none, 2, 0))
#assert.eq(c(bb.mutate(t, d: bb.diff("x"), by: "g"), "d"), (none, none, none, -3, none, 0))
#assert.eq(c(bb.mutate(t, d: bb.pct-change("x")), "d"), (none, 4.0, none, none, 1.0, 0.0))
#assert.eq(c(bb.mutate(t, d: bb.pct-change("y")), "d"), (none, none, none, -1.0, none, -4.0)) // from 0.0: none
#assert.eq(c(bb.mutate(bb.from-cols((v: (float.inf, float.inf))), d: bb.diff("v")), "d"), (none, none))
#assert(catch(() => bb.mutate(bb.from-cols((v: (-9223372036854775807, 5))), d: bb.diff("v"))).contains("too large for an integer"))
#assert(catch(() => bb.lag("x", 0)).contains("positive integer"))
#assert(catch(() => bb.lag("x", 1, 2)).contains("optionally a row count"))

// rank: ties by method, missing values stay missing, descending, within groups
#let r(..args) = c(bb.mutate(t, r: bb.rank("x", ..args)), "r")
#assert.eq(r(), (1.0, 5.0, none, 2.0, 3.5, 3.5))
#assert.eq(r(method: "min"), (1, 5, none, 2, 3, 3))
#assert.eq(r(method: "max"), (1, 5, none, 2, 4, 4))
#assert.eq(r(method: "dense"), (1, 4, none, 2, 3, 3))
#assert.eq(r(method: "first"), (1, 5, none, 2, 3, 4))
#assert.eq(r(desc: true, method: "first"), (5, 1, none, 4, 2, 3))
#assert.eq(r(desc: true, method: "min"), (5, 1, none, 4, 2, 2))
#assert.eq(c(bb.mutate(t, r: bb.rank("x", method: "min"), by: "g"), "r"), (1, 2, none, 1, 2, 2))
#assert.eq(c(bb.mutate(t, r: bb.rank("g", method: "dense")), "r"), (1, 2, 1, 2, 1, 1)) // text ranks too
#assert(catch(() => bb.rank("x", method: "mean")).contains("method must be"))

// rolling: any aggregation over the last n rows; the first n − 1 rows get none
#assert.eq(c(bb.mutate(t, m: bb.rolling(bb.mean("x"), 2)), "m"), (none, 3.0, 5.0, 2.0, 3.0, 4.0))
#assert.eq(c(bb.mutate(t, m: bb.rolling(bb.sum("x"), 3), by: "g"), "m"), (none, none, none, none, 5, 8))
#assert.eq(c(bb.mutate(t, m: bb.rolling(bb.max("g"), 2)), "m"), (none, "b", "b", "b", "b", "a"))
#assert(catch(() => bb.rolling(bb.count(), 2)).contains("must name a column"))
#assert(catch(() => bb.rolling("x", 2)).contains("expected an aggregation"))
#assert(catch(() => bb.mutate(t, m: bb.rolling(bb.mean("g"), 2))).contains("mean(\"g\") needs a column of type int or float"))

// aggregations give their value on every row, per group with by:
#let s = bb.mutate(t, total: bb.sum("x"), n: bb.count(), gt: bb.sum("x"), by: "g")
#assert.eq(c(s, "total"), (9, 7, 9, 7, 9, 9))
#assert.eq(c(s, "n"), (4, 2, 4, 2, 4, 4))
#assert.eq(c(bb.mutate(t, total: bb.sum("x")), "total"), (16,) * 6)
#assert.eq(c(bb.mutate(bb.mutate(t, total: bb.sum("x"), by: "g"), share: "x / total"), "share").at(0), 1 / 9)
#assert.eq(bb.schema(bb.mutate(bb.from-cols((v: (none, none), g: (1, 2))), s: bb.sum("v"), m: bb.mean("v"), by: "g")), (v: str, g: int, s: int, m: float)) // as group-by: sum of nothing is 0
#assert.eq(bb.schema(bb.mutate(bb.from-cols((v: (1.5, none), g: (1, 2))), s: bb.sum("v"), by: "g")).s, float)
#assert.eq(c(bb.mutate(bb.from-cols((v: (1.5, none), g: (1, 2))), s: bb.sum("v"), by: "g"), "s"), (1.5, 0.0))
#assert.eq(bb.schema(bb.mutate(bb.from-cols((v: (none, none))), s: bb.cumsum("v"), r: bb.rank("v"))), (v: str, s: str, r: float))
#assert.eq(bb.schema(bb.mutate(bb.head(bb.from-cols((v: (1.5,))), 0), s: bb.cumsum("v"))).s, float)

// fill-forward and fill-backward, also within groups
#assert.eq(c(bb.mutate(t, f: bb.fill-forward("x")), "f"), (1, 5, 5, 2, 4, 4))
#assert.eq(c(bb.mutate(t, f: bb.fill-backward("y")), "f"), (1.5, 2.5, 2.5, 0.0, -1.0, 3.0))
#assert.eq(c(bb.mutate(t, f: bb.fill-forward("y"), by: "g"), "f"), (1.5, none, 2.5, 0.0, -1.0, 3.0))
#assert.eq(c(bb.mutate(t, x: bb.fill-backward("x"), by: "g"), "x"), (1, 5, 4, 2, 4, 4))

// cut: bins include their start, the last also its end; outside values give none
#assert.eq(c(bb.mutate(t, b: bb.cut("x", (1, 2, 4))), "b"), ("[1, 2)", none, none, "[2, 4]", "[2, 4]", "[2, 4]"))
#assert.eq(c(bb.mutate(t, b: bb.cut("y", (-float.inf, 0, float.inf), labels: ("neg", "pos"))), "b"), ("pos", none, "pos", "pos", "neg", "pos"))
#assert.eq(c(bb.mutate(t, b: bb.cut("y", (0, 2.5, float.inf))), "b"), ("[0, 2.5)", none, "[2.5, ∞]", "[0, 2.5)", none, "[2.5, ∞]"))
#assert.eq(c(bb.mutate(t, b: bb.cut("x", (0, 3, 6), labels: (1, 2))), "b"), (1, 2, none, 1, 2, 2))
#assert(catch(() => bb.cut("x", (1, 1, 2))).contains("strictly increasing"))
#assert(catch(() => bb.cut("x", (1, 2), labels: ("a", "b", "c"))).contains("one label per bin"))
#assert(catch(() => bb.mutate(t, b: bb.cut("g", (1, 2)))).contains("needs a column of type int or float"))

// by: as a pipe step, with several keys, and its errors
#assert.eq(bb.pipe(t, bb.mutate(s: bb.cumsum("x"), by: "g")), bb.mutate(t, s: bb.cumsum("x"), by: "g"))
#assert.eq(c(bb.mutate(t, n: bb.count(), by: ("g", "x")), "n"), (1, 1, 1, 1, 2, 2))
#assert(catch(() => bb.mutate(t, s: bb.cumsum("x"), by: "nope")).contains("no column named \"nope\""))
#assert(catch(() => bb.mutate(t, s: bb.cumsum("x"), by: 1)).contains("by must name"))
#assert(catch(() => bb.mutate(t, s: bb.cumsum("nope"))).contains("no column named \"nope\""))
#assert(catch(() => bb.mutate(t, s: 5)).contains("a column operation"))
#assert.eq(bb.mutate(t, s: bb.cumsum("x"), by: "g").n, 6)
#assert.eq(bb.nrow(bb.mutate(bb.head(t, 0), s: bb.lag("x"), r: bb.rank("x"), by: "g")), 0)

// review fixes: cancelling infinities, the by: name, by: without column operations, ops in group-by
#assert.eq(c(bb.mutate(bb.from-cols((v: (float.inf, -float.inf, 1.0))), s: bb.cumsum("v")), "s"), (float.inf, none, none))
#assert(catch(() => bb.mutate(t, by: "x * 2")).contains("use rename afterwards"))
#assert(catch(() => bb.mutate(t, y: "x * 2", by: "g")).contains("by: only groups"))
#assert(catch(() => bb.group-by(t, "g", s: bb.cumsum("x"))).contains("cumsum is a column operation"))
#assert.eq(c(bb.mutate(bb.from-cols((v: (1, none, none, 4))), s: bb.rolling(bb.sum("v"), 2)), "s"), (none, 1, 0, 4))
#assert(catch(() => bb.cut("x", (1, 2), labels: ("a", "b"))).contains("one label per bin (1)"))
#assert(catch(() => bb.group-by(t, "g", m: bb.rolling(bb.mean("x"), 2))).contains("rolling is a column operation"))
#assert(catch(() => bb.mutate(t, by: "g")).contains("use rename afterwards"))
#assert(catch(() => bb.mutate(t, by: r => 1)).contains("use rename afterwards"))

// running min, max and product; row numbers
#let w2 = bb.from-cols((g: ("a", "b", "a", "a", "b"), x: (3, 5, none, 1, 2), f: (2.0, 0.5, 4.0, none, 2.0)))
#assert.eq(bb.col(bb.mutate(w2, m: bb.cummin("x")), "m"), (3, 3, none, 1, 1))
#assert.eq(bb.col(bb.mutate(w2, m: bb.cummax("x"), by: "g"), "m"), (3, 5, none, 3, 5))
#assert.eq(bb.col(bb.mutate(w2, p: bb.cumprod("f")), "p"), (2.0, 1.0, 4.0, none, 8.0))
#assert.eq(bb.col(bb.mutate(w2, p: bb.cumprod("x")), "p"), (3, 15, none, 15, 30))
#assert.eq(bb.col(bb.mutate(w2, n: bb.row-number(), by: "g"), "n"), (1, 1, 2, 3, 2))
#assert.eq(bb.col(bb.mutate(w2, n: bb.row-number()), "n"), (1, 2, 3, 4, 5))
#assert.eq(bb.schema(bb.mutate(bb.head(w2, 0), n: bb.row-number())).n, int)
#assert(catch(() => bb.mutate(bb.from-cols((x: (3037000500, 3037000500))), p: bb.cumprod("x"))).contains("too large for an integer"))
#assert(catch(() => bb.row-number("x")).contains("expected no arguments"))
#assert(catch(() => bb.cummin("x", 2)).contains("expected a column name, e.g. cummin(\"x\")"))

// interpolate
#let gaps = bb.from-cols((x: (none, 1, none, none, 4, none), g: ("a", "a", "a", "b", "b", "b")))
#assert.eq(bb.col(bb.mutate(gaps, y: bb.interpolate("x")), "y"), (none, 1.0, 2.0, 3.0, 4.0, none))
#assert.eq(bb.col(bb.mutate(gaps, y: bb.interpolate("x"), by: "g"), "y"), (none, 1.0, none, none, 4.0, none))
#assert.eq(bb.col(bb.mutate(bb.from-cols((x: (float.inf, none, 1.0))), y: bb.interpolate("x")), "y"), (float.inf, none, 1.0))

// qcut: pandas' qcut(x, 4, labels=False) + 1 (quartiles 2.5, 5 and 7.5)
#let qs = bb.from-cols((x: (7, 1, 3, 9, 5, 2, 8, none)))
#assert.eq(bb.col(bb.mutate(qs, q: bb.qcut("x", 4)), "q"), (3, 1, 2, 4, 2, 1, 4, none))
#assert.eq(bb.col(bb.mutate(qs, q: bb.qcut("x", (0, 0.5, 1), labels: ("low", "high"))), "q"), ("high", "low", "low", "high", "low", "low", "high", none))
#assert.eq(bb.levels(bb.mutate(qs, q: bb.qcut("x", 2, labels: ("low", "high")))).q, ("low", "high"))
#assert.eq(bb.col(bb.mutate(qs, q: bb.qcut("x", (0.25, 0.75))), "q"), (1, none, 1, none, 1, none, none, none))
#assert(catch(() => bb.mutate(bb.from-cols((x: (1, 1, 1, 2))), q: bb.qcut("x", 4))).contains("too many equal values"))
#assert(catch(() => bb.qcut("x", 0)).contains("positive integer"))
#assert(catch(() => bb.qcut("x", (0.5, 0.2))).contains("strictly increasing"))
#assert(catch(() => bb.qcut("x", 2, labels: ("a",))).contains("one label per bin"))

// clip
#assert.eq(bb.col(bb.mutate(qs, c: bb.clip("x", lower: 2, upper: 8)), "c"), (7, 2, 3, 8, 5, 2, 8, none))
#assert.eq(bb.col(bb.mutate(qs, c: bb.clip("x", upper: 5)), "c"), (5, 1, 3, 5, 5, 2, 5, none))
#assert(catch(() => bb.clip("x")).contains("give lower, upper or both"))
#assert(catch(() => bb.clip("x", lower: 3, upper: 1)).contains("must not be above"))

// ewm: pandas' ewm(...).mean() (adjust=True)
#let ew = bb.col(bb.mutate(bb.from-cols((x: (1, 2, none, 4))), e: bb.ewm("x", span: 3)), "e")
#for (a, b) in ew.zip((1.0, 1.6666666666666667, none, 4.625 / 1.375)) {
  assert(if b == none { a == none } else { calc.abs(a - b) < 1e-12 }, message: repr(ew))
}
#assert.eq(bb.col(bb.mutate(bb.from-cols((x: (2, 4))), e: bb.ewm("x", alpha: 1)), "e"), (2.0, 4.0))
#assert(catch(() => bb.ewm("x")).contains("give span or alpha"))
#assert(catch(() => bb.ewm("x", alpha: 0)).contains("alpha must be"))
#assert(catch(() => bb.ewm("x", span: 0.5)).contains("span must be"))

// period
#let dts = bb.from-cols((d: (
  datetime(year: 2025, month: 3, day: 4), datetime(year: 2024, month: 12, day: 30),
  datetime(year: 2021, month: 1, day: 3, hour: 10, minute: 0, second: 0), none,
)))
#let per(u) = bb.col(bb.mutate(dts, p: bb.period("d", u)), "p")
#assert.eq(per("year"), ("2025", "2024", "2021", none))
#assert.eq(per("quarter"), ("2025-Q1", "2024-Q4", "2021-Q1", none))
#assert.eq(per("month"), ("2025-03", "2024-12", "2021-01", none))
#assert.eq(per("week"), ("2025-W10", "2025-W01", "2020-W53", none))
#assert.eq(per("day"), ("2025-03-04", "2024-12-30", "2021-01-03", none))
#assert(catch(() => bb.period("d", "decade")).contains("the unit must be"))
#assert(catch(() => bb.mutate(bb.from-cols((d: (1,))), p: bb.period("d", "year"))).contains("needs a column of type datetime"))
#assert(catch(() => bb.mutate(bb.from-cols((d: (datetime(hour: 1, minute: 0, second: 0),))), p: bb.period("d", "year"))).contains("times of day"))

// each, in mutate too
#assert.eq(bb.names(bb.mutate(w2, ..bb.each(("x", "f"), bb.cumsum, suffix: "-total"))), ("g", "x", "f", "x-total", "f-total"))
#assert.eq(bb.each("x", bb.sum).keys(), ("x",))
#assert(catch(() => bb.each(("x", "x"), bb.sum)).contains("listed twice"))
#assert(catch(() => bb.each(("x",), x => x)).contains("must give an aggregation"))
#assert(catch(() => bb.each(("x",))).contains("expected an array of column names"))

// review fixes: column names are checked; cumprod overflow is exact; clip keeps ints
#assert(catch(() => bb.cumsum(("a", "b"))).contains("must be a string"))
#assert(catch(() => bb.cumsum(none)).contains("must be a string"))
#assert(catch(() => bb.mean(("a", "b"))).contains("must be a string"))
#assert(catch(() => bb.agg(("a", "b"), vs => 0)).contains("must be a string"))
#assert(catch(() => bb.each(("x",), c => bb.mean((c, c)))).contains("must be a string"))
#assert.eq(bb.col(bb.mutate(bb.from-cols((x: (-3037000499, 3037000499))), p: bb.cumprod("x")), "p"), (-3037000499, -9223372030926249001))
#assert.eq(bb.col(bb.mutate(bb.from-cols((x: (-4611686018427387904, 2))), p: bb.cumprod("x")), "p"), (-4611686018427387904, -9223372036854775807 - 1))
#assert(catch(() => bb.mutate(bb.from-cols((x: (4611686018427387904, 2))), p: bb.cumprod("x"))).contains("too large"))
#assert(catch(() => bb.mutate(bb.from-cols((x: (-9223372036854775807 - 1, -1))), p: bb.cumprod("x"))).contains("too large"))
#assert.eq(bb.col(bb.mutate(bb.from-cols((x: (5, 1))), p: bb.cumprod("x")), "p"), (5, 5))
#assert.eq(bb.col(bb.mutate(bb.from-cols((n: (1, 2, 3))), c: bb.clip("n", upper: 2.0)), "c"), (1, 2, 2))
#assert.eq(bb.col(bb.mutate(bb.from-cols((n: (1, 2, 3))), c: bb.clip("n", upper: 2.5)), "c"), (1.0, 2.0, 2.5))
#assert(catch(() => bb.mutate(bb.from-cols((g: ("a", "b", "b"), x: (1, 2, 3))), q: bb.qcut("x", 2), by: "g")).contains("in one of the groups"))
#assert.eq(bb.col(bb.mutate(bb.from-cols((x: (1, -9223372036854775807 - 1))), p: bb.cumprod("x")), "p"), (1, -9223372036854775807 - 1))
#assert(catch(() => bb.mutate(bb.from-cols((x: (-1, -9223372036854775807 - 1))), p: bb.cumprod("x"))).contains("too large"))

// row-wise sums and means
#let rw = bb.from-cols((a: (1, none, 3, none), b: (2, 5, none, none), c: (0.5, 1, 1, none)))
#assert.eq(bb.col(bb.mutate(rw, s: bb.row-sum("a", "b")), "s"), (3, 5, 3, 0))
#assert.eq(bb.col(bb.mutate(rw, s: bb.row-sum("a", "b", "c")), "s"), (3.5, 6.0, 4.0, 0))
#assert.eq(bb.col(bb.mutate(rw, m: bb.row-mean(..("a", "b"))), "m"), (1.5, 5.0, 3.0, none))
#assert.eq(bb.col(bb.mutate(bb.from-cols((a: (float.inf,), b: (-float.inf,))), s: bb.row-sum("a", "b")), "s"), (none,))
#assert(catch(() => bb.row-sum()).contains("expected column names"))
#assert(catch(() => bb.row-sum(("a", "b"))).contains("expected column names"))
#assert(catch(() => bb.row-mean("a", "a")).contains("listed twice"))
#assert(catch(() => bb.mutate(bb.from-cols((a: (9223372036854775807,), b: (1,))), s: bb.row-sum("a", "b"))).contains("too large"))
#assert(catch(() => bb.mutate(bb.from-cols((a: (1,), s: ("x",))), m: bb.row-sum("a", "s"))).contains("has type str"))

// share, zscore, rescale, rebase
#let sh = bb.from-cols((g: ("a", "a", "b", "b", "b"), x: (1, 3, 2, none, 2)))
#assert.eq(bb.col(bb.mutate(sh, s: bb.share("x")), "s"), (0.125, 0.375, 0.25, none, 0.25))
#assert.eq(bb.col(bb.mutate(sh, s: bb.share("x"), by: "g"), "s"), (0.25, 0.75, 0.5, none, 0.5))
#assert.eq(bb.col(bb.mutate(bb.from-cols((x: (0, 0))), s: bb.share("x")), "s"), (none, none))
// pandas: (x - x.mean()) / x.std()
#let zs = bb.col(bb.mutate(sh, z: bb.zscore("x")), "z")
#for (a, b) in zs.zip((-1.224744871391589, 1.224744871391589, 0.0, none, 0.0)) { assert(if b == none { a == none } else { calc.abs(a - b) < 1e-12 }, message: repr(zs)) }
#assert.eq(bb.col(bb.mutate(sh, z: bb.zscore("x"), by: "g"), "z"), (-0.7071067811865475, 0.7071067811865475, none, none, none))
#assert.eq(bb.col(bb.mutate(sh, r: bb.rescale("x")), "r"), (0.0, 1.0, 0.5, none, 0.5))
#assert.eq(bb.col(bb.mutate(sh, r: bb.rescale("x"), by: "g"), "r"), (0.0, 1.0, none, none, none))
#assert.eq(bb.col(bb.mutate(sh, i: bb.rebase("x"), by: "g"), "i"), (100.0, 300.0, 100.0, none, 100.0))
#assert.eq(bb.col(bb.mutate(bb.from-cols((x: (none, 4, 5))), i: bb.rebase("x", base: 1)), "i"), (none, 1.0, 1.25))
#assert.eq(bb.col(bb.mutate(bb.from-cols((x: (0, 5))), i: bb.rebase("x")), "i"), (none, none))
#assert(catch(() => bb.rebase("x", base: "a")).contains("base must be a number"))
// review fixes: equal floats, column order and types in row-sum
#assert.eq(bb.col(bb.mutate(bb.from-cols((x: (0.1, 0.1, 0.1))), z: bb.zscore("x")), "z"), (none, none, none))
#let ro = bb.from-cols((a: (9223372036854775807,), b: (1.0,), c: (1,)))
#assert.eq(bb.col(bb.mutate(ro, s: bb.row-sum("a", "c", "b")), "s"), bb.col(bb.mutate(ro, s: bb.row-sum("a", "b", "c")), "s"))
#assert.eq(bb.schema(bb.mutate(bb.head(ro, 0), s: bb.row-sum("a", "b"))).s, float)
#assert.eq(bb.schema(bb.mutate(bb.head(ro, 0), s: bb.row-sum("a", "c"))).s, int)
#assert.eq(bb.schema(bb.mutate(bb.from-cols((a: (1, none), b: (2.5, none))), s: bb.row-sum("a", "b"))).s, float)
