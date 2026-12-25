//! Typst plugin: parses CSV into typed columns, and fits curves (`fit.rs`).
//!
//! The parsing rules must stay identical to the pure-Typst engine in
//! `src/load.typ`, which uses these regexes (`[0-9]`, not `\d`, because `\d`
//! also matches non-ASCII digits):
//!
//! | kind     | rule                                                           |
//! |----------|----------------------------------------------------------------|
//! | int      | `^[+-]?[0-9]{1,18}$`                                           |
//! | float    | `^[+-]?([0-9]+\.?[0-9]*\|\.[0-9]+)([eE][+-]?[0-9]+)?$`         |
//! | bool     | `true`, `TRUE`, `True`, `false`, `FALSE`, `False`              |
//! | date     | `YYYY-MM-DD`, a real calendar date                             |
//! | datetime | `YYYY-MM-DD[T ]HH:MM:SS` (valid ranges), or a date (midnight)  |
//! | str      | anything                                                       |
//!
//! Options change the rules the same way in both engines:
//! - `trim`: fields and header names lose surrounding Unicode whitespace
//!   (`str::trim`, which Typst's `str.trim()` also uses) before anything else.
//! - `thousands`: a separator that may group the integer part of an int or float in
//!   threes (`^([+-]?[0-9]{1,3}(S[0-9]{3})+)([DeE].*)?$`, `D` the decimal separator); a
//!   matching value loses its separators before the number rules apply.
//! - `decimal`: the decimal separator (default `.`). When it isn't `.`, it becomes `.`
//!   before the number rules apply, and a value that has a `.` of its own is no number.
//! - `date-format`: Typst-style components `[year]` (4 digits), `[month]`, `[day]`,
//!   `[hour]`, `[minute]`, `[second]` (1 or 2 digits, or exactly 2 before another
//!   component or a digit) and literal text. A value it matches (and that is a real
//!   date and time) is a date, or a datetime when the format has a time; anything else
//!   falls back to the ISO rules.
//!
//! Row numbers in error messages count the header as row 1 and skip blank
//! lines, because Typst's `csv()` gives the Typst engine no line positions.

mod fit;

use ciborium::Value;
use std::borrow::Cow;
#[cfg(target_arch = "wasm32")]
use wasm_minimal_protocol::*;

#[cfg(target_arch = "wasm32")]
initiate_protocol!();

/// The exported entry point: `parse_csv` with errors prefixed like every other bamboo error.
#[cfg(target_arch = "wasm32")]
#[wasm_func]
pub fn read_csv(data: &[u8], opts: &[u8]) -> Result<Vec<u8>, String> {
    parse_csv(data, opts).map_err(|e| format!("bamboo.read-csv: {e}"))
}

/// Fits a curve. Input and output are CBOR: `[[formula, columns, parameters, constants], y]`,
/// where the last three are arrays of name and value pairs and the parameters' values are the
/// starting ones, gives `[parameters, their standard errors, sigma]`.
#[cfg_attr(target_arch = "wasm32", wasm_func)]
pub fn fit_curve(input: &[u8]) -> Result<Vec<u8>, String> {
    let (curve, y): (Curve, Vec<f64>) = decode(input)?;
    let f = curve
        .with(|model, names, cols, start| fit::fit(model, names, cols, &y, start))
        .map_err(|e| format!("bamboo.fit: {e}"))?;
    encode(&(f.params, f.errors, f.sigma))
}

/// A curve's values: `[curve as in fit_curve, number of rows]` gives an array of numbers, NaN
/// where the curve has no value.
#[cfg_attr(target_arch = "wasm32", wasm_func)]
pub fn curve_values(input: &[u8]) -> Result<Vec<u8>, String> {
    let (curve, n): (Curve, usize) = decode(input)?;
    encode(&curve.with(|model, _, cols, params| Ok(model.values(cols, n, params)))?)
}

type Named<T> = Vec<(String, T)>;

/// A formula, and its columns, parameters and constants by name.
#[derive(serde::Deserialize)]
struct Curve(String, Named<Vec<f64>>, Named<f64>, Named<f64>);

impl Curve {
    fn with<T>(
        self,
        f: impl FnOnce(&fit::Model, &fit::Names, &[Vec<f64>], &[f64]) -> Result<T, String>,
    ) -> Result<T, String> {
        let Curve(src, cols, params, constants) = self;
        let (col_names, cols): (Vec<_>, Vec<_>) = cols.into_iter().unzip();
        let (param_names, params): (Vec<_>, Vec<_>) = params.into_iter().unzip();
        let names = fit::Names {
            cols: &col_names,
            params: &param_names,
            constants: &constants,
        };
        f(&fit::Model::parse(&src, &names)?, &names, &cols, &params)
    }
}

fn decode<T: serde::de::DeserializeOwned>(input: &[u8]) -> Result<T, String> {
    ciborium::from_reader(input).map_err(|e| e.to_string())
}

fn encode<T: serde::Serialize>(value: &T) -> Result<Vec<u8>, String> {
    let mut out = Vec::new();
    ciborium::into_writer(value, &mut out).map_err(|e| e.to_string())?;
    Ok(out)
}

/// Column kinds, in inference order: the first kind every present value parses as wins.
#[derive(Clone, Copy, PartialEq, Debug)]
enum Kind {
    Int,
    Float,
    Bool,
    Date,
    Datetime,
    Str,
}

