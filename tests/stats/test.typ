#import "/src/lib.typ" as bb

#let close(a, b, tol: 1e-9) = assert(calc.abs(a - b) <= tol * calc.max(1, calc.abs(b)), message: repr(a) + " != " + repr(b))
#let t = bb.from-cols((
  x: (1, 2, 3, 4, 5, 6),
  x2: (2, 1, 4, 3, 6, 5),
  y: (2.1, 3.9, 6.2, 7.8, 10.1, 12.2),
  g: ("a", "a", "b", "b", "b", none),
))

// describe: one row per column; number statistics match NumPy (ddof 1, linear quantiles).
#let d = bb.describe(t)
#assert.eq(bb.col(d, "column"), ("x", "x2", "y", "g"))
#assert.eq(bb.col(d, "type"), ("int", "int", "float", "str"))
#assert.eq(bb.col(d, "missing"), (0, 0, 0, 1))
#assert.eq(bb.col(d, "unique"), (6, 6, 6, 2))
#let dy = bb.rows(d).at(2)
#close(dy.mean, 7.05)
#close(dy.sd, 3.782459517298235)
#close(dy.q1, 4.475)
#close(dy.median, 7.0)
#close(dy.q3, 9.525)
#assert.eq((dy.min, dy.max), (2.1, 12.2))
#assert.eq(bb.rows(d).at(3).mean, none)
#assert.eq(bb.nrow(bb.describe(t, "y")), 1)
#assert.eq(bb.pipe(t, bb.describe("x")).n, bb.describe(t, "x").n)
#assert.eq(bb.schema(bb.describe(bb.from-cols((s: ("a",))))).mean, float)

// corr matches NumPy; pairs use complete rows; constant columns give none.
#let c = bb.corr(t)
#assert.eq(bb.names(c), ("column", "x", "x2", "y"))
#close(bb.col(c, "x").at(1), 0.8285714285714287)
#close(bb.col(c, "y").at(0), 0.9991049324808178)
#close(bb.col(c, "y").at(1), 0.8436572060693752)
#assert.eq(bb.col(c, "x").at(0), 1.0)
#let cm = bb.corr(bb.from-cols((a: (1, 2, none, 4), b: (2, 4, 5, 8), k: (1, 1, 1, 1))))
#close(bb.col(cm, "a").at(1), 1.0)
#assert.eq(bb.col(cm, "k"), (none, none, none))
#assert(catch(() => bb.corr(t, "g")).contains("bamboo.corr: column \"g\" has type str"))

// ols matches NumPy's least squares.
#let fit = bb.ols(t, "y", "x", "x2")
#close(fit.coef.intercept, -0.08124999999999931)
#close(fit.coef.x, 1.9354166666666668)
#close(fit.coef.x2, 0.10208333333333379)
#let se = bb.col(fit.summary, "std-error")
#close(se.at(0), 0.1483659062238678)
#close(se.at(1), 0.06560570704059425)
#close(fit.r2, 0.999009808718343)
#close(fit.adj-r2, 0.9983496811972383)
#close(fit.sigma, 0.15365907428821446)
#assert.eq(fit.n, 6)
#assert.eq(bb.names(fit.summary), ("term", "estimate", "std-error", "t-value", "p-value", "ci-low", "ci-high"))
// p-values match SciPy's Student t (two-sided, n − k degrees of freedom)
#let pv = bb.col(fit.summary, "p-value")
#close(pv.at(0), 0.6220571358452299)
#close(pv.at(1), 8.554184543127032e-05)
#close(pv.at(2), 0.21756080173416917)

// cov matches NumPy (ddof 1); pairs use complete rows
#let cv = bb.cov(t)
#assert.eq(bb.names(cv), ("column", "x", "x2", "y"))
#close(bb.col(cv, "x").at(0), 3.5)
#close(bb.col(cv, "x").at(2), 7.069999999999999)
#close(bb.col(cv, "y").at(2), 14.307)
#close(bb.col(cv, "x2").at(1), 3.5)
#let cm2 = bb.cov(bb.from-cols((a: (1, 2, none, 4), b: (2, 4, 5, 8), k: (1, 1, 1, 1))))
#close(bb.col(cm2, "b").at(0), 4.666666666666666)
#assert.eq(bb.col(cm2, "k"), (0.0, 0.0, 0.0))
#assert(catch(() => bb.cov(t, "g")).contains("bamboo.cov: column \"g\" has type str"))
#assert(catch(() => bb.cov(bb.from-cols((a: (1e200, -1e200), b: (1e200, -1e200))))).contains("too large"))
#assert.eq(bb.pipe(t, bb.cov("x", "y")), bb.cov(t, "x", "y"))
// Rows with a missing value are left out; no intercept fits through the origin.
#let fm = bb.ols(bb.from-cols((y: (2, 4, none, 8.5), x: (1, 2, 3, 4))), "y", "x", intercept: false)
#assert.eq((fm.n, fm.coef.keys()), (3, ("x",)))
// Predictors on very different scales are not mistaken for collinear ones.
#let tiny = bb.from-cols((y: (1.0, 2.1, 2.9, 4.2), x: (1e-6, 2e-6, 3e-6, 4e-6)))
#close(bb.ols(tiny, "y", "x").coef.x, 1.04e6, tol: 1e-6)
#assert(catch(() => bb.ols(bb.mutate(t, z: r => r.x * 2), "y", "x", "z")).contains("collinear"))
#assert(catch(() => bb.ols(bb.head(t, 2), "y", "x", "x2")).contains("more complete rows (2) than terms (3)"))
#assert(catch(() => bb.ols(t, "y", "y")).contains("listed twice"))

