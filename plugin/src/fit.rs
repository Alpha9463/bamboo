//! Curve fitting: a formula of columns and parameters, and nonlinear least squares.
//!
//! The formula is worked out here rather than by Typst's `eval`, because a fit tries poor
//! parameters on its way and Typst can't recover from an error such as a division by zero.
//! Here such a step only gives a value that isn't finite, and the fit takes a shorter one.

#[derive(Clone, Copy, Debug, PartialEq)]
enum Func {
    Neg,
    Exp,
    Ln,
    Log10,
    Sqrt,
    Sin,
    Cos,
    Tan,
    Asin,
    Acos,
    Atan,
    Sinh,
    Cosh,
    Tanh,
    Abs,
}

#[derive(Clone, Copy, Debug, PartialEq)]
enum Op {
    Num(f64),
    Col(usize),
    Param(usize),
    Add,
    Sub,
    Mul,
    Div,
    Pow,
    Call(Func),
}

/// What a formula can name: columns, parameters, and constants passed with `expr`.
pub struct Names<'a> {
    pub cols: &'a [String],
    pub params: &'a [String],
    pub constants: &'a [(String, f64)],
}

const MAX_DEPTH: usize = 100;

/// Turns a formula into operations on a stack. Typst's precedence, plus `^` for powers.
struct Parser<'a> {
    src: &'a str,
    pos: usize,
    names: &'a Names<'a>,
    ops: Vec<Op>,
    depth: usize,
}

impl Parser<'_> {
    fn peek(&mut self) -> Option<char> {
        let rest = &self.src[self.pos..];
        self.pos += rest.len() - rest.trim_start().len();
        self.src[self.pos..].chars().next()
    }

    fn eat(&mut self, c: char) -> bool {
        let found = self.peek() == Some(c);
        if found {
            self.pos += c.len_utf8();
        }
        found
    }

    fn unexpected(&mut self) -> String {
        match self.peek() {
            None => "the formula ends too early".into(),
            Some(_) => {
                let rest: String = self.src[self.pos..].chars().take(12).collect();
                format!(
                    "can't read the formula from {rest:?} on (it takes numbers, names, + - * / ^, brackets and functions; write 2 * x, not 2x)"
                )
            }
        }
    }

    fn sum(&mut self) -> Result<(), String> {
        self.product()?;
        loop {
            let op = if self.eat('+') {
                Op::Add
            } else if self.eat('-') {
                Op::Sub
            } else {
                return Ok(());
            };
            self.product()?;
            self.ops.push(op);
        }
    }

    fn product(&mut self) -> Result<(), String> {
        self.signed()?;
        loop {
            let op = if self.eat('*') {
                Op::Mul
            } else if self.eat('/') {
                Op::Div
            } else {
                return Ok(());
            };
            self.signed()?;
            self.ops.push(op);
        }
    }

    /// A power with any signs before it: `-x^2` is `-(x^2)`, and `2^-x^2` is `2^(-(x^2))`.
    fn signed(&mut self) -> Result<(), String> {
        self.depth += 1;
        if self.depth > MAX_DEPTH {
            return Err("the formula is nested too deeply".into());
        }
        let mut negative = false;
        loop {
            if self.eat('-') {
                negative = !negative;
            } else if !self.eat('+') {
                break;
            }
        }
        self.atom()?;
        if self.eat('^') {
            self.signed()?;
            self.ops.push(Op::Pow);
        }
        if negative {
            self.ops.push(Op::Call(Func::Neg));
        }
        self.depth -= 1;
        Ok(())
    }

    fn atom(&mut self) -> Result<(), String> {
        match self.peek() {
            Some('(') => {
                self.pos += 1;
                self.sum()?;
                self.close()
            }
            Some(c) if c.is_ascii_digit() || c == '.' => self.number(),
            Some(c) if c.is_alphabetic() || c == '_' => self.name(),
            _ => Err(self.unexpected()),
        }
    }

    fn close(&mut self) -> Result<(), String> {
        if self.eat(')') { Ok(()) } else { Err(self.unexpected()) }
    }

    fn number(&mut self) -> Result<(), String> {
        let rest = &self.src[self.pos..];
        let digits = |s: &str| s.len() - s.trim_start_matches(|c: char| c.is_ascii_digit()).len();
        let mut end = digits(rest);
        if rest[end..].starts_with('.') {
            end += 1 + digits(&rest[end + 1..]);
        }
        if rest[end..].starts_with(['e', 'E']) {
            let sign = usize::from(rest[end + 1..].starts_with(['+', '-']));
            let power = digits(&rest[end + 1 + sign..]);
            if power > 0 {
                end += 1 + sign + power;
            }
        }
        let value: f64 = rest[..end].parse().map_err(|_| self.unexpected())?;
        self.pos += end;
        self.ops.push(Op::Num(value));
        Ok(())
    }

    fn name(&mut self) -> Result<(), String> {
        let rest = &self.src[self.pos..];
        // as in Typst, a name can have a - in it, and letters made of several characters
        let end = rest
            .find(|c: char| c.is_whitespace() || (c.is_ascii() && !c.is_ascii_alphanumeric() && !"_-.".contains(c)))
            .unwrap_or(rest.len());
        let name = &rest[..end];
        self.pos += end;
        let bare = name.strip_prefix("calc.").unwrap_or(name);
        if self.eat('(') {
            return self.call(bare);
        }
        let Names {
            cols,
            params,
            constants,
        } = self.names;
        self.ops.push(if let Some(i) = params.iter().position(|p| p == name) {
            Op::Param(i)
        } else if let Some(i) = cols.iter().position(|c| c == name) {
            Op::Col(i)
        } else if let Some((_, v)) = constants.iter().find(|(c, _)| c == name) {
            Op::Num(*v)
        } else if bare == "pi" {
            Op::Num(std::f64::consts::PI)
        } else {
            return Err(format!(
                "the formula uses {name:?}, which is not a column or a parameter"
            ));
        });
        Ok(())
    }

    fn call(&mut self, name: &str) -> Result<(), String> {
        let func = match name {
            "exp" => Func::Exp,
            "ln" => Func::Ln,
            "log10" => Func::Log10,
            "sqrt" => Func::Sqrt,
            "sin" => Func::Sin,
            "cos" => Func::Cos,
            "tan" => Func::Tan,
            "asin" => Func::Asin,
            "acos" => Func::Acos,
            "atan" => Func::Atan,
            "sinh" => Func::Sinh,
            "cosh" => Func::Cosh,
            "tanh" => Func::Tanh,
            "abs" => Func::Abs,
            "pow" => {
                self.sum()?;
                if !self.eat(',') {
                    return Err("pow takes two values, e.g. pow(x, 2)".into());
                }
                self.sum()?;
                self.close()?;
                self.ops.push(Op::Pow);
                return Ok(());
            }
            // base 10 in Typst and e in R and Python, so neither is assumed
            "log" => return Err("write ln(x) for the natural logarithm or log10(x) for base 10, not log(x)".into()),
            _ => {
                return Err(format!(
                    "a curve can't use {name}(…); it takes exp, ln, log10, sqrt, pow, abs, sin, cos, tan, asin, acos, atan, sinh, cosh and tanh"
                ));
            }
        };
        self.sum()?;
        self.close()?;
        self.ops.push(Op::Call(func));
        Ok(())
    }
}