const INFERENCE_ORDER: [Kind; 6] = [
    Kind::Int,
    Kind::Float,
    Kind::Bool,
    Kind::Date,
    Kind::Datetime,
    Kind::Str,
];

impl Kind {
    fn name(self) -> &'static str {
        match self {
            Kind::Int => "int",
            Kind::Float => "float",
            Kind::Bool => "bool",
            Kind::Date => "date",
            Kind::Datetime => "datetime",
            Kind::Str => "str",
        }
    }

    fn from_name(name: &str) -> Option<Kind> {
        INFERENCE_ORDER.into_iter().find(|k| k.name() == name)
    }
}

/// Pre-filter for the float rule. Combined with `str::parse::<f64>`, whose grammar
/// accepts exactly the float regex over this character set, it implements that rule
/// (checked on every short string by `number_rules_match_the_typst_regexes`).
fn looks_numeric(s: &str) -> bool {
    s.bytes()
        .all(|b| b.is_ascii_digit() || matches!(b, b'-' | b'+' | b'.' | b'e' | b'E'))
        && s.bytes().any(|b| b.is_ascii_digit())
}

/// The int rule. Longer integers are read as floats (Typst's `int()` errors past i64).
fn looks_int(s: &str) -> bool {
    let body = s.strip_prefix(['+', '-']).unwrap_or(s);
    !body.is_empty() && body.len() <= 18 && body.bytes().all(|b| b.is_ascii_digit())
}

fn digits(s: &[u8]) -> Option<i64> {
    if s.is_empty() || !s.iter().all(u8::is_ascii_digit) {
        return None;
    }
    Some(s.iter().fold(0, |n, d| n * 10 + i64::from(d - b'0')))
}

fn is_leap(y: i64) -> bool {
    (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
}

/// Days since 1970-01-01 for a `YYYY-MM-DD` string, if it is a real calendar date.
fn parse_date(s: &[u8]) -> Option<i64> {
    if s.len() != 10 || s[4] != b'-' || s[7] != b'-' {
        return None;
    }
    days_from_civil(digits(&s[0..4])?, digits(&s[5..7])?, digits(&s[8..10])?)
}

/// Days since 1970-01-01, if `y-m-d` is a real calendar date.
fn days_from_civil(y: i64, m: i64, d: i64) -> Option<i64> {
    let month_len = [
        31,
        if is_leap(y) { 29 } else { 28 },
        31,
        30,
        31,
        30,
        31,
        31,
        30,
        31,
        30,
        31,
    ];
    if !(1..=12).contains(&m) || d < 1 || d > month_len[(m - 1) as usize] {
        return None;
    }
    // Howard Hinnant's days_from_civil.
    let y = if m <= 2 { y - 1 } else { y };
    let era = y.div_euclid(400);
    let yoe = y - era * 400;
    let doy = (153 * ((m + 9) % 12) + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    Some(era * 146_097 + doe - 719_468)
}

/// Seconds since 1970-01-01T00:00:00 for `YYYY-MM-DD[T ]HH:MM:SS`.
fn parse_datetime(s: &[u8]) -> Option<i64> {
    if s.len() != 19 || !matches!(s[10], b'T' | b' ') || s[13] != b':' || s[16] != b':' {
        return None;
    }
    let days = parse_date(&s[..10])?;
    let (h, mi, sec) = (digits(&s[11..13])?, digits(&s[14..16])?, digits(&s[17..19])?);
    if h > 23 || mi > 59 || sec > 59 {
        return None;
    }
    Some(days * 86_400 + h * 3600 + mi * 60 + sec)
}

/// `s` without its thousands separators, when they group the integer part in threes;
/// otherwise `s` as it is (and a separator left in it fails the number rules).
fn strip_thousands(s: &str, sep: char, decimal: char) -> Cow<'_, str> {
    if !s.contains(sep) {
        return Cow::Borrowed(s);
    }
    let sign = if s.starts_with(['+', '-']) { 1 } else { 0 };
    let lead = s[sign..].bytes().take_while(u8::is_ascii_digit).count();
    if !(1..=3).contains(&lead) {
        return Cow::Borrowed(s);
    }
    let mut out = s[..sign + lead].to_owned();
    let mut rest = &s[sign + lead..];
    while let Some(r) = rest.strip_prefix(sep) {
        if r.len() < 3 || !r.as_bytes()[..3].iter().all(u8::is_ascii_digit) {
            return Cow::Borrowed(s);
        }
        out.push_str(&r[..3]);
        rest = &r[3..];
    }
    if out.len() == sign + lead || !(rest.is_empty() || rest.starts_with([decimal, 'e', 'E'])) {
        return Cow::Borrowed(s);
    }
    out.push_str(rest);
    Cow::Owned(out)
}

/// A `date-format` component; its value is its index into a matched `[i64; 6]`.
#[derive(Clone, Copy, PartialEq, Debug)]
enum Part {
    Year,
    Month,
    Day,
    Hour,
    Minute,
    Second,
}

#[derive(Debug)]
enum Item {
    Lit(String),
    Num(Part, usize, usize),
}

#[derive(Debug)]
struct DateFormat {
    items: Vec<Item>,
    time: bool,
}

/// Parses a `date-format`; `read-csv` has already checked it, so errors here are terse.
fn parse_format(f: &str) -> Result<DateFormat, String> {
    let bad = || format!("invalid date-format `{f}`");
    let mut items = Vec::new();
    let mut rest = f;
    while !rest.is_empty() {
        if let Some(r) = rest.strip_prefix('[') {
            let end = r.find(']').ok_or_else(bad)?;
            let part = match &r[..end] {
                "year" => Part::Year,
                "month" => Part::Month,
                "day" => Part::Day,
                "hour" => Part::Hour,
                "minute" => Part::Minute,
                "second" => Part::Second,
                _ => return Err(bad()),
            };
            items.push(Item::Num(
                part,
                if part == Part::Year { 4 } else { 1 },
                if part == Part::Year { 4 } else { 2 },
            ));
            rest = &r[end + 1..];
        } else {
            let end = rest.find('[').unwrap_or(rest.len());
            items.push(Item::Lit(rest[..end].to_owned()));
            rest = &rest[end..];
        }
    }
    // a 1–2 digit component right before another one or a digit takes exactly 2 digits
    for i in 0..items.len() {
        let fixed = match items.get(i + 1) {
            Some(Item::Num(..)) => true,
            Some(Item::Lit(l)) => l.starts_with(|c: char| c.is_ascii_digit()),
            None => false,
        };
        if let Item::Num(p, min, _) = &mut items[i]
            && *p != Part::Year
            && fixed
        {
            *min = 2;
        }
    }
    let count = |p: Part| {
        items
            .iter()
            .filter(|it| matches!(it, Item::Num(q, ..) if *q == p))
            .count()
    };
    let parts = [
        Part::Year,
        Part::Month,
        Part::Day,
        Part::Hour,
        Part::Minute,
        Part::Second,
    ]
    .map(count);
    if parts[..3] != [1, 1, 1] || parts[3..].iter().any(|&n| n > 1) || (parts[4] > parts[3]) || (parts[5] > parts[4]) {
        return Err(bad());
    }
    Ok(DateFormat {
        time: parts[3] == 1,
        items,
    })
}

/// The components of `s` if it has the shape of `f` (calendar not yet checked).
fn match_format(f: &DateFormat, s: &str) -> Option<[i64; 6]> {
    let mut v = [0i64; 6];
    let mut rest = s;
    for item in &f.items {
        match item {
            Item::Lit(l) => rest = rest.strip_prefix(l.as_str())?,
            Item::Num(p, min, max) => {
                let n = rest.bytes().take(*max).take_while(u8::is_ascii_digit).count();
                if n < *min {
                    return None;
                }
                v[*p as usize] = digits(&rest.as_bytes()[..n])?;
                rest = &rest[n..];
            }
        }
    }
    rest.is_empty().then_some(v)
}

/// Seconds since the epoch (or days, for a format without a time) if `s` matches `f`.
fn parse_formatted(f: &DateFormat, s: &str) -> Option<i64> {
    let v = match_format(f, s)?;
    if v[3] > 23 || v[4] > 59 || v[5] > 59 {
        return None;
    }
    let days = days_from_civil(v[0], v[1], v[2])?;
    Some(if f.time {
        days * 86_400 + v[3] * 3600 + v[4] * 60 + v[5]
    } else {
        days
    })
}

/// `s` as the number rules read it: without thousands separators, and with the decimal
/// separator as a point (a point of its own then makes it no number).
fn number_text<'a>(s: &'a str, o: &Rules) -> Option<Cow<'a, str>> {
    let s = match o.thousands {
        Some(sep) => strip_thousands(s, sep, o.decimal),
        None => Cow::Borrowed(s),
    };
    if o.decimal == '.' {
        return Some(s);
    }
    if s.contains('.') {
        return None;
    }
    Some(Cow::Owned(s.replace(o.decimal, ".")))
}