// hist: equal-width bins over the range, or explicit edges; the last bin includes its end.
#let h = bb.hist(t, "x", bins: 5)
#assert.eq(bb.col(h, "count"), (1, 1, 1, 1, 2))
#assert.eq(bb.col(h, "start").first(), 1.0)
#assert.eq(bb.col(h, "end").last(), 6.0)
#let he = bb.hist(t, "y", bins: (0, 5, 10, 15))
#assert.eq(bb.col(he, "count"), (2, 2, 2))
#assert.eq(bb.col(bb.hist(t, "x", bins: (2, 4)), "count"), (3,)) // outside values not counted
#let hc = bb.hist(bb.from-cols((v: (3, 3))), "v", bins: 4) // a constant column spans value ± 0.5
#assert.eq((bb.col(hc, "count"), bb.col(hc, "start").first(), bb.col(hc, "end").last()), ((0, 0, 2, 0), 2.5, 3.5))
#assert.eq(bb.nrow(bb.hist(bb.from-cols((v: (none,))), "v")), 0)
#assert.eq(bb.pipe(t, bb.hist("x", bins: 2)).n, 2)
#assert(catch(() => bb.hist(t, "x", bins: (3, 1))).contains("strictly increasing"))

// box-stats: Lilaq's keys, type-7 quartiles, Tukey whiskers.
#let b = bb.box-stats(bb.from-cols((v: (1, 2, 3, 4, 100, none))), "v")
#assert.eq(b.keys().sorted(), ("mean", "median", "outliers", "q1", "q3", "whisker-high", "whisker-low"))
#assert.eq((b.q1, b.median, b.q3, b.whisker-low, b.whisker-high, b.outliers, b.mean), (2.0, 3.0, 4.0, 1.0, 4.0, (100.0,), 22.0))
#let bg = bb.box-stats(t, "y", by: "g")
#assert.eq(bg.keys(), ("a", "b")) // missing groups left out, labels sorted
#assert.eq(bg.b.median, 7.8)
#assert(catch(() => bb.box-stats(bb.from-cols((v: (none,))), "v")).contains("has no values"))

// Whiskers never end inside the box (matplotlib gives the same values).
#let bw = bb.box-stats(bb.from-cols((v: (0, 10, 10, 10))), "v")
#assert.eq((bw.q1, bw.whisker-low, bw.outliers), (7.5, 7.5, (0.0,)))
#assert.eq(bb.box-stats(bb.from-cols((v: (1, 1, 4, 25))), "v").whisker-high, 9.25)
#assert.eq(bb.box-stats(bb.from-cols((v: (0, 10))), "v", whisker: 0).whisker-low, 2.5)
// Group labels from bools and content; empty columns fail with or without `by`.
#assert.eq(bb.box-stats(bb.from-cols((v: (1, 2, 3, 4), g: (true, false, true, false))), "v", by: "g").keys(), ("false", "true"))
#assert.eq(bb.box-stats(bb.from-cols((v: (1, 2), g: ([*x*], [y]))), "v", by: "g").keys(), ("x", "y"))
#assert(catch(() => bb.box-stats(bb.from-cols((v: (none,), g: ("a",))), "v", by: "g")).contains("has no values"))
#assert(catch(() => bb.box-stats(t, "y", whisker: float.nan)).contains("whisker must be"))
// Infinities are rejected with a clear message.
#let inf = bb.from-cols((a: (1.0, float.inf, 2.0), b: (1.0, 2.0, 3.0)))
#for f in (() => bb.corr(inf), () => bb.ols(inf, "b", "a"), () => bb.hist(inf, "a"), () => bb.describe(inf), () => bb.box-stats(inf, "a")) {
  assert(catch(f).contains("contains float.inf; statistics need finite numbers"), message: catch(f))
}
#assert(catch(() => bb.hist(t, "x", bins: (0, float.nan))).contains("finite numbers"))
#assert.eq(bb.col(bb.hist(bb.from-cols((v: (1e308, -1e308))), "v", bins: 2), "count"), (1, 1))
// Name clashes and duplicates.
#assert(catch(() => bb.corr(bb.from-cols((column: (1, 2, 3), x: (2, 1, 3))))).contains("clashes with the label column"))
#assert(catch(() => bb.corr(t, "x", "x")).contains("listed twice"))
#assert(catch(() => bb.describe(t, "x", "x")).contains("listed twice"))
// Near-collinear but valid predictors still fit; fixed column types.
#let near = bb.from-cols((y: (1.0, 2.0, 2.5, 4.0, 5.5), x: (1, 2, 3, 4, 5), z: (1.00001, 2.0, 3.00002, 4.0, 5.00001)))
#assert.eq(bb.ols(near, "y", "x", "z").n, 5)
#let perfect = bb.ols(bb.from-cols((y: (1, 2, 3), x: (1, 2, 3))), "y", "x")
#assert.eq(bb.schema(perfect.summary).at("t-value"), float)
#assert.eq(bb.schema(bb.describe(bb.from-cols((:)))).count, int)
// describe on other types.
#let other = bb.describe(bb.from-cols((b: (true, false, true), d: (datetime(year: 2024, month: 1, day: 1), none, none), e: (none, none, none))))
#assert.eq(bb.col(other, "unique"), (2, 1, 0))
#assert.eq(bb.col(other, "mean"), (none, none, none))

