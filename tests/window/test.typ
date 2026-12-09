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