/// Dates and datetimes travel as day/second offsets from the epoch; Typst rebuilds them.
/// Floats out of range become ±infinity or 0.0, as Typst's `float()` does.
fn parse_as(s: &str, kind: Kind, o: &Rules) -> Option<Value> {
    // only dates and datetimes try the format
    let fmt = || o.date_format.as_ref().and_then(|f| Some((f, parse_formatted(f, s)?)));
    Some(match kind {
        Kind::Int => {
            let s = number_text(s, o)?;
            if !looks_int(&s) {
                return None;
            }
            Value::Integer(s.parse::<i64>().ok()?.into())
        }
        Kind::Float => {
            let s = number_text(s, o)?;
            if !looks_numeric(&s) {
                return None;
            }
            Value::Float(s.parse::<f64>().ok()?)
        }
        Kind::Bool => Value::Bool(match s {
            "true" | "TRUE" | "True" => true,
            "false" | "FALSE" | "False" => false,
            _ => return None,
        }),
        Kind::Date => match fmt() {
            Some((f, days)) if !f.time => Value::Integer(days.into()),
            _ => Value::Integer(parse_date(s.as_bytes())?.into()),
        },
        // A datetime column may mix in plain dates (read as midnight).
        Kind::Datetime => match fmt() {
            Some((f, v)) => Value::Integer((if f.time { v } else { v * 86_400 }).into()),
            None => {
                let b = s.as_bytes();
                Value::Integer(parse_datetime(b).or_else(|| Some(parse_date(b)? * 86_400))?.into())
            }
        },
        Kind::Str => Value::Text(s.to_owned()),
    })
}