// Constants are detected exactly, even when their mean doesn't round back (0.1, 0.7).
#let flat = bb.from-cols((x: (0.1, 0.1, 0.1), w: (0.7, 0.7, 0.7), y: (0, 1, 4), k: (0.1, 0.1, 0.1)))
#assert.eq(bb.col(bb.corr(flat, "x", "y"), "y").at(0), none)
#assert(catch(() => bb.ols(flat, "y", "x")).contains("predictor \"x\" is constant"))
#assert(catch(() => bb.ols(flat, "y", "w")).contains("is constant"))
#assert.eq(bb.ols(bb.from-cols((y: (0.1, 0.1, 0.1), x: (1, 2, 3))), "y", "x").r2, none)
#assert.eq(bb.ols(flat, "y", "x", intercept: false).n, 3) // without an intercept a constant predictor is fine
// A huge constant still gets bins of non-zero width.
#let hb = bb.hist(bb.from-cols((v: (1e17, 1e17))), "v", bins: 2)
#assert(bb.col(hb, "end").first() > bb.col(hb, "start").first())
#assert.eq(bb.col(hb, "count").sum(), 2)
#assert(catch(() => bb.hist(t, "x", bins: 3.0)).contains("bins must be a whole number of bins or an array of edges, found 3.0"))

// ols without an intercept matches NumPy (uncentred R²).
#let f0 = bb.ols(bb.from-cols((x: (1, 2, 3, 4, 5), y: (2.2, 3.9, 6.1, 8.3, 9.7))), "y", "x", intercept: false)
#close(f0.coef.x, 1.9999999999999996)
#close(bb.col(f0.summary, "std-error").first(), 0.0330289129537909)
#close(f0.r2, 0.9989102796948783)
#close(f0.adj-r2, 0.9986378496185979)
#close(f0.sigma, 0.24494897427831844)
#assert(catch(() => bb.ols(bb.from-cols((y: (1,), x: (2,))), "y", "x")).contains("needs more complete rows (1) than terms (2)"))
// Edges are computed as NumPy does, so values on an edge land in the same bin.
#assert.eq(bb.col(bb.hist(bb.from-cols((v: (0.0, 0.3, 1.0))), "v"), "count"), (1, 0, 1, 0, 0, 0, 0, 0, 0, 1))
#assert.eq(bb.col(bb.hist(bb.from-cols((v: (1e10, 1e10))), "v", bins: 1), "start"), (1e10 - 0.5,))
// Labels from empty content and smart quotes.
#assert.eq(bb.box-stats(bb.from-cols((v: (1, 2), g: ([], [it's]))), "v", by: "g").keys(), ("", "it's"))
// corr as a pipe step; huge values give a bamboo error.
#assert.eq(bb.pipe(t, bb.corr("x", "y")), bb.corr(t, "x", "y"))
#assert(catch(() => bb.corr(bb.from-cols((a: (1e200, 2e200, 3e200), b: (1, 2, 4))))).contains("bamboo.corr: values are too large"))
#assert(catch(() => bb.ols(bb.from-cols((y: (1, 2, 4), a: (1e200, 2e200, 3.5e200))), "y", "a")).contains("bamboo.ols: values are too large"))
#assert(catch(() => bb.ols(bb.from-cols((y: (1e160, 2e160, 4e160), a: (1, 2, 3.5))), "y", "a")).contains("bamboo.ols: values are too large"))
// Large but finite: the product of the sums of squares would overflow.
#assert(calc.abs(bb.col(bb.corr(bb.from-cols((a: (1e100, 2e100, 3e100), b: (2e100, 4e100, 6.5e100)))), "a").at(1) - 0.9979487157886734) < 1e-12)

