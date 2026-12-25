#import "/src/lib.typ" as bb

#let close(a, b, tol: 1e-7) = assert(calc.abs(a - b) <= tol * calc.abs(b), message: repr(a) + " != " + repr(b))

// NIST's Rat42 (certified parameters, standard errors and sigma), with rows to leave out
#let growth = bb.from-cols((
  time: (9, 14, 21, 28, 30, none, 42, 57, 63, 70, 79),
  yield: (8.93, 10.8, 18.59, 22.33, none, 30.0, 39.35, 56.11, 61.73, 64.62, 67.08),
  "plot no": ("a",) * 11,
))
#let start = (top: 100, b: 1, c: 0.1)
#let f = bb.fit(growth, "yield ~ top / (1 + exp(b - c * time))", start: start)
#assert.eq(f.coef.keys(), ("top", "b", "c"))
#for (k, v) in (top: 72.462237576, b: 2.6180768402, c: 0.067359200066) { close(f.coef.at(k), v) }
#for (got, want) in bb.col(f.summary, "std-error").zip((1.7340283401, 0.088295217536, 0.0034465663377)) { close(got, want) }
#close(f.sigma, 1.1587725499)
#assert.eq((f.n, bb.names(f.summary)), (9, ("term", "estimate", "std-error", "t-value", "p-value", "ci-low", "ci-high")))
// SciPy: t.ppf(0.975, 6) and 2 t.sf(t, 6)
#close(bb.col(f.summary, "ci-low").first(), 72.462237576 - 2.4469118511449692 * 1.7340283401)
#close(bb.col(bb.fit(growth, "yield ~ top / (1 + exp(b - c * time))", start: start, level: 0.5).summary, "ci-high").first(), 72.462237576 + 0.7175581964914125 * 1.7340283401)

// a line is the same as with ols, p-values and intervals included
#let line = bb.fit(growth, `yield ~ intercept + slope * time`, start: (intercept: 0, slope: 0))
#let by-ols = bb.ols(growth, "yield", "time")
#for c in ("estimate", "std-error", "t-value", "p-value", "ci-low", "ci-high") {
  for (a, b) in bb.col(line.summary, c).zip(bb.col(by-ols.summary, c)) { close(a, b) }
}

// predict: a number, an array, a frame; gaps where a value is missing or there is no curve
#let at(t) = f.coef.top / (1 + calc.exp(f.coef.b - f.coef.c * t))
#close((f.predict)(10), at(10))
#let p = (f.predict)((0, none, 50.5))
#close(p.at(0), at(0)); #close(p.at(2), at(50.5)); #assert(p.at(1) != p.at(1))
#assert.eq((f.predict)(()), ())
#assert.eq((f.predict)(growth).len(), 11)
#close((f.predict)(growth).first(), at(9))
// NumPy, over the rows where all three are present
#let two = bb.fit(bb.from-cols((x: (1, 2, 5, 3, 4, none, 6), z: (1, 4, none, 2, 3, 9, 5), y: (3.1, 9.2, 9, 8.8, 12.1, 9, 17.3))), "y ~ a * x + b * z", start: (a: 1, b: 1))
#close(two.coef.a, 1.9118110236220482); #close(two.coef.b, 1.2968503937007883); #assert.eq(two.n, 5)
#close((two.predict)(bb.from-cols((x: (2,), z: (5,)))).first(), 2 * two.coef.a + 5 * two.coef.b)
#let half = bb.fit(bb.from-cols((x: (1, 2, 3, 4), y: (1.1, 1.3, 1.8, 2.1))), "y ~ a * sqrt(x)", start: (a: 1))
#let outside = (half.predict)(-1)
#assert(outside != outside)

#let pole = (bb.fit(bb.from-cols((x: (1, 2, 4), y: (4.1, 2, 0.9))), "y ~ a / x", start: (a: 1)).predict)((0, 1))
#assert(pole.at(0) != pole.at(0) and pole.at(1) > 4)