fn infer(values: &[Option<&str>], o: &Rules) -> Kind {
    if values.iter().all(Option::is_none) {
        return Kind::Str;
    }
    // `Str` always matches, so it is the fallback rather than a candidate to test.
    INFERENCE_ORDER[..INFERENCE_ORDER.len() - 1]
        .iter()
        .copied()
        .find(|&k| values.iter().flatten().all(|s| parse_as(s, k, o).is_some()))
        .unwrap_or(Kind::Str)
}

/// The options that change how values are read.
struct Rules {
    thousands: Option<char>,
    decimal: char,
    date_format: Option<DateFormat>,
}

impl Default for Rules {
    fn default() -> Self {
        Rules {
            thousands: None,
            decimal: '.',
            date_format: None,
        }
    }
}

/// A one-character option, if it is one that numbers can't be confused with.
fn separator(name: &str, v: Value) -> Result<char, String> {
    let bad = || format!("{name} must be a single character other than a digit, a sign or e");
    let t = v.into_text().map_err(|_| bad())?;
    let mut cs = t.chars();
    match (cs.next(), cs.next()) {
        (Some(c), None) if !(c.is_ascii_digit() || matches!(c, '+' | '-' | 'e' | 'E')) => Ok(c),
        _ => Err(bad()),
    }
}

struct Opts {
    delimiter: u8,
    na: Vec<String>,
    types: Vec<(String, Kind)>,
    trim: bool,
    rules: Rules,
}

fn read_opts(bytes: &[u8]) -> Result<Opts, String> {
    let mut opts = Opts {
        delimiter: b',',
        na: vec![String::new(), "NA".into()],
        types: Vec::new(),
        trim: false,
        rules: Rules::default(),
    };
    if bytes.is_empty() {
        return Ok(opts);
    }
    let mut rest = bytes;
    let value: Value = ciborium::from_reader(&mut rest).map_err(|e| format!("invalid options: {e}"))?;
    if !rest.is_empty() {
        return Err("invalid options: unexpected bytes after the options value".into());
    }
    let Value::Map(entries) = value else {
        return Err("options must be a dictionary".into());
    };
    for (k, v) in entries {
        match (k.as_text(), v) {
            (Some("delimiter"), Value::Text(d)) if d.len() == 1 && !matches!(d.as_bytes()[0], b'"' | b'\n' | b'\r') => {
                opts.delimiter = d.as_bytes()[0];
            }
            (Some("delimiter"), _) => {
                return Err("delimiter must be a single ASCII character other than a quote or line break".into());
            }
            (Some("na"), Value::Array(tokens)) => {
                opts.na = tokens
                    .into_iter()
                    .map(|t| t.into_text().map_err(|_| "na tokens must be strings".to_string()))
                    .collect::<Result<_, _>>()?;
            }
            (Some("na"), _) => return Err("na must be an array of strings".into()),
            (Some("types"), Value::Map(pairs)) => {
                for (name, kind) in pairs {
                    let (Some(name), Some(kind_name)) = (name.as_text(), kind.as_text()) else {
                        return Err("types must map column names to type names".into());
                    };
                    let kind = Kind::from_name(kind_name)
                        .ok_or_else(|| format!("unknown type `{kind_name}` for column `{name}`"))?;
                    opts.types.push((name.to_owned(), kind));
                }
            }
            (Some("types"), _) => return Err("types must be a dictionary".into()),
            (Some("trim"), Value::Bool(b)) => opts.trim = b,
            (Some("trim"), _) => return Err("trim must be true or false".into()),
            (Some("thousands"), Value::Null) => opts.rules.thousands = None,
            (Some("thousands"), v) => opts.rules.thousands = Some(separator("thousands", v)?),
            (Some("decimal"), v) => opts.rules.decimal = separator("decimal", v)?,
            (Some("date-format"), Value::Null) => opts.rules.date_format = None,
            (Some("date-format"), Value::Text(f)) => opts.rules.date_format = Some(parse_format(&f)?),
            (Some("date-format"), _) => return Err("date-format must be a string".into()),
            (Some(other), _) => return Err(format!("unknown option `{other}`")),
            (None, _) => return Err("option keys must be strings".into()),
        }
    }
    if opts.rules.thousands == Some(opts.rules.decimal) {
        return Err("thousands and decimal must differ".into());
    }
    Ok(opts)
}

/// Appends a CBOR header (major type and length) to `buf`.
fn write_header(buf: &mut Vec<u8>, major: u8, len: usize) {
    let m = major << 5;
    match len {
        0..=23 => buf.push(m | len as u8),
        24..=0xff => buf.extend([m | 24, len as u8]),
        0x100..=0xffff => {
            buf.push(m | 25);
            buf.extend((len as u16).to_be_bytes());
        }
        0x1_0000..=0xffff_ffff => {
            buf.push(m | 26);
            buf.extend((len as u32).to_be_bytes());
        }
        _ => {
            buf.push(m | 27);
            buf.extend((len as u64).to_be_bytes());
        }
    }
}

fn write_value(buf: &mut Vec<u8>, value: &Value) -> Result<(), String> {
    ciborium::into_writer(value, buf).map_err(|e| e.to_string())
}

/// A csv error in the row numbering `read-csv` uses (the header is row 1). A row with the
/// wrong number of fields usually has an extra delimiter or a quote that isn't closed.
fn record_error(e: &csv::Error) -> String {
    match e.kind() {
        csv::ErrorKind::UnequalLengths { pos, expected_len, len } => {
            let row = pos
                .as_ref()
                .map_or(String::new(), |p| format!("row {} ", p.record() + 1));
            format!(
                "{row}has {len} field{}, but the header has {expected_len} (look for an extra delimiter, or a quote that isn't closed)",
                if *len == 1 { "" } else { "s" }
            )
        }
        _ => e.to_string(),
    }
}