// Audit fixes: labels use an ASCII minus; styled content is labelled by its text.
#let neg = bb.box-stats(bb.from-cols((x: (1, 2, 3), g: (-1, -1, 2))), "x", by: "g")
#assert.eq(neg.keys(), ("-1", "2"))
#assert.eq(bb.names(bb.pivot(bb.from-cols((k: (-1.5, 2), v: (1, 2))), columns: "k", value: bb.sum("v"))), ("-1.5", "2"))
#assert.eq(bb.names(bb.pivot(bb.from-cols((k: (text(red)[North], [South]), v: (1, 2))), columns: "k", value: bb.sum("v"))), ("North", "South"))
// describe counts 0.0 and -0.0 as one distinct value.
#assert.eq(bb.col(bb.describe(bb.from-cols((v: (0.0, -0.0, 1.0, none)))), "unique"), (2,))
// whisker: 0 works when the box's width overflows.
#assert.eq(bb.box-stats(bb.from-cols((v: (-1.7e308, -1.7e308, 1.7e308, 1.7e308))), "v", whisker: 0).outliers, ())
// whisker: ∞ reaches the extremes, also when the box has no width.
#let wi = bb.box-stats(bb.from-cols((v: (1.0, 2.0, 2.0, 2.0, 3.0))), "v", whisker: float.inf)
#assert.eq((wi.whisker-low, wi.whisker-high, wi.outliers), (1.0, 3.0, ()))
// hist of a constant at the float limit; whiskers from an overflowing box; NumPy-exact quartiles.
#assert.eq(bb.col(bb.hist(bb.from-cols((v: (1.7976931348623157e308,))), "v"), "count").sum(), 1)
#assert.eq(bb.box-stats(bb.from-cols((v: (-1.7e308, -1e308, -1e308, 1e308, 1e308, 1.7e308))), "v", whisker: 0.1).outliers, (-1.7e308, 1.7e308))
#assert.eq(bb.box-stats(bb.from-cols((v: (5.068906758901878, -3.2509183191328903))), "v", whisker: 0.5).outliers, ())
// Both float limits give finite edges; subnormal quartiles keep exact whisker bounds.
#for v in (1.7976931348623157e308, -1.7976931348623157e308) {
  let h = bb.hist(bb.from-cols((v: (v,))), "v")
  assert(bb.col(h, ("start", "end")).flatten().all(x => calc.abs(x) != float.inf))
  assert.eq(bb.col(h, "count").sum(), 1)
}
#assert.eq(bb.box-stats(bb.from-cols((v: (6.6646608447007e-310, -8.9611808335e-314))), "v", whisker: 0.5).outliers, ())
#assert.eq(bb.col(bb.cov(bb.from-cols((a: (1, none), b: (none, 2)))), "b"), (none, none))

// describe by group
#let dg = bb.from-cols((g: ("b", "a", "b", "a"), x: (1, 2, 3, 6), s: ("u", "v", "u", "w")))
#let d = bb.describe(dg, by: "g")
#assert.eq(bb.names(d).slice(0, 3), ("g", "column", "type"))
#assert.eq(bb.col(d, "g"), ("a", "a", "b", "b"))
#assert.eq(bb.col(d, "column"), ("x", "s", "x", "s"))
#assert.eq(bb.col(d, "mean"), (4.0, none, 2.0, none))
#assert.eq(bb.col(bb.describe(dg, "x", by: "g"), "unique"), (2, 2))
#assert.eq(bb.names(bb.describe(bb.head(dg, 0), by: "g")), bb.names(d))
#assert.eq(bb.nrow(bb.describe(bb.head(dg, 0), by: "g")), 0)
#assert(catch(() => bb.describe(dg, "g", by: "g")).contains("is a by column"))
#assert(catch(() => bb.describe(bb.rename(dg, mean: "g"), by: "mean")).contains("clashes with a statistic"))

// Spearman correlation (scipy.stats.spearmanr)
#let sc = bb.corr(bb.from-cols((x: (1, 2, 3, 4, 5, none), y: (1, 1, 2, 0, 3, 7), z: (1, 4, 9, 16, 25, 36))), method: "spearman")
#assert(calc.abs(bb.col(sc, "y").first() - 0.35909242322980395) < 1e-15)
#assert.eq(bb.col(sc, "z").first(), 1.0)
#assert(catch(() => bb.corr(dg, "x", method: "kendall")).contains("method must be"))