/// A formula ready to be worked out.
pub struct Model(Vec<Op>);

impl Model {
    pub fn parse(src: &str, names: &Names) -> Result<Model, String> {
        let mut p = Parser {
            src,
            pos: 0,
            names,
            ops: vec![],
            depth: 0,
        };
        p.sum()?;
        if p.peek().is_some() {
            return Err(p.unexpected());
        }
        for (i, name) in names.params.iter().enumerate() {
            if !p.ops.contains(&Op::Param(i)) {
                return Err(format!("the formula doesn't use the parameter {name:?}"));
            }
        }
        Ok(Model(p.ops))
    }

    /// The value for one row and its derivative by each parameter, as `out[0]` and `out[1..]`.
    /// Every entry of the stack is that wide.
    fn eval(&self, cols: &[Vec<f64>], row: usize, params: &[f64], out: &mut Vec<f64>) {
        let w = params.len() + 1;
        out.clear();
        for op in &self.0 {
            let len = out.len();
            match *op {
                Op::Num(v) => out.push(v),
                Op::Col(c) => out.push(cols[c][row]),
                Op::Param(p) => out.push(params[p]),
                Op::Call(f) => {
                    let top = &mut out[len - w..];
                    let (v, d) = call(f, top[0]);
                    top[0] = v;
                    top[1..].iter_mut().for_each(|x| *x = chain(*x, d));
                    continue;
                }
                _ => {
                    let (below, b) = out.split_at_mut(len - w);
                    let a = &mut below[len - 2 * w..];
                    let (v, da, db) = combine(*op, a[0], b[0]);
                    a[0] = v;
                    for i in 1..w {
                        a[i] = chain(a[i], da) + chain(b[i], db);
                    }
                    out.truncate(len - w);
                    continue;
                }
            }
            out.resize(len + w, 0.0);
            if let Op::Param(p) = *op {
                out[len + 1 + p] = 1.0;
            }
        }
    }

    /// The values for every row; NaN where there is none.
    pub fn values(&self, cols: &[Vec<f64>], n: usize, params: &[f64]) -> Vec<f64> {
        let mut out = vec![];
        (0..n)
            .map(|row| {
                self.eval(cols, row, params, &mut out);
                if out[0].is_finite() { out[0] } else { f64::NAN }
            })
            .collect()
    }
}

