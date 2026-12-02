#import "frame.typ": fail, key-of, type-name

// An aggregation for `group-by`: the column it reads (`none`: the whole group)
// and how it reduces a group's values. `needs` limits the column types it accepts.
// `gives` is the result type: a type, "same" (the column's type) or none (unknown);
// `group-by` uses it when every result is missing, e.g. when there are no groups.
#let make-agg(fn, col, reduce, needs: none, gives: none) = {
  // only `count` may go without a column (it then counts rows)
  if type(col) != str and not (fn == "count" and col == none) { fail(fn, "the column name must be a string, found " + type-name(col)) }
  (__agg: true, fn: fn, col: col, reduce: reduce, needs: needs, gives: gives)
}

#let is-agg(x) = type(x) == dictionary and x.at("__agg", default: false) == true

#let numeric = (int, float)
#let ordered = (int, float, str, bool, datetime)
#let present(vs) = vs.filter(v => v != none)

// Quantile q of a sorted array without missing values; none if it's empty.
// Type 7 (NumPy's and R's default): linear between the closest ranks.
#let quantile-sorted(p, q) = {
  if p.len() == 0 { return none }
  let h = (p.len() - 1) * q
  let lo = calc.floor(h)
  let hi = calc.min(lo + 1, p.len() - 1)
  let (a, b) = (float(p.at(lo)), float(p.at(hi))) // floats: an int difference could overflow
  a + (h - lo) * (b - a)
}

#let quantile-of(vs, q) = quantile-sorted(present(vs).sorted(), q)

#let variance-of(vs) = {
  let p = present(vs).map(float) // floats: int squares and sums could overflow
  if p.len() < 2 { return none }
  let m = p.sum() / p.len()
  p.map(v => (v - m) * (v - m)).sum() / (p.len() - 1)
}

/// Number of rows in the group, or of present values in `col`.
#let count(..col) = {
  if col.named().len() > 0 or col.pos().len() > 1 { fail("count", "expected at most one column name") }
  let c = col.pos().at(0, default: none)
  make-agg("count", c, vs => if c == none { vs.len() } else { present(vs).len() }, gives: int)
}

/// Sum of present values (0 for none).
#let sum(col) = make-agg("sum", col, vs => {
  let p = present(vs)
  // an int sum past 64 bits, even part-way, stops Typst with a raw error; the sum of the
  // ints' sizes bounds every partial sum (it errs on the safe side)
  if p.filter(v => type(v) == int).map(v => calc.abs(float(v))).sum(default: 0.0) >= 9.2e18 {
    fail("sum", "the sum of " + repr(col) + " may be too large for an integer; convert the column to float first")
  }
  p.sum(default: 0)
}, needs: numeric, gives: "same")

/// Mean of present values (`none` for none).
#let mean(col) = make-agg("mean", col, vs => {
  let p = present(vs)
  if p.len() == 0 { none } else { p.map(float).sum() / p.len() }
}, needs: numeric, gives: float)

/// Quantile `q` (0 to 1) of present values, type 7 (NumPy's and R's default).
#let quantile(col, q) = {
  if type(q) not in numeric or (type(q) == float and q != q) or q < 0 or q > 1 {
    fail("quantile", "q must be a number from 0 to 1")
  }
  make-agg("quantile", col, vs => quantile-of(vs, float(q)), needs: numeric, gives: float)
}

/// Median of present values.
#let median(col) = make-agg("median", col, vs => quantile-of(vs, 0.5), needs: numeric, gives: float)

/// Sample variance (n − 1) of present values; `none` for fewer than two.
#let var(col) = make-agg("var", col, variance-of, needs: numeric, gives: float)

/// Sample standard deviation (n − 1) of present values; `none` for fewer than two.
#let sd(col) = make-agg("sd", col, vs => {
  let v = variance-of(vs)
  if v == none { none } else { calc.sqrt(v) }
}, needs: numeric, gives: float)

/// Smallest present value.
#let min(col) = make-agg("min", col, vs => present(vs).sorted().at(0, default: none), needs: ordered, gives: "same")

/// Largest present value.
#let max(col) = make-agg("max", col, vs => present(vs).sorted().at(-1, default: none), needs: ordered, gives: "same")

/// Number of distinct present values (-0.0 and 0.0 count as one).
// via dictionary keys: `dedup` compares every pair, which is quadratic
#let n-unique(col) = make-agg("n-unique", col, vs => present(vs).map(v => (key-of((v,)), none)).to-dict().len(), gives: int)

/// First present value.
#let first(col) = make-agg("first", col, vs => present(vs).at(0, default: none), gives: "same")

/// Last present value.
#let last(col) = make-agg("last", col, vs => present(vs).at(-1, default: none), gives: "same")

/// A custom aggregation: `f` gets the group's values of `col` (including `none`).
#let agg(col, f) = {
  if type(f) != function { fail("agg", "expected a function of the group's values") }
  make-agg("agg", col, f)
}