/// Parse CSV (with a header row) into typed columns.
///
/// Options (CBOR dict, all optional): `delimiter`, `na` (tokens meaning missing),
/// `types` (column name -> "int" | "float" | "bool" | "date" | "datetime" | "str"),
/// `trim`, `thousands`, `decimal` and `date-format` (see the module docs).
/// Returns CBOR `{names: [str], cols: [[value]], types: [str]}` with `null` for missing values.
pub fn parse_csv(data: &[u8], opts: &[u8]) -> Result<Vec<u8>, String> {
    let opts = read_opts(opts)?;
    let mut reader = csv::ReaderBuilder::new().delimiter(opts.delimiter).from_reader(data);
    let names: Vec<String> = reader
        .headers()
        .map_err(|e| e.to_string())?
        .iter()
        .map(|h| if opts.trim { h.trim() } else { h }.to_owned())
        .collect();

    // All field text goes into one buffer, with one end offset per field (about
    // 4 bytes of overhead each), reading into a single reused record: peak memory
    // stays close to the input size. The reader is strict, so every record has
    // `ncols` fields; a row with too few or too many is reported by its row number
    // (see `record_error`), other csv errors are passed through.
    // Forced types for unknown columns are ignored here: `read-csv` reports them
    // after both engines finish, so the two engines fail in the same order.
    let ncols = names.len();
    let mut text = String::with_capacity(data.len());
    let mut ends: Vec<usize> = Vec::new();
    let mut nrows = 0;
    let mut record = csv::StringRecord::new();
    while reader.read_record(&mut record).map_err(|e| record_error(&e))? {
        for field in record.iter() {
            text.push_str(if opts.trim { field.trim() } else { field });
            ends.push(text.len());
        }
        nrows += 1;
    }
    let field = |i: usize, j: usize| {
        let k = i * ncols + j;
        &text[if k == 0 { 0 } else { ends[k - 1] }..ends[k]]
    };

    // Values are encoded as they are parsed, so no typed column is held in memory.
    // Key order doesn't matter: Typst reads the dict by name.
    let mut buf = Vec::with_capacity(data.len() + data.len() / 4);
    write_header(&mut buf, 5, 3);
    write_value(&mut buf, &Value::Text("names".into()))?;
    write_value(
        &mut buf,
        &Value::Array(names.iter().cloned().map(Value::Text).collect()),
    )?;
    write_value(&mut buf, &Value::Text("cols".into()))?;
    write_header(&mut buf, 4, ncols);
    let mut types = Vec::with_capacity(ncols);
    for (j, name) in names.iter().enumerate() {
        let view: Vec<Option<&str>> = (0..nrows)
            .map(|i| Some(field(i, j)).filter(|f| !opts.na.iter().any(|t| t == f)))
            .collect();
        let forced = opts.types.iter().find(|(n, _)| n == name).map(|(_, k)| *k);
        let kind = forced.unwrap_or_else(|| infer(&view, &opts.rules));
        write_header(&mut buf, 4, view.len());
        for (i, v) in view.iter().enumerate() {
            match v {
                None => write_value(&mut buf, &Value::Null)?,
                // text is written as is, without building a Value first
                Some(s) if kind == Kind::Str => {
                    write_header(&mut buf, 3, s.len());
                    buf.extend_from_slice(s.as_bytes());
                }
                Some(s) => write_value(
                    &mut buf,
                    &parse_as(s, kind, &opts.rules).ok_or_else(|| {
                        format!(
                            "column {name:?}, row {}: cannot read {s:?} as {} (give the column another type in schema, or add the value to na)",
                            i + 2,
                            kind.name()
                        )
                    })?,
                )?,
            }
        }
        types.push(Value::Text(kind.name().into()));
    }
    write_value(&mut buf, &Value::Text("types".into()))?;
    write_value(&mut buf, &Value::Array(types))?;
    Ok(buf)
}

#[cfg(test)]
mod tests {
    use super::*;

    type Parsed = Vec<(String, String, Vec<Value>)>;

    fn encode(v: &Value) -> Vec<u8> {
        let mut o = Vec::new();
        ciborium::into_writer(v, &mut o).unwrap();
        o
    }

    fn parse(csv: &str, opts: Value) -> Result<Parsed, String> {
        let out = parse_csv(csv.as_bytes(), &encode(&opts))?;
        let v: Value = ciborium::from_reader(out.as_slice()).unwrap();
        let get = |key: &str| {
            v.as_map()
                .unwrap()
                .iter()
                .find(|(k, _)| k.as_text() == Some(key))
                .unwrap()
                .1
                .clone()
        };
        let text = |v: &Value| v.as_text().unwrap().to_owned();
        let names = get("names").as_array().unwrap().iter().map(text).collect::<Vec<_>>();
        let types = get("types").as_array().unwrap().iter().map(text).collect::<Vec<_>>();
        let cols = get("cols")
            .as_array()
            .unwrap()
            .iter()
            .map(|c| c.as_array().unwrap().clone())
            .collect::<Vec<_>>();
        assert_eq!((names.len(), types.len()), (cols.len(), cols.len()));
        Ok(names
            .into_iter()
            .zip(types)
            .zip(cols)
            .map(|((n, t), c)| (n, t, c))
            .collect())
    }