/// A slope through a function or operator. Either side being 0 makes it 0 even where the other
/// isn't finite: a value may not depend on a parameter, and in `a / (1 + exp(x))` the slope
/// vanishes just as `exp` overflows.
fn chain(x: f64, d: f64) -> f64 {
    if x == 0.0 || d == 0.0 { 0.0 } else { x * d }
}

/// A function's value and derivative.
fn call(f: Func, x: f64) -> (f64, f64) {
    match f {
        Func::Neg => (-x, -1.0),
        Func::Exp => (x.exp(), x.exp()),
        Func::Ln => (x.ln(), 1.0 / x),
        Func::Log10 => (x.log10(), 1.0 / (x * std::f64::consts::LN_10)),
        Func::Sqrt => (x.sqrt(), 0.5 / x.sqrt()),
        Func::Sin => (x.sin(), x.cos()),
        Func::Cos => (x.cos(), -x.sin()),
        Func::Tan => (x.tan(), 1.0 + x.tan().powi(2)),
        Func::Asin => (x.asin(), 1.0 / (1.0 - x * x).sqrt()),
        Func::Acos => (x.acos(), -1.0 / (1.0 - x * x).sqrt()),
        Func::Atan => (x.atan(), 1.0 / (1.0 + x * x)),
        Func::Sinh => (x.sinh(), x.cosh()),
        Func::Cosh => (x.cosh(), x.sinh()),
        Func::Tanh => (x.tanh(), 1.0 - x.tanh().powi(2)),
        Func::Abs => (x.abs(), x.signum()),
    }
}

/// An operator's value and its derivatives by both sides.
fn combine(op: Op, a: f64, b: f64) -> (f64, f64, f64) {
    match op {
        Op::Add => (a + b, 1.0, 1.0),
        Op::Sub => (a - b, 1.0, -1.0),
        Op::Mul => (a * b, b, a),
        Op::Div => (a / b, 1.0 / b, -a / b / b),
        _ => {
            let v = a.powf(b);
            let da = if b == 0.0 { 0.0 } else { b * a.powf(b - 1.0) };
            // 0^b is 0 for every b above 0, so it has no slope there
            let db = if a == 0.0 && b > 0.0 { 0.0 } else { v * a.ln() };
            (v, da, db)
        }
    }
}

/// The length of a vector, without its squares overflowing or vanishing.
fn norm(v: &[f64]) -> f64 {
    let big = v.iter().fold(0.0f64, |m, x| m.max(x.abs()));
    if big == 0.0 || !big.is_finite() {
        return big;
    }
    big * v.iter().map(|x| (x / big).powi(2)).sum::<f64>().sqrt()
}

/// Householder QR of the columns `a`, overwriting them; gives R by rows and the first
/// entries of Qᵀ`rhs`. Working on the columns themselves, not their products, keeps the
/// precision when parameters are hard to tell apart.
fn qr(mut a: Vec<Vec<f64>>, mut rhs: Vec<f64>) -> (Vec<Vec<f64>>, Vec<f64>) {
    let k = a.len();
    let mut r = vec![vec![0.0; k]; k];
    for j in 0..k {
        let (head, tail) = a.split_at_mut(j + 1);
        let v = &mut head[j][j..];
        let length = norm(v);
        if length == 0.0 {
            continue;
        }
        v.iter_mut().for_each(|x| *x /= length);
        let diagonal = if v[0] > 0.0 { -1.0 } else { 1.0 };
        v[0] -= diagonal;
        let vv: f64 = v.iter().map(|x| x * x).sum();
        let reflect = |c: &mut [f64]| {
            let s = 2.0 * v.iter().zip(&*c).map(|(v, c)| v * c).sum::<f64>() / vv;
            c.iter_mut().zip(&*v).for_each(|(c, v)| *c -= s * v);
        };
        r[j][j] = diagonal * length;
        for (l, c) in tail.iter_mut().enumerate() {
            reflect(&mut c[j..]);
            r[j][j + 1 + l] = c[j];
        }
        reflect(&mut rhs[j..]);
    }
    rhs.truncate(k);
    (r, rhs)
}

/// Solves R x = b for an upper triangular R.
fn back_solve(r: &[Vec<f64>], b: &[f64]) -> Vec<f64> {
    let mut x = vec![0.0; b.len()];
    for i in (0..b.len()).rev() {
        let known: f64 = (i + 1..b.len()).map(|j| r[i][j] * x[j]).sum();
        x[i] = (b[i] - known) / r[i][i];
    }
    x
}

fn add(a: &[f64], b: &[f64]) -> Vec<f64> {
    a.iter().zip(b).map(|(a, b)| a + b).collect()
}

/// Whether a step changes every parameter by no more than a share of it.
fn negligible(step: &[f64], params: &[f64], share: f64) -> bool {
    step.iter().zip(params).all(|(s, p)| s.abs() <= share * p.abs())
}

#[derive(Debug)]
pub struct Fit {
    pub params: Vec<f64>,
    pub errors: Vec<f64>,
    pub sigma: f64,
}