// t-test and chisq-test (scipy.stats)
#let tt = bb.from-cols((
  x: (2.1, 3.4, 1.9, 5.6, 4.4, 3.3, 7.8, 2.2, 3.9, 4.1),
  g: ("a", "b", "a", "b", "a", "b", "b", "a", "a", "b"),
  h: ("u", "u", "v", "v", "u", "v", "v", "v", "u", "u"),
  k: ("p", "q", "r", "p", "q", "r", "p", "q", "r", "p"),
))
#let near(a, b, tol: 1e-12) = assert(calc.abs(a - b) < tol, message: repr((a, b)))
#let one = bb.t-test(tt, "x", mu: 3)
#near(one.statistic, 1.5294573298757246)
#near(one.p-value, 0.16050534282821052)
#assert.eq(one.df, 9)
#near(one.ci-low, 2.5832189351144867)
#near(one.ci-high, 5.1567810648855135)
#let w = bb.t-test(tt, "x", by: "g")
#near(w.statistic, -1.9541206877615478)
#near(w.df, 6.632164017621733)
#near(w.p-value, 0.09390241014027435)
#near(w.ci-low, -4.3141908162151665)
#assert.eq(w.groups, ("a", "b"))
#let pooled = bb.t-test(tt, "x", by: "g", equal-var: true)
#near(pooled.p-value, 0.0864400238857763)
#near(pooled.ci-high, 0.34934069953512514)
#assert.eq(bb.t-test(bb.from-cols((x: (2, 2, 2))), "x", mu: 2).statistic, none)
#assert(catch(() => bb.t-test(tt, "x", by: "k")).contains("exactly two groups"))
#assert(catch(() => bb.t-test(tt, "g")).contains("a number column is needed"))
#assert(catch(() => bb.t-test(bb.from-cols((x: (1,))), "x")).contains("at least two values"))
#assert(catch(() => bb.t-test(tt, "x", level: 2)).contains("level must be"))
#let c1 = bb.chisq-test(tt, "g", "h")
#assert.eq((c1.statistic, c1.df, c1.p-value), (0.0, 1, 1.0))
#let c2 = bb.chisq-test(tt, "g", "h", correction: false)
#near(c2.statistic, 0.4)
#near(c2.p-value, 0.5270892568655381)
#let c3 = bb.chisq-test(tt, "g", "k")
#near(c3.statistic, 1.6666666666666667)
#near(c3.p-value, 0.4345982085070783)
#assert(catch(() => bb.chisq-test(tt, "g", "g")).contains("two different columns"))
#assert(catch(() => bb.chisq-test(bb.from-cols((a: ("x", "x"), b: ("y", "z"))), "a", "b")).contains("at least two different values"))
// review fixes: mu with by, and the group in errors (R: t.test(a, b, mu = 1))
#let wm = bb.t-test(tt, "x", by: "g", mu: 1)
#near(wm.statistic, (w.estimate - 1) / (w.estimate / w.statistic))
#near(wm.estimate, w.estimate)
#near(wm.ci-low, w.ci-low)
#assert(catch(() => bb.t-test(bb.from-cols((x: (1, 2, 3), g: ("a", "a", "b"))), "x", by: "g")).contains("\"x\" of group \"b\""))
// equal floats have no spread (their float mean is off by a rounding error)
#let flat = bb.t-test(bb.from-cols((x: (0.1, 0.1, 0.1))), "x", mu: 0.1)
#assert.eq((flat.statistic, flat.p-value, flat.ci-low, flat.ci-high), (none, none, flat.estimate, flat.estimate))
#assert.eq(bb.t-test(bb.from-cols((x: (0.1, 0.1, 0.1, 0.3, 0.3, 0.3), g: ("a", "a", "a", "b", "b", "b"))), "x", by: "g").statistic, none)
#assert.eq(bb.rows(bb.group-by(bb.from-cols((x: (0.1, 0.1, 0.1))), sd: bb.sd("x"), se: bb.se("x"))).first(), (sd: 0.0, se: 0.0))
#assert(catch(() => bb.t-test(bb.from-cols((x: (1.0, 2.0, float.inf))), "x")).contains("column \"x\" contains"))
#assert(calc.abs(bb.rows(bb.group-by(bb.from-cols((x: (1, 2, 4))), lo: bb.ci-low("x", level: 1e-17))).first().lo - 7 / 3) < 1e-12)