    fn no_opts() -> Value {
        Value::Map(vec![])
    }

    fn opt(key: &str, value: Value) -> Value {
        Value::Map(vec![(key.into(), value)])
    }

    fn kinds(cols: &Parsed) -> Vec<&str> {
        cols.iter().map(|c| c.1.as_str()).collect()
    }

    #[test]
    fn infers_types_and_missing_values() {
        let csv = "id,price,ok,name,word,empty,big\n1,2.5,true,a,inf,,1234567890123456789\n2,NA,false,,-inf,NA,1\n";
        let cols = parse(csv, no_opts()).unwrap();
        assert_eq!(kinds(&cols), ["int", "float", "bool", "str", "str", "str", "float"]);
        assert_eq!(cols[1].2[1], Value::Null);
    }

    #[test]
    fn non_ascii_digits_are_text() {
        let cols = parse("n\n١٢\n", no_opts()).unwrap();
        assert_eq!(cols[0].1, "str");
    }

    #[test]
    fn out_of_range_floats_saturate() {
        let cols = parse("x\n1e400\n1e-400\n", no_opts()).unwrap();
        assert_eq!(cols[0].2, [Value::Float(f64::INFINITY), Value::Float(0.0)]);
    }

    /// Compares the plugin's int/float acceptance with the documented regexes
    /// on every string of up to 5 characters over the relevant alphabet.
    #[test]
    fn number_rules_match_the_typst_regexes() {
        let int_re = regex::Regex::new(r"^[+-]?[0-9]{1,18}$").unwrap();
        let float_re = regex::Regex::new(r"^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?$").unwrap();
        let alphabet = ['0', '7', '.', 'e', 'E', '+', '-', 'a'];
        let mut words = vec![String::new()];
        for _ in 0..5 {
            words = words
                .iter()
                .flat_map(|w| alphabet.iter().map(move |c| format!("{w}{c}")))
                .collect();
            for w in &words {
                assert_eq!(
                    parse_as(w, Kind::Int, &no_rules()).is_some(),
                    int_re.is_match(w),
                    "int: {w:?}"
                );
                assert_eq!(
                    parse_as(w, Kind::Float, &no_rules()).is_some(),
                    float_re.is_match(w),
                    "float: {w:?}"
                );
            }
        }
        for w in [
            "123456789012345678",
            "1234567890123456789",
            "1.",
            ".5",
            "1.e5",
            "+.5",
            "e5",
            ".",
            "1e",
        ] {
            assert_eq!(
                parse_as(w, Kind::Int, &no_rules()).is_some(),
                int_re.is_match(w),
                "int: {w:?}"
            );
            assert_eq!(
                parse_as(w, Kind::Float, &no_rules()).is_some(),
                float_re.is_match(w),
                "float: {w:?}"
            );
        }
    }

    fn no_rules() -> Rules {
        Rules::default()
    }

    /// The thousands rule against its documented regex, on every short string over
    /// an alphabet with the separator, digits and the other number characters.
    #[test]
    fn thousands_rule_matches_the_typst_regex() {
        for (sep, dec) in [(',', '.'), ('.', ',')] {
            let pattern = format!(r"^([+-]?[0-9]{{1,3}}(?:\{sep}[0-9]{{3}})+)((?:\{dec}|[eE]).*)?$");
            let re = regex::Regex::new(&pattern).unwrap();
            let alphabet = ['1', '0', ',', '.', 'e', '-', 'a'];
            let mut words = vec![String::new()];
            for _ in 0..7 {
                words = words
                    .iter()
                    .flat_map(|w| alphabet.iter().map(move |c| format!("{w}{c}")))
                    .collect();
                for w in &words {
                    let want = match re.captures(w) {
                        Some(c) => format!("{}{}", c[1].replace(sep, ""), c.get(2).map_or("", |m| m.as_str())),
                        None => w.clone(),
                    };
                    assert_eq!(strip_thousands(w, sep, dec), want, "{sep} {dec} {w:?}");
                }
            }
        }
    }

    /// Date formats against the regex the Typst engine builds from them.
    #[test]
    fn date_formats_match_the_typst_regex() {
        for (fmt, re) in [
            ("[day]/[month]/[year]", r"^([0-9]{1,2})/([0-9]{1,2})/([0-9]{4})$"),
            ("[year][month][day]", r"^([0-9]{4})([0-9]{2})([0-9]{1,2})$"),
            ("[day][month]-[year]", r"^([0-9]{2})([0-9]{1,2})-([0-9]{4})$"),
        ] {
            let (re, f) = (regex::Regex::new(re).unwrap(), parse_format(fmt).unwrap());
            let alphabet = ['1', '0', '/', '-'];
            let mut words = vec![String::new()];
            for _ in 0..10 {
                words = words
                    .iter()
                    .flat_map(|w| alphabet.iter().map(move |c| format!("{w}{c}")))
                    .collect();
                for w in &words {
                    assert_eq!(match_format(&f, w).is_some(), re.is_match(w), "{fmt} {w:?}");
                }
            }
        }
    }