/// The model's distance from the data at some parameters.
struct Point {
    residuals: Vec<f64>,
    /// the model's slope by each parameter, one column each
    slopes: Vec<Vec<f64>>,
    rss: f64,
}

const NO_FIT: &str = "found no best fit from these starting values; choose ones closer to the data (plot the curve with them to compare), or check that the curve suits the data";
const MAX_STEPS: usize = 1000;
/// The slope left in the sum of squares, as the share of the residuals the parameters could
/// still explain (Bates and Watts' relative offset): where to stop, and what is good enough
/// when the search ends first.
const TARGET: f64 = 1e-9;
const GOOD_ENOUGH: f64 = 1e-5;
/// Below this share of a parameter's own effect, the others can stand in for it.
const DISTINCT: f64 = 1e-10;

/// Least squares by Levenberg and Marquardt's method, with Moré's scaling and Nielsen's
/// damping. Needs more rows than parameters.
pub fn fit(model: &Model, names: &Names, cols: &[Vec<f64>], y: &[f64], start: &[f64]) -> Result<Fit, String> {
    let (n, k) = (y.len(), start.len());
    if n <= k {
        return Err(format!("needs more complete rows ({n}) than parameters ({k})"));
    }
    // work in units of the largest value, so that squares neither overflow nor vanish
    let unit = match y.iter().fold(0.0f64, |m, v| m.max(v.abs())) {
        0.0 => 1.0,
        big => big,
    };
    let mut out = vec![];
    // the first row without a finite value and slopes, if any, is the error
    let mut at = |params: &[f64]| -> Result<Point, usize> {
        let mut residuals = Vec::with_capacity(n);
        let mut slopes = vec![Vec::with_capacity(n); k];
        for (row, y) in y.iter().enumerate() {
            model.eval(cols, row, params, &mut out);
            out.iter_mut().for_each(|v| *v /= unit);
            if out.iter().any(|v| !v.is_finite()) {
                return Err(row);
            }
            residuals.push(y / unit - out[0]);
            slopes.iter_mut().zip(&out[1..]).for_each(|(s, v)| s.push(*v));
        }
        let rss: f64 = residuals.iter().map(|r| r * r).sum();
        if rss.is_finite() {
            Ok(Point { residuals, slopes, rss })
        } else {
            Err(0)
        }
    };

    let mut params = start.to_vec();
    let mut here = at(&params).map_err(|row| {
        let place: Vec<String> = names.cols.iter().zip(cols).map(|(name, c)| format!("{name} = {}", c[row])).collect();
        let place = if place.is_empty() { String::new() } else { format!(" where {}", place.join(", ")) };
        format!("with the starting values, the curve has no finite value or slope{place}; choose other starting values, or leave out rows the formula can't take")
    })?;
    let size = norm(&y.iter().map(|v| v / unit).collect::<Vec<_>>());
    let mut scale = vec![0.0f64; k];
    let (mut damping, mut growth) = (1e-3, 2.0);
    let mut steps = 0;
    let r = loop {
        for (s, c) in scale.iter_mut().zip(&here.slopes) {
            *s = s.max(norm(c));
        }
        let (r, qtr) = qr(here.slopes.clone(), here.residuals.clone());
        let offset = if here.rss > 0.0 {
            norm(&qtr) / here.rss.sqrt()
        } else {
            0.0
        };
        let mut moved = false;
        while offset >= TARGET && steps < MAX_STEPS && damping < 1e100 {
            steps += 1;
            // the damped step, from the k × k triangle instead of all n rows
            let damped = (0..k)
                .map(|c| {
                    let mut col: Vec<f64> = r.iter().map(|row| row[c]).collect();
                    col.resize(2 * k, 0.0);
                    col[k + c] = f64::sqrt(damping) * if scale[c] > 0.0 { scale[c] } else { 1.0 };
                    col
                })
                .collect();
            let mut rhs = qtr.clone();
            rhs.resize(2 * k, 0.0);
            let (dr, db) = qr(damped, rhs);
            let step = back_solve(&dr, &db);
            if negligible(&step, &params, 1e-15) {
                break;
            }
            let next = add(&params, &step);
            if let Ok(there) = at(&next)
                && there.rss < here.rss
            {
                let linear: f64 = r
                    .iter()
                    .map(|row| row.iter().zip(&step).map(|(a, s)| a * s).sum::<f64>().powi(2))
                    .sum();
                let held: f64 = scale.iter().zip(&step).map(|(d, s)| (d * s).powi(2)).sum();
                let gain = (here.rss - there.rss) / (linear + 2.0 * damping * held);
                damping *= (1.0 - (2.0 * gain - 1.0).powi(3)).max(0.1);
                growth = 2.0;
                (params, here, moved) = (next, there, true);
                break;
            }
            damping *= growth;
            growth *= 2.0;
        }
        if moved {
            continue;
        }

        // The search has ended; the rest decides whether that is a best fit.
        // A parameter with no effect of its own: either it never had one, or the search ran off
        // to where it has none.
        for (i, name) in names.params.iter().enumerate() {
            let own = norm(&here.slopes[i]);
            if own == 0.0 || r[i][i].abs() <= DISTINCT * own {
                return Err(format!(
                    "the rows can't settle the parameter {name:?}: {}. Try starting values closer to the data, or a curve with fewer parameters",
                    if own == 0.0 {
                        "changing it doesn't change the curve"
                    } else {
                        "the others can make up for any change to it"
                    }
                ));
            }
        }
        // Rounding in the sum of squares hides steps that would lower it by less than this share
        // of it. The offset can't get below the square root of that, which matters for residuals
        // that are tiny beside the values.
        let hidden = if here.rss > 0.0 {
            4.0 * f64::EPSILON * size / here.rss.sqrt()
        } else {
            0.0
        };
        let full = back_solve(&r, &qtr);
        // whether the curve's slopes stay as they are when the parameters change by a step
        let mut steady = |step: &[f64]| {
            at(&add(&params, step)).is_ok_and(|there| {
                here.slopes.iter().zip(&there.slopes).all(|(a, b)| {
                    let change: Vec<f64> = a.iter().zip(b).map(|(a, b)| a - b).collect();
                    norm(&change) <= 0.1 * norm(a)
                })
            })
        };
        // where they do over the full step, only rounding is left to explain; where they change,
        // the search is still running off, however small the residuals
        let settled =
            offset <= GOOD_ENOUGH || negligible(&full, &params, 1e-13) || (offset <= hidden.sqrt() && steady(&full));
        // A curve that runs off towards the data (ever steeper through a step from 0 to 1) ends
        // within rounding of it, with nothing left to explain. There a change too small to show
        // in the values is a large one for a parameter, and changes the slopes.
        let firm = (0..k).all(|i| {
            let mut step = vec![0.0; k];
            step[i] = 4.0 * f64::EPSILON * size / norm(&here.slopes[i]);
            // a curve with a bend at a data point changes its slopes on one side only
            steady(&step) || steady(&step.iter().map(|s| -s).collect::<Vec<_>>())
        });
        if !settled || !firm {
            return Err(NO_FIT.into());
        }
        // The slope is also 0 at the top of a hill, where a search can only stop by starting
        // there. Moving a parameter by a tenth of its error raises the sum of squares at a best
        // fit, so if that lowers it, go on from there.
        let nudge = 0.1 * (here.rss / (n - k) as f64).sqrt();
        let lower = (0..k).find_map(|i| {
            let mut next = params.clone();
            next[i] += nudge / norm(&here.slopes[i]);
            let there = at(&next).ok()?;
            (there.rss < here.rss * (1.0 - 1e-9 - 4.0 * hidden)).then_some((next, there))
        });
        match lower {
            Some(_) if steps >= MAX_STEPS => return Err(NO_FIT.into()),
            Some((next, there)) => {
                steps += 1;
                (params, here, damping, growth) = (next, there, 1e-3, 2.0);
            }
            None => break r,
        }
    };

    let sigma = unit * (here.rss / (n - k) as f64).sqrt();
    // the rows of R⁻¹ have the parameters' errors as lengths, in units of sigma
    let inverse: Vec<Vec<f64>> = (0..k)
        .map(|c| back_solve(&r, &(0..k).map(|i| f64::from(u8::from(i == c))).collect::<Vec<_>>()))
        .collect();
    let errors: Vec<f64> = (0..k)
        .map(|i| norm(&inverse.iter().map(|c| c[i]).collect::<Vec<_>>()) * (sigma / unit))
        .collect();
    if !errors.iter().chain([&sigma]).all(|v| v.is_finite()) {
        return Err(
            "the values or parameters are too large or too small to work out the errors; use other units".into(),
        );
    }
    Ok(Fit { params, errors, sigma })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn strings(names: &[&str]) -> Vec<String> {
        names.iter().map(ToString::to_string).collect()
    }

    /// The formula's value and derivatives at x = 3, a = 2, b = 0.5.
    fn at(src: &str) -> Result<Vec<f64>, String> {
        let (cols, params) = (strings(&["x"]), strings(&["a", "b"]));
        let names = Names {
            cols: &cols,
            params: &params,
            constants: &[("c".into(), 7.0)],
        };
        // both parameters must be used; adding nothing keeps the value
        let model = Model::parse(&format!("{src} + 0 * a * b"), &names)?;
        let mut out = vec![];
        model.eval(&[vec![3.0]], 0, &[2.0, 0.5], &mut out);
        Ok(out)
    }

    #[test]
    fn formulas_follow_the_usual_precedence() {
        for (src, value) in [
            ("1 + 2 * x", 7.0),
            ("(1 + 2) * x", 9.0),
            ("10 - 4 - 3", 3.0),
            ("12 / 3 / 2", 2.0),
            ("-x^2", -9.0),
            ("2^3^2", 512.0),
            ("2^-1", 0.5),
            ("--x", 3.0),
            ("2 - -x", 5.0),
            ("1e3 + 1.5E-1 + .5", 1000.65),
            ("pow(x, 2) + calc.pow(2, x)", 17.0),
            ("calc.exp(0) + log10(1000)", 4.0),
            ("c * x", 21.0),
            ("cos(pi) + calc.pi - pi", -1.0),
        ] {
            assert!((at(src).unwrap()[0] - value).abs() < 1e-12, "{src}");
        }
    }

    #[test]
    fn derivatives_match_differences() {
        let (cols, params) = (strings(&["x"]), strings(&["a", "b"]));
        let names = Names {
            cols: &cols,
            params: &params,
            constants: &[],
        };
        for src in [
            "a * exp(-b * x)",
            "a * x^b",
            "a^x / b",
            "ln(a * x) - log10(b)",
            "sqrt(a + b * x)",
            "sin(a * x) + cos(b * x) + tan(a * b)",
            "asin(b * a / 3) + acos(b) + atan(a * x)",
            "sinh(a) * cosh(b) + tanh(a * b)",
            "abs(-a) * b",
            "a / (1 + exp(b - x))",
            "pow(a, b)",
        ] {
            let model = Model::parse(src, &names).unwrap();
            let value = |p: &[f64]| model.values(&[vec![3.0]], 1, p)[0];
            let mut out = vec![];
            model.eval(&[vec![3.0]], 0, &[2.0, 0.5], &mut out);
            let h = 1e-6;
            let a = (value(&[2.0 + h, 0.5]) - value(&[2.0 - h, 0.5])) / (2.0 * h);
            let b = (value(&[2.0, 0.5 + h]) - value(&[2.0, 0.5 - h])) / (2.0 * h);
            assert!(
                (out[1] - a).abs() < 1e-7 && (out[2] - b).abs() < 1e-7,
                "{src}: {out:?} {a} {b}"
            );
        }
    }

    #[test]
    fn bad_formulas_are_errors() {
        for (src, part) in [
            ("2x", "write 2 * x"),
            ("x +", "+ 0"), // reads on, so only checked not to panic
            ("(x", "ends too early"),
            ("x ** 2", "can't read"),
            ("x × 2", "can't read"),
            ("log(x)", "ln(x)"),
            ("gamma(x)", "can't use gamma"),
            ("pow(x)", "two values"),
            ("x-1", "\"x-1\", which is not"),
            ("z", "\"z\", which is not"),
            ("1.2.3", "can't read"),
            (".", "can't read"),
            (&"(".repeat(5000), "nested too deeply"),
            (&"2^".repeat(5000), "nested too deeply"),
        ] {
            match at(src) {
                Err(e) => assert!(e.contains(part), "{src}: {e}"),
                Ok(_) => assert_eq!(src, "x +"),
            }
        }
    }

    fn run(src: &str, params: &[&str], start: &[f64], x: &[f64], y: &[f64]) -> Result<Fit, String> {
        let (cols, params) = (strings(&["x"]), strings(params));
        let names = Names {
            cols: &cols,
            params: &params,
            constants: &[],
        };
        fit(&Model::parse(src, &names)?, &names, &[x.to_vec()], y, start)
    }

    /// NIST's certified values, https://www.itl.nist.gov/div898/strd/nls/nls_main.shtml
    #[test]
    fn nist_reference_problems() {
        let close = |got: &[f64], want: &[f64]| got.iter().zip(want).all(|(g, w)| (g / w - 1.0).abs() < 1e-7);
        // Rat42, a sigmoid growth curve
        let x = [9.0, 14.0, 21.0, 28.0, 42.0, 57.0, 63.0, 70.0, 79.0];
        let y = [8.93, 10.8, 18.59, 22.33, 39.35, 56.11, 61.73, 64.62, 67.08];
        for start in [[100.0, 1.0, 0.1], [75.0, 2.5, 0.07]] {
            // the scale of the values doesn't matter
            for k in [1.0, 1e-200, 1e200] {
                let y: Vec<f64> = y.iter().map(|v| v * k).collect();
                let f = run(
                    "a / (1 + exp(b - c * x))",
                    &["a", "b", "c"],
                    &[start[0] * k, start[1], start[2]],
                    &x,
                    &y,
                )
                .unwrap();
                assert!(
                    close(&f.params, &[72.462237576 * k, 2.6180768402, 0.067359200066]),
                    "{f:?}"
                );
                assert!(
                    close(&f.errors, &[1.7340283401 * k, 0.088295217536, 0.0034465663377]),
                    "{f:?}"
                );
                assert!(close(&[f.sigma], &[1.1587725499 * k]), "{f:?}");
            }
        }
        // BoxBOD: from the first start the search runs off, which must not pass as an answer
        let x = [1.0, 2.0, 3.0, 5.0, 7.0, 10.0];
        let y = [109.0, 149.0, 149.0, 191.0, 213.0, 224.0];
        let boxbod = |start| run("a * (1 - exp(-b * x))", &["a", "b"], start, &x, &y);
        assert!(boxbod(&[1.0, 1.0]).is_err());
        assert!(close(
            &boxbod(&[100.0, 0.75]).unwrap().params,
            &[213.80940889, 0.54723748542]
        ));
    }

    #[test]
    fn exact_data_fits_exactly() {
        let x: Vec<f64> = (0..20).map(f64::from).collect();
        let y: Vec<f64> = x.iter().map(|x| 5.0 * (-0.3 * x).exp() + 1.0).collect();
        let f = run("a * exp(-b * x) + c", &["a", "b", "c"], &[1.0, 1.0, 0.0], &x, &y).unwrap();
        assert!(
            f.params.iter().zip([5.0, 0.3, 1.0]).all(|(p, w)| (p - w).abs() < 1e-9),
            "{f:?}"
        );
    }

    /// Values that vary like random noise between -1 and 1, but are always the same.
    fn noise(i: usize) -> f64 {
        (i as f64 * 12.9898).sin()
    }

    #[test]
    fn tiny_residuals_still_give_a_fit() {
        let x: Vec<f64> = (1..=15).map(f64::from).collect();
        let decay = |x: f64| 16.24 * (-0.2157 * x).exp() + 4.21;
        // residuals from about 1e-3 to 1e-13 of the values, and data far from zero
        for (base, spread) in
            (3..=13)
                .map(|e| (0.0, 0.1f64.powi(e)))
                .chain([(1e7, 0.1), (1e8, 0.1), (1e9, 0.1), (1.7e12, 0.1)])
        {
            for seed in 0..40 {
                let y: Vec<f64> = x
                    .iter()
                    .enumerate()
                    .map(|(i, x)| base + decay(*x) + spread * noise(i + 15 * seed))
                    .collect();
                let f = run(
                    "a * exp(-b * x) + c",
                    &["a", "b", "c"],
                    &[17.9, 0.19, base + 4.2],
                    &x,
                    &y,
                );
                let f = f.unwrap_or_else(|e| panic!("{base} {spread} {seed}: {e}"));
                assert!(
                    (f.params[1] - 0.2157).abs() < 0.3 * spread + 1e-9,
                    "{base} {spread}: {f:?}"
                );
            }
        }
    }

    #[test]
    fn a_failed_search_is_never_an_answer() {
        // BoxBOD's runaway again, where its residuals are tiny beside the values
        let x = [1.0, 2.0, 3.0, 5.0, 7.0, 10.0];
        let y = [109.0, 149.0, 149.0, 191.0, 213.0, 224.0].map(|v| v + 1.7e12);
        assert!(run("1.7e12 + a * (1 - exp(-b * x))", &["a", "b"], &[1.0, 1.0], &x, &y).is_err());
        // a step has no best sigmoid: a steeper one is always better
        let x: Vec<f64> = (0..12).map(f64::from).collect();
        let y: Vec<f64> = x.iter().map(|x| f64::from(u8::from(*x > 5.0))).collect();
        assert!(run("1 / (1 + exp(b - c * x))", &["b", "c"], &[1.0, 1.0], &x, &y).is_err());
        // however the points lie, and whatever the step's height
        let steps: [(&[f64], usize, &[f64]); 2] = [
            (&[1.7, 2.8, 4.4, 4.8, 6.5, 7.9, 9.0, 9.1], 6, &[2.0, 10.293]),
            (&[4.9, 5.7, 5.7, 7.2, 7.5, 9.9], 3, &[2.0, 7.0]),
        ];
        for (x, zeros, start) in steps {
            let y: Vec<f64> = (0..x.len()).map(|i| f64::from(u8::from(i >= zeros))).collect();
            let f = run("1 / (1 + exp(-b * (x - m)))", &["b", "m"], start, x, &y);
            assert!(f.is_err(), "{f:?}");
        }
        for n in 6..20 {
            for middle in 2..n - 2 {
                let x: Vec<f64> = (1..=n).map(f64::from).collect();
                let y: Vec<f64> = x
                    .iter()
                    .map(|x| if *x > f64::from(middle) { 120.0 } else { 20.0 })
                    .collect();
                let start = [15.0, 90.0, 2.0, f64::from(middle) + 0.3];
                let f = run("c + a / (1 + exp(-b * (x - m)))", &["c", "a", "b", "m"], &start, &x, &y);
                assert!(f.is_err(), "{n} {middle}: {f:?}");
            }
        }
        // the worst phase has a slope of 0 too, but the search goes on to the best
        let x: Vec<f64> = (0..20).map(|i| f64::from(i) * std::f64::consts::PI / 10.0).collect();
        let y: Vec<f64> = x.iter().map(|x| x.sin()).collect();
        let f = run("sin(x + p)", &["p"], &[std::f64::consts::PI], &x, &y).unwrap();
        assert!(
            (f.params[0] / std::f64::consts::PI)
                .rem_euclid(2.0)
                .min(2.0 - (f.params[0] / std::f64::consts::PI).rem_euclid(2.0))
                < 1e-7,
            "{f:?}"
        );
    }

    #[test]
    fn slopes_survive_overflow_and_zero() {
        // exp overflows far from the middle, where the curve is flat
        let x: Vec<f64> = (0..2000).map(|i| f64::from(i) * 2.0).collect();
        let y: Vec<f64> = x
            .iter()
            .enumerate()
            .map(|(i, x)| 8.0 / (1.0 + (-0.5 * (x - 1500.0)).exp()) + 0.1 * noise(i))
            .collect();
        let f = run(
            "a / (1 + exp(-c * (x - m)))",
            &["a", "c", "m"],
            &[8.0, 0.5, 1500.0],
            &x,
            &y,
        )
        .unwrap();
        assert!(
            (f.params[0] - 8.0).abs() < 0.02 && (f.params[2] - 1500.0).abs() < 0.2,
            "{f:?}"
        );
        // a power at x = 0; SciPy gives the same
        let f = run(
            "a * x^b",
            &["a", "b"],
            &[1.0, 1.0],
            &[0.0, 1.0, 2.0, 3.0, 4.0],
            &[0.0, 2.1, 3.1, 4.2, 4.9],
        )
        .unwrap();
        assert!(
            [
                2.065673098215658,
                0.62712898610298,
                0.060551650849248496,
                0.025774718937734486
            ]
            .iter()
            .zip([f.params[0], f.params[1], f.errors[0], f.errors[1]])
            .all(|(w, g)| (g / w - 1.0).abs() < 1e-6),
            "{f:?}"
        );
        // a constant to the power 0, with 0 inside
        assert_eq!(at("(a - 2)^0 * a").unwrap()[..2], [2.0, 1.0]);
    }

    #[test]
    fn extreme_values_are_errors_not_infinite_results() {
        let e = run("a * x", &["a"], &[1e306], &[2e-9; 3], &[1e300, -1e300, 0.03e300]).unwrap_err();
        assert!(e.contains("too large or too small"), "{e}");
    }

    #[test]
    fn similar_columns_are_still_told_apart() {
        // years and their squares are nearly the same shape; NumPy gives the slope at 2002
        let x = [2000.0, 2001.0, 2002.0, 2003.0, 2004.0];
        let f = run(
            "a + b * x + c * x^2",
            &["a", "b", "c"],
            &[0.0; 3],
            &x,
            &[1.0, 3.0, 4.0, 8.0, 9.0],
        )
        .unwrap();
        assert!((f.params[1] + 2.0 * f.params[2] * 2002.0 - 2.1).abs() < 1e-6, "{f:?}");
    }

    #[test]
    fn exact_data_with_a_zero_or_a_bend_fits() {
        let x: Vec<f64> = (0..20).map(f64::from).collect();
        let y: Vec<f64> = x.iter().map(|x| 0.1 * x).collect();
        let f = run("a + b * x", &["a", "b"], &[1.0, 1.0], &x, &y).unwrap();
        assert!(f.params[0].abs() < 1e-12 && (f.params[1] - 0.1).abs() < 1e-12, "{f:?}");
        let x: Vec<f64> = (-5..=9).map(f64::from).collect();
        for (bend, base) in [(7.0, 0.0), (0.0, 0.0), (0.0, 3.0), (0.0, 100.0), (4.0, 1e6), (0.0, 1e9)] {
            let y: Vec<f64> = x.iter().map(|x| base + 2.0 * (x - bend).abs()).collect();
            let f = run(
                "c + a * abs(x - m)",
                &["c", "a", "m"],
                &[base + 1.0, 1.5, bend + 0.4],
                &x,
                &y,
            );
            let f = f.unwrap_or_else(|e| panic!("{bend} {base}: {e}"));
            assert!((f.params[2] - bend).abs() < 1e-6, "{bend} {base}: {f:?}");
        }
    }

    #[test]
    fn unsettled_parameters_are_errors() {
        let (x, y) = ([1.0, 2.0, 3.0, 4.0], [2.1, 3.9, 6.2, 7.8]);
        let e = run("a * b * x", &["a", "b"], &[1.0, 1.0], &x, &y).unwrap_err();
        assert!(e.contains("can't settle"), "{e}");
        let e = run("a * x + b * 0", &["a", "b"], &[1.0, 1.0], &x, &y).unwrap_err();
        assert!(e.contains("\"b\": changing it"), "{e}");
        let e = run("a / (x - 2) + b", &["a", "b"], &[1.0, 1.0], &x, &y).unwrap_err();
        assert!(e.contains("where x = 2"), "{e}");
    }
}