// anova and corr-test, against SciPy's f_oneway, pearsonr and spearmanr
#let av = bb.from-cols((x: (3.1, 4.2, 5.0, 2.2, 6.5, 7.1, 5.9, 4.4, 4.0, 5.2, 3.8, 4.9, 9.9), g: ("a",) * 4 + ("b",) * 3 + ("c",) * 5 + (none,)))
#let ar = bb.anova(av, "x", by: "g")
#near(ar.statistic, 9.915430378793586)
#near(ar.p-value, 0.005305570058642027)
#assert.eq((ar.df-between, ar.df-within, ar.groups), (2, 9, ("a", "b", "c")))
#assert(catch(() => bb.anova(bb.from-cols((x: (1, 2), g: ("a", "a"))), "x", by: "g")).contains("needs at least two groups"))
#assert(catch(() => bb.anova(bb.from-cols((x: (1, 2), g: ("a", "b"))), "x", by: "g")).contains("needs more values than groups"))
#assert(catch(() => bb.anova(av, "x")).contains("by must name the column"))
#let ct = bb.from-cols((x: (1, 2, 3, 4, 5, 6, 7, none), y: (2.0, 1.5, 3.9, 3.1, 6.2, 5.0, 7.7, 1.0), y2: (2, 2, 3, 4, 5, 5, 5, 1)))
#let cp = bb.corr-test(ct, "x", "y", level: 0.9)
#near(cp.estimate, 0.9060669990179455)
#near(cp.p-value, 0.004935004183757602)
#near(cp.ci-low, 0.593259509324328)
#near(cp.ci-high, 0.9811527864611086)
#assert.eq((cp.df, cp.n), (5, 7))
#let cs = bb.corr-test(ct, "x", "y", method: "spearman")
#near(cs.estimate, 0.8928571428571429)
#near(cs.p-value, 0.006807187408935391)
#assert("ci-low" not in cs)
#near(bb.corr-test(ct, "x", "y2", method: "spearman").p-value, 0.0008360075278773989)
#assert.eq(bb.corr-test(bb.from-cols((x: (1, 2, 3), y: (4, 4, 4))), "x", "y").p-value, none)
#assert.eq(bb.corr-test(bb.from-cols((x: (1, 2, 3, 4), y: (2, 4, 6, 8))), "x", "y").p-value, 0.0)
#assert(catch(() => bb.corr-test(bb.from-cols((x: (1, 2), y: (1, 3))), "x", "y")).contains("needs at least three rows"))
#let flat-groups = bb.anova(bb.from-cols((x: (1, 1, 2, 2), g: ("a", "a", "b", "b"))), "x", by: "g")
#assert.eq((flat-groups.statistic, flat-groups.p-value), (float.inf, 0.0))
#assert.eq(bb.anova(bb.from-cols((x: (1, 1, 1, 1), g: ("a", "a", "b", "b"))), "x", by: "g").statistic, none)
#assert(catch(() => bb.anova(bb.from-cols((x: (1e200, 2e200, 3e200, 5e200), g: ("a", "a", "b", "b"))), "x", by: "g")).contains("bamboo.anova: values are too large"))
#assert(catch(() => bb.corr-test(bb.from-cols((x: (1e200, 2e200, 3e200), y: (1, 2, 4))), "x", "y")).contains("bamboo.corr-test: values are too large"))

// text and boolean predictors: values from NumPy and SciPy with 0/1 columns
#let ca = bb.from-cols((
  y: (4.1, 5.0, 6.2, 7.9, 8.1, 3.0, 9.4, 6.6, 5.5, 7.0, 100, 100),
  x: (1, 2, 3, 4, 5, 1.5, 6, 2.5, 3.5, 4.5, none, 1),
  f: ("b", "a", "b", "c", "a", "c", "b", "c", "a", "b", "z", none), // "z" is only in a dropped row
  s: (true, false, true, true, false, false, true, false, true, false, true, true),
))
#let used = bb.head(ca, 10)
#let check(fit, coef, se, p, r2) = {
  assert.eq(bb.col(fit.summary, "term"), coef.keys())
  assert.eq(fit.coef.keys(), coef.keys())
  for (want, col) in ((coef.values(), "estimate"), (se, "std-error"), (p, "p-value")) {
    for (w, v) in want.zip(bb.col(fit.summary, col), exact: true) { assert(calc.abs(w - v) < 1e-9, message: col + ": " + repr(v)) }
  }
  assert(calc.abs(fit.r2 - r2) < 1e-9)
}
#let cf = bb.ols(ca, "y", "x", "f")
#assert.eq(cf.n, 10)
#check(cf, (intercept: 2.201463414634145, x: 1.1424390243902438, "f: b": 0.33219512195122053, "f: c": 0.5853658536585347),
  (0.8644494281340629, 0.19642491787975627, 0.6936948980212766, 0.7589873964274718),
  (0.043686521436962805, 0.0011348913594325918, 0.6489777772572063, 0.46983438675483286), 0.8548445315319961)
// levels choose the first category; one with no rows gets no term
#check(bb.ols(bb.levels(used, f: ("q", "c", "a", "b")), "y", "f"), (intercept: 5.833333333333334, "f: a": 0.36666666666666736, "f: b": 0.8416666666666666),
  (1.2500317456286325, 1.7678118480649267, 1.6536365649346565),
  (0.0022967784418855127, 0.8415924551846196, 0.6264136558853232), 0.03646445070863691)