    #[test]
    fn read_options_trim_thousands_and_dates() {
        let opts = Value::Map(vec![
            ("trim".into(), true.into()),
            ("thousands".into(), ",".into()),
            ("date-format".into(), "[day]/[month]/[year]".into()),
        ]);
        let csv = " a , b ,c,d\n\"1,234\", x ,\"-12,345.5\",3/1/2024\n NA ,y,7,31/12/1999\n";
        let cols = parse(csv, opts).unwrap();
        assert_eq!(
            cols.iter().map(|c| c.0.as_str()).collect::<Vec<_>>(),
            ["a", "b", "c", "d"]
        );
        assert_eq!(kinds(&cols), ["int", "str", "float", "date"]);
        assert_eq!(cols[0].2, [Value::Integer(1234.into()), Value::Null]);
        assert_eq!(cols[2].2[0], Value::Float(-12345.5));
        assert_eq!(cols[3].2[0], Value::Integer(19_725.into()));
        // badly grouped numbers are text; a time in the format makes datetimes
        let opts = opt("thousands", ",".into());
        assert_eq!(kinds(&parse("a\n\"1,23\"\n", opts.clone()).unwrap()), ["str"]);
        assert_eq!(kinds(&parse("a\n\"1,234,5\"\n", opts).unwrap()), ["str"]);
        let fmt = opt("date-format", "[day]/[month]/[year] [hour]:[minute]".into());
        let cols = parse("t\n2/1/1970 0:01\n1970-01-01\n", fmt).unwrap();
        assert_eq!(cols[0].1, "datetime");
        assert_eq!(cols[0].2, [Value::Integer(86_460.into()), Value::Integer(0.into())]);
        let bad = parse("a\n", opt("date-format", "[month]/[day]".into()));
        assert!(bad.unwrap_err().contains("invalid date-format"));
        assert!(
            parse("a\n", opt("thousands", ".".into()))
                .unwrap_err()
                .contains("must differ")
        );
        assert!(parse("a\n", opt("trim", "yes".into())).unwrap_err().contains("trim"));
    }

    #[test]
    fn decimal_commas() {
        let opts = Value::Map(vec![("thousands".into(), ".".into()), ("decimal".into(), ",".into())]);
        let cols = parse("a;b;c;d\n1.234,5;1.234;2,0;1.5\n-0,25;7;3;x\n", {
            let Value::Map(mut m) = opts.clone() else {
                unreachable!()
            };
            m.push(("delimiter".into(), ";".into()));
            Value::Map(m)
        })
        .unwrap();
        assert_eq!(kinds(&cols), ["float", "int", "float", "str"]);
        assert_eq!(cols[0].2, [Value::Float(1234.5), Value::Float(-0.25)]);
        assert_eq!(cols[1].2[0], Value::Integer(1234.into()));
        // a point of its own is no number when the decimal separator is a comma
        let cols = parse("a\n\"1,5\"\n\"2.5\"\n", opt("decimal", ",".into())).unwrap();
        assert_eq!(kinds(&cols), ["str"]);
        assert!(parse("a\n", opts_both(",", ",")).unwrap_err().contains("must differ"));
        assert!(
            parse("a\n", opt("decimal", "1".into()))
                .unwrap_err()
                .contains("decimal must be")
        );
    }

    fn opts_both(t: &str, d: &str) -> Value {
        Value::Map(vec![("thousands".into(), t.into()), ("decimal".into(), d.into())])
    }

    #[test]
    fn dates_and_datetimes_become_epoch_offsets() {
        let cols = parse(
            "d,t\n1970-01-02,1970-01-01T00:01:05\n2024-02-29,2026-12-02 21:44:00\n",
            no_opts(),
        )
        .unwrap();
        assert_eq!(kinds(&cols), ["date", "datetime"]);
        assert_eq!(cols[0].2[0], Value::Integer(1.into()));
        assert_eq!(cols[0].2[1], Value::Integer(19_782.into()));
        assert_eq!(cols[1].2[0], Value::Integer(65.into()));
    }

    #[test]
    fn mixed_dates_and_datetimes_become_datetimes() {
        let cols = parse("t\n1970-01-02\n1970-01-01 00:00:07\n", no_opts()).unwrap();
        assert_eq!(cols[0].1, "datetime");
        assert_eq!(cols[0].2, [Value::Integer(86_400.into()), Value::Integer(7.into())]);
    }

    #[test]
    fn invalid_dates_and_times_stay_strings() {
        assert_eq!(parse("d\n2023-02-29\n2024-13-01\n", no_opts()).unwrap()[0].1, "str");
        assert_eq!(parse("t\n2024-01-01 24:00:00\n", no_opts()).unwrap()[0].1, "str");
        assert_eq!(parse("d\n0000-02-29\n9999-12-31\n", no_opts()).unwrap()[0].1, "date");
    }

    #[test]
    fn forced_types_keep_text_and_report_bad_values() {
        let types = |k: &str, v: &str| opt("types", Value::Map(vec![(k.into(), v.into())]));
        let cols = parse("zip\n007\n010\n", types("zip", "str")).unwrap();
        assert_eq!(cols[0].2[0], Value::Text("007".into()));
        let err = parse("n\n1\nx\n", types("n", "int")).unwrap_err();
        assert_eq!(
            err,
            "column \"n\", row 3: cannot read \"x\" as int (give the column another type in schema, or add the value to na)"
        );
        // unknown columns are reported by `read-csv`, after both engines run, and
        // don't affect the other columns
        assert_eq!(parse("s\nab\n", types("missing", "date")).unwrap()[0].1, "str");
        // missing values stay missing in a forced column
        let cols = parse("n\n1\nNA\n", types("n", "int")).unwrap();
        assert_eq!(cols[0].2, vec![Value::Integer(1.into()), Value::Null]);
        let err = parse("d\n2024-01-01 10:00:00\n", types("d", "date")).unwrap_err();
        assert_eq!(
            err,
            "column \"d\", row 2: cannot read \"2024-01-01 10:00:00\" as date (give the column another type in schema, or add the value to na)"
        );
        assert!(
            parse("n\n1\n", types("n", "decimal"))
                .unwrap_err()
                .contains("unknown type `decimal`")
        );
    }