// constants from the document, and exact data
#let e = bb.fit(bb.from-cols((x: (0, 1, 2, 3), y: (9, 7, 6, 5.5))), bb.expr("y ~ a * exp(-ln(2) / h * x) + base", base: 5), start: (a: 1, h: 2))
#close(e.coef.a, 4); #close(e.coef.h, 1); #close((e.predict)(1), 7)
#assert.eq(e.summary.schema.values(), (str,) + (float,) * 6)
// a curve without columns is a mean
#let flat = bb.fit(growth, "yield ~ m", start: (m: 1))
#close(flat.coef.m, 37.954); #assert.eq((flat.predict)((1, 2)), (flat.coef.m,) * 2)

// errors
#let err(formula, part, start: (a: 1, b: 1), ..args) = {
  let data = bb.from-cols((x: (1, 2, 3, 4), y: (2.1, 3.9, 6.2, 7.8), "x-1": (1, 2, 3, 4), g: ("p", "q", "r", "s")))
  let e = catch(() => bb.fit(data, formula, start: start, ..args))
  assert(e != none and e.contains("bamboo.fit: ") and e.contains(part), message: repr(e))
}
#err("a * x + b", "column ~ curve")
#err(r => r.x, "expected a formula")
#err("Y ~ a * x + b", "did you mean \"y\"")
#err("y ~ a * x + b", "start must give", start: none)
#err("y ~ a * x + b", "must be a finite number", start: (a: 1, b: "1"))
#err("y ~ x + g", "both a column and a start value", start: (x: 1))
#err("y ~ a * X + b", "Did you mean \"x\"")
#err("y ~ a * x-2 + b", "put spaces around the minus")
#err("y ~ a * y + b", "both sides")
#err("ln(y) ~ a * x + b", "must be a column, found \"ln(y)\"")
#assert(catch(() => bb.fit(bb.from-cols(("2x": (1, 2, 3), y: (1, 2, 4))), "y ~ k * 2x", start: (k: 1))).contains("can't use the name \"2x\""))
#assert(catch(() => bb.fit(bb.from-cols((x: (1, 2, 3), "x²": (1, 4, 9), y: (1, 2, 4))), "y ~ k * x²", start: (k: 1))).contains("can't use the name \"x²\""))
#err("y^2 ~ a * x + b", "must be a column")
// ö as o and a combining mark, as macOS file names have it
#let decomposed = "gro\u{308}ße"
#close(bb.fit(bb.from-cols(((decomposed): (1, 2, 3), y: (2, 4, 6))), "y ~ k * " + decomposed, start: (k: 1)).coef.k, 2)
#err(bb.expr("y ~ a * x + b", b: 2), "both a parameter and a value")
#assert(catch(() => bb.fit(bb.from-cols(("a.b": (1, 2, 3), y: (1, 2, 4))), "y ~ k * a.b", start: (k: 1))).contains("can't use the name \"a.b\""))
#assert(catch(() => bb.fit(bb.from-cols((x: (), y: ())), "y ~ k * x", start: (k: 1))).contains("needs more complete rows (0)"))
#err("y ~ a * g + b", "\"g\" has type str")
#err("y ~ a * x", "doesn't use the parameter \"b\"")
#err("y ~ a * log(x) + b", "ln(x)")
#err("y ~ 2a * x + b", "write 2 * x")
#err("y ~ a * b * x", "can't settle")
#err("y ~ a / (x - 2) + b", "where x = 2")
#err("y ~ a + b * x + c * x^2 + d * x^3", "needs more complete rows (4) than parameters (4)", start: (a: 1, b: 1, c: 1, d: 1))
#err("y ~ a * x + b", "level must be", level: 2)
#assert(catch(() => (two.predict)(1)).contains("needs a frame"))
#assert(catch(() => (f.predict)(("a",))).contains("predict takes"))
#assert(catch(() => (two.predict)(bb.from-cols((x: (1,))))).contains("no column named \"z\""))
// NIST's BoxBOD: from here the search runs off, which must not pass as an answer
#assert(catch(() => bb.fit(bb.from-cols((x: (1, 2, 3, 5, 7, 10), y: (109, 149, 149, 191, 213, 224))), "y ~ a * (1 - exp(-b * x))", start: (a: 1, b: 1))).contains("bamboo.fit"))