#check(bb.ols(used, "y", "s"), (intercept: 5.94, "s: true": 0.68), (0.9069178573608528, 1.2825755338380662),
  (0.00017853876665970575, 0.610380588529906), 0.03394409208362714)
// without an intercept, the first one gets every category
#check(bb.ols(used, "y", "f", "s", intercept: false), ("f: a": 6.033333333333333, "f: b": 6.3, "f: c": 5.66666666666667, "s: true": 0.5),
  (1.4426108019580077, 1.6729481628417409, 1.4426108019580077, 1.6073166043647615),
  (0.005799084133050856, 0.009334591076786004, 0.007729939311019308, 0.7662658760321285), 0.9246257741262877)
// also when a number comes first: the same fit as `cf`, with the intercept in each category
#let cn = bb.ols(used, "y", "x", "f", intercept: false).coef
#assert.eq(cn.keys(), ("x", "f: a", "f: b", "f: c"))
#for (k, w) in (x: cf.coef.x, "f: a": cf.coef.intercept, "f: b": cf.coef.intercept + cf.coef.at("f: b")) { assert(calc.abs(cn.at(k) - w) < 1e-9) }
#assert(calc.abs(bb.ols(bb.filter(used, `f == "a"`), "y", "f", intercept: false).coef.at("f: a") - 6.2) < 1e-9) // the mean
#assert(catch(() => bb.ols(bb.filter(used, `f == "a"`), "y", "f")).contains("predictor \"f\" has only the value \"a\" in the rows used"))
#assert(catch(() => bb.ols(used, "f", "x")).contains("column \"f\" has type str, but a number column is needed"))
#assert(catch(() => bb.ols(bb.mutate(used, d: r => datetime(year: 2024, month: 1, day: 1)), "y", "d")).contains("a number, text or boolean column is needed"))
#assert(catch(() => bb.ols(bb.mutate(used, ..("f: b": r => r.x * r.x)), "y", "f", "f: b")).contains("a term is listed twice"))
#assert(catch(() => bb.ols(bb.mutate(used, g: "f"), "y", "f", "g")).contains("collinear"))
#assert(catch(() => bb.ols(bb.mutate(used, id: `str(x)`), "y", "id")).contains("needs more complete rows (10) than terms (10)"))
#assert(catch(() => bb.ols(bb.mutate(used, m: r => none), "y", "f", "m")).contains("complete rows (0)"))

// confidence intervals of a fit, from SciPy's t quantiles
#let near-all(got, want) = { for (g, w) in got.zip(want, exact: true) { assert(calc.abs(g - w) < 1e-9, message: repr(got)) } }
#near-all(bb.col(cf.summary, "ci-low"), (0.0862318642174067, 0.6618045649700892, -1.3652151450958503, -1.2718094015295172))
#near-all(bb.col(cf.summary, "ci-high"), (4.316694965050884, 1.6230734838103993, 2.0296053889982892, 2.442541108846589))
#near-all(bb.col(bb.ols(ca, "y", "x", "f", level: 0.9).summary, "ci-low"), (0.5216823323813022, 0.7607499973644638, -1.0157791245778005, -0.889483488238979))
#assert(catch(() => bb.ols(ca, "y", "x", level: 95)).contains("bamboo.ols: level must be"))