    #[test]
    fn row_numbers_skip_blank_lines_and_count_records() {
        let types = opt("types", Value::Map(vec![("n".into(), "int".into())]));
        let err = parse("n\n1\n\nx\n", types.clone()).unwrap_err();
        assert_eq!(
            err,
            "column \"n\", row 3: cannot read \"x\" as int (give the column another type in schema, or add the value to na)"
        );
        let err = parse("s,n\n\"a\nb\",1\nc,x\n", types).unwrap_err();
        assert_eq!(
            err,
            "column \"n\", row 3: cannot read \"x\" as int (give the column another type in schema, or add the value to na)"
        );
    }

    #[test]
    fn ragged_rows_are_reported_by_row() {
        // a quoted line break makes one record of two lines: the short row is row 3
        let err = parse_csv(b"a,b\n1,\"a\nb\"\n3\n", &[]).unwrap_err();
        assert_eq!(
            err,
            "row 3 has 1 field, but the header has 2 (look for an extra delimiter, or a quote that isn't closed)"
        );
        let err = parse_csv(b"a,b\n\n1,2,3\n", &[]).unwrap_err();
        assert!(err.starts_with("row 2 has 3 fields,"), "{err}");
    }

    #[test]
    fn long_and_multibyte_text_round_trips() {
        let long = "é🦀".repeat(20_000);
        let csv = format!("a,b\n\"{long}, quoted\",x\n,\"\"\n");
        let cols = parse(&csv, no_opts()).unwrap();
        assert_eq!(cols[0].2, vec![Value::Text(format!("{long}, quoted")), Value::Null]);
        assert_eq!(cols[1].2, vec![Value::Text("x".into()), Value::Null]);
    }

    #[test]
    fn header_edge_cases() {
        let bom = parse("\u{feff}a,b\n1,2\n", no_opts()).unwrap();
        assert_eq!((bom[0].0.as_str(), bom[0].1.as_str()), ("a", "int"));
        assert!(parse("", no_opts()).unwrap().is_empty());
        let header_only = parse("a,b\n", no_opts()).unwrap();
        assert_eq!(header_only.len(), 2);
        assert!(header_only[0].2.is_empty());
    }

    #[test]
    fn custom_na_tokens_and_delimiter() {
        let opts = Value::Map(vec![
            ("delimiter".into(), ";".into()),
            ("na".into(), Value::Array(vec!["-".into()])),
        ]);
        let cols = parse("a;b\n1;-\n-;\n", opts).unwrap();
        assert_eq!(cols[0].2, [Value::Integer(1.into()), Value::Null]);
        assert_eq!(cols[1].2, [Value::Null, Value::Text(String::new())]);
    }

    #[test]
    fn bad_options_are_errors() {
        for d in ["ab", "\"", "\n", "\r", ""] {
            assert!(
                parse("a\n", opt("delimiter", d.into()))
                    .unwrap_err()
                    .contains("delimiter"),
                "{d:?}"
            );
        }
        assert!(parse("a\n", opt("na", "x".into())).unwrap_err().contains("na must be"));
        assert!(
            parse("a\n", opt("na", Value::Array(vec![1.into()])))
                .unwrap_err()
                .contains("na tokens")
        );
        assert!(
            parse("a\n", opt("types", "x".into()))
                .unwrap_err()
                .contains("types must be")
        );
        assert!(
            parse("a\n", opt("speed", "fast".into()))
                .unwrap_err()
                .contains("unknown option `speed`")
        );
        assert!(
            parse_csv(b"a\n", &[0xa0, 0x00])
                .unwrap_err()
                .contains("unexpected bytes")
        );
        assert!(parse_csv(b"a\n", &[0xff]).unwrap_err().contains("invalid options"));
    }

    #[test]
    fn cbor_header_bytes() {
        let header = |major, len| {
            let mut buf = Vec::new();
            write_header(&mut buf, major, len);
            buf
        };
        assert_eq!(header(5, 3), [0xa3]);
        assert_eq!(header(4, 24), [0x98, 24]);
        assert_eq!(header(4, 70_000), [0x9a, 0x00, 0x01, 0x11, 0x70]);
        assert_eq!(header(4, 0xffff_ffff), [0x9a, 0xff, 0xff, 0xff, 0xff]);
    }

    #[test]
    fn cbor_headers_round_trip() {
        for len in [0, 23, 24, 255, 256, 65_535, 65_536] {
            let mut buf = Vec::new();
            write_header(&mut buf, 4, len);
            buf.extend(std::iter::repeat_n(0xf6, len)); // `len` nulls
            let v: Value = ciborium::from_reader(buf.as_slice()).unwrap();
            assert_eq!(v.as_array().unwrap().len(), len);
        }
    }
}