// every pair of groups: values from SciPy's ttest_ind, and with the pooled variance by hand in NumPy
#let pt = bb.from-cols((x: (3.1, 4.2, 5.0, 2.2, 6.5, 7.1, 5.9, 4.4, 4.0, 5.2, 3.8, 4.9, 9.9, none, none), g: ("a",) * 4 + ("b",) * 3 + ("c",) * 5 + (none, "a", "empty")))
#let pw = bb.pairwise(pt, "x", by: "g")
#assert.eq(bb.names(pw), ("group-1", "group-2", "estimate", "ci-low", "ci-high", "statistic", "df", "p-value"))
#assert.eq((bb.col(pw, "group-1"), bb.col(pw, "group-2")), (("a", "a", "b"), ("b", "c", "c")))
#near-all(bb.col(pw, "estimate"), (-2.875, -0.835, 2.04))
#near-all(bb.col(pw, "statistic"), (-4.076920644783584, -1.2490658862645367, 4.685015164181177))
#near-all(bb.col(pw, "df"), (4.525169396288701, 4.104177128562223, 4.273925697654514))
#near-all(bb.col(pw, "p-value"), (0.024025483533183588, 0.27814251601176515, 0.024025483533183588)) // Holm: the first is raised to the one before it
#near-all(bb.col(pw, "ci-low"), (-5.487281795754484, -3.4438256351487926, 0.3783789593572242))
#near-all(bb.col(bb.pairwise(pt, "x", by: "g", adjust: "bonferroni"), "p-value"), (0.035300869298958995, 0.8344275480352954, 0.024025483533183588))
#let raw = bb.pairwise(pt, "x", by: "g", adjust: none)
#near-all(bb.col(raw, "p-value"), (0.011766956432986331, 0.27814251601176515, 0.008008494511061197))
#near-all(bb.col(raw, "ci-low"), (-4.746480000964743, -2.6726189219236733, 0.8610038795813675))
#let pp = bb.pairwise(pt, "x", by: "g", equal-var: true)
#near-all(bb.col(pp, "p-value"), (0.005293212684623749, 0.1812086712893206, 0.019922786842573235))
#near-all(bb.col(pp, "ci-low"), (-4.799264990692833, -2.5251013103105002, 0.20005074494667574))
#assert.eq((bb.schema(pp).df, bb.col(pp, "df")), (float, (9.0, 9.0, 9.0)))
// two groups: one comparison, the same as a t-test
#let two = bb.filter(pt, `g in ("a", "b")`)
#let (one, tt2) = (bb.rows(bb.pairwise(two, "x", by: "g")).first(), bb.t-test(two, "x", by: "g"))
#for k in ("estimate", "ci-low", "ci-high", "statistic", "df", "p-value") { assert(calc.abs(one.at(k) - tt2.at(k)) < 1e-12) }
// levels set the order and carry over; groups without spread have no p-value
#let lv = bb.pairwise(bb.levels(two, g: ("b", "a")), "x", by: "g")
#assert.eq((bb.col(lv, "group-1"), bb.levels(lv).group-1), (("b",), ("b", "a")))
#let still = bb.pairwise(bb.from-cols((x: (1, 1, 2, 2, 3, 5), g: (1, 1, 2, 2, 3, 3))), "x", by: "g")
#assert.eq(bb.rows(still).first().p-value, none)
#assert.eq(bb.rows(still).first().ci-low, -1.0)
#assert(bb.rows(still).last().p-value != none)
#assert(catch(() => bb.pairwise(pt, "x")).contains("by must name the column"))
#assert(catch(() => bb.pairwise(pt, "x", by: "g", adjust: "tukey")).contains("adjust must be \"holm\""))
#assert(catch(() => bb.pairwise(pt, "x", by: "g", level: 1)).contains("bamboo.pairwise: level must be"))
#assert(catch(() => bb.pairwise(bb.filter(pt, `g == "a"`), "x", by: "g")).contains("needs at least two groups"))
#assert(catch(() => bb.pairwise(bb.from-cols((x: (1, 2, 3), g: ("a", "a", "b"))), "x", by: "g")).contains("at least two values in \"x\" of group \"b\""))
// adjusted p-values stop at 1, and columns keep their type when nothing can be tested
#let alike = bb.from-cols((x: (1, 2, 3, 1, 2, 3.1, 1, 2.1, 3), g: ("a",) * 3 + ("b",) * 3 + ("c",) * 3))
#for a in ("holm", "bonferroni") { assert.eq(bb.col(bb.pairwise(alike, "x", by: "g", adjust: a), "p-value"), (1.0, 1.0, 1.0)) }
#let none-vary = bb.schema(bb.pairwise(bb.from-cols((x: (1, 1, 2, 2), g: ("a", "a", "b", "b"))), "x", by: "g"))
#assert.eq((none-vary.p-value, none-vary.statistic, none-vary.df), (float,) * 3)
#assert.eq((bb.schema(perfect.summary).ci-low, bb.schema(perfect.summary).ci-high), (float, float))
#assert(catch(() => bb.pairwise(pt, "x", by: "g", equal-var: 1)).contains("equal-var must be"))
// the scale of the values doesn't matter, short of overflow
#let scaled(k) = bb.t-test(bb.from-cols((x: (1, 2, 4, 5, 1, 9).map(v => v * k), g: ("a",) * 3 + ("b",) * 3)), "x", by: "g")
#for k in (1e-90, 1e90) { for c in ("df", "statistic", "p-value") { assert(calc.abs(scaled(k).at(c) - scaled(1).at(c)) < 1e-9) } }
#assert(catch(() => scaled(1e200)).contains("bamboo.t-test: values are too large"))
// each group's variance fits here, but their sum doesn't
#let near-limit(f, k) = f(bb.from-cols((x: (0, 1.4, 1, 2.4).map(v => v * k), g: ("a", "a", "b", "b"))), "x", by: "g", equal-var: true)
#let (big, small) = (near-limit(bb.t-test, 1e154), near-limit(bb.t-test, 1))
#for c in ("statistic", "p-value") {
  close(big.at(c), small.at(c))
  close(bb.col(near-limit(bb.pairwise, 1e154), c).first(), small.at(c))
}
#for e in (true, false) { assert(catch(() => bb.pairwise(bb.from-cols((x: (1e200, 2e200, 5e200, 9e200), g: ("a", "a", "b", "b"))), "x", by: "g", equal-var: e)).contains("bamboo.pairwise: values are too large")) }
