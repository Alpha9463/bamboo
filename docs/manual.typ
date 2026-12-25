#import "/src/lib.typ" as bb
#import "@preview/lilaq:0.6.0" as lq

#let version = toml("/typst.toml").package.version
#set document(title: "bamboo manual", author: "Alex Anderson")
#set page(numbering: "1", margin: (x: 2.2cm, y: 2.4cm))
#set text(font: "Libertinus Serif", size: 10.5pt)
#set par(justify: true)
#set heading(numbering: "1.1")
#show raw: set text(font: "DejaVu Sans Mono", size: 8.8pt)
#show raw.where(block: true): block.with(fill: luma(246), inset: 8pt, radius: 3pt, width: 100%)
#show link: set text(fill: rgb("#2f6f3e"))

// The sample data every example uses; examples see `bb`, `lq` and `sales`.
#let sales = bb.read-csv(path("sales.csv"))
#let scope = (bb: bb, lq: lq, sales: sales)

// Shows an example's code, then what it produces.
#let example(code) = {
  let code = code.text
  block(breakable: false, {
    raw(code, lang: "typ", block: true)
    block(inset: (left: 8pt), stroke: (left: 2pt + rgb("#9cc5a1")), width: 100%,
      eval(code, mode: "markup", scope: scope))
  })
}

// A function's signature and description.
#let fn(sig, body) = block(above: 1.4em, breakable: true, {
  block(sticky: true, fill: rgb("#eef5ef"), inset: 6pt, radius: 3pt, width: 100%, raw(sig, lang: "typc"))
  body
})

// A finder table: what the reader wants, what to use, and the section describing it. Function
// names in the second column must exist, so a renamed function stops the manual's build.
#let finder(..rows) = {
  set par(justify: false)
  show table.cell.where(x: 1): it => {
    show raw: r => {
      assert(r.text.ends-with(":") or r.text in dictionary(bb), message: "no function " + r.text)
      r
    }
    it
  }
  table(columns: (1fr, auto, auto), stroke: none, inset: (x: 4pt, y: 3.2pt),
    table.header([*You want to …*], [*Use*], [*Section*]),
    table.hline(stroke: 0.5pt),
    ..rows.pos().map(row => if type(row) == str {
      (table.cell(colspan: 3, inset: (top: 8pt), strong(row)),)
    } else {
      let (want, use, section) = row
      (want, use, context link(section, numbering("1", ..counter(heading).at(section))))
    }).flatten())
}

#align(center)[
  #text(28pt, weight: "bold")[bamboo]
  #v(-0.6em)
  #text(13pt, style: "italic")[Bring Any Messy Bunch Of Observations]
  #v(0.2em)
  Typed data frames for Typst · version #version · MIT license
]

#v(1em)
bamboo loads tabular data with real types, then filters, sorts, groups, joins, reshapes and
summarises it, and hands the result to `table()` or to
#link("https://typst.app/universe/package/lilaq")[Lilaq] plots. CSV parsing and curve fitting run
in a small Rust (WebAssembly) plugin, which also works in the typst.app web editor; everything
else is plain Typst.

#outline(depth: 1, indent: 1em)

= Getting started

Import the package as a module. Several of its functions share names with Typst built-ins
(`filter`, `sort`, `table`), so importing them with `*` would hide those.

```typ
#import "@preview/bamboo:0.4.0" as bb

#let sales = bb.read-csv(path("sales.csv"))
```

`path(...)` makes Typst look for the file in _your_ project; a plain string would be
resolved inside the package. The examples in this manual use a small file of monthly sales:

#example(```
#bb.table(sales, max-rows: 6)
```)

#block(sticky: true)[A typical analysis chains steps with `bb.pipe`:]

#example(```
#let summary = bb.pipe(sales,
  bb.filter("not returned"),
  bb.group-by("region", units: bb.sum("units"), orders: bb.count()),
  bb.sort("units", desc: true),
)
#bb.table(summary)
```)

= Which function do I need?

#finder(
  "Load and look",
  ([read a CSV file, whatever its delimiter, decimal separator or date format], [`read-csv`], <loading>),
  ([use JSON or YAML data, or values typed in the document], [`from-rows`, `from-cols`], <loading>),
  ([check that each column got the right type], [`schema`], <inspecting>),
  ([get an overview of every column], [`describe`], <statistics>),
  ([see which values a column holds, and how often], [`value-counts`], <cleaning>),
  "Clean",
  ([make different spellings of a value the same], [`replace`], <cleaning>),
  ([split a text column, such as "Smith, John"], [`separate`], <cleaning>),
  ([remove duplicate rows], [`distinct`], <cleaning>),
  ([leave out rows with missing values], [`drop-missing`], <cleaning>),
  ([put a fixed value where one is missing], [`fill-missing`], <cleaning>),
  ([fill gaps from the rows around them], [`fill-forward`, `fill-backward`, `interpolate`], <windows>),
  "Choose and calculate",
  ([keep the rows that meet a condition], [`filter`], <transforming>),
  ([keep, remove or rename columns], [`select`, `drop`, `rename`], <transforming>),
  ([work out a new column from others], [`mutate`], <transforming>),
  ([find the highest or lowest rows, overall or per group], [`sort`, then `head`], <transforming>),
  ([sort text in your own order, such as S, M, L], [`levels`], <transforming>),
  ([put numbers into bins], [`cut` (your edges), `qcut` (equal counts)], <windows>),
  ([turn dates into months, quarters or weeks], [`period`], <windows>),
  "Summarise and combine",
  ([get one row per group, with totals or means], [`group-by`], <grouping>),
  ([keep every row and add its group's total], [`mutate` with `by:`], <transforming>),
  ([turn values into columns, as a spreadsheet's pivot table], [`pivot`], <reshaping>),
  ([turn columns into rows], [`unpivot`], <reshaping>),
  ([add columns from another table by a shared key], [`join`], <reshaping>),
  ([put tables with the same columns under each other], [`concat`], <reshaping>),
  ([add rows for months or groups that have none], [`complete`], <reshaping>),
  "Compare rows",
  ([keep a running total], [`cumsum`], <windows>),
  ([see the change from the row before], [`diff`, `pct-change`], <windows>),
  ([smooth a bumpy series], [`rolling`, `ewm`], <windows>),
  ([rank values, or give each as a share of the total], [`rank`, `share`], <windows>),
  "Show",
  ([put a frame in the document], [`table`], <tables>),
  ([write numbers as money, p-values or percentages], [`number`, `percent`, `p-value`], <tables>),
  ([add a row of totals], [`table` with `totals:`], <tables>),
  ([use a column's values in your text or code], [`col`], <inspecting>),
  ([plot columns, or one series per group], [`col`, `split`], <charts>),
  ([show how values are spread], [`hist`, `box-stats`], <charts>),
  ([show regressions side by side], [`ols-table`], <statistics>),
)

== Choosing a statistical test

#finder(
  "Compare means",
  ([compare a mean with a known value], [`t-test` with `mu:`], <statistics>),
  ([compare the same subjects before and after], [`t-test` on the differences], <statistics>),
  ([compare two separate groups], [`t-test` with `by:`], <statistics>),
  ([compare three or more groups], [`anova`, then `pairwise` for which ones differ], <statistics>),
  ([say how precise a mean is], [`ci-low` and `ci-high`, in `group-by`], <grouping>),
  "Look for a relationship",
  ([check whether two category columns are related, or a percentage differs between groups], [`chisq-test`], <statistics>),
  ([check whether two number columns rise and fall together], [`corr-test`], <statistics>),
  ([scan many number columns for correlations], [`corr`], <statistics>),
  ([estimate how a number depends on one or more columns, in a straight line], [`ols`], <statistics>),
  ([fit a curve whose formula you know], [`fit`], <statistics>),
)

Before relying on a result:
- These tests assume that rows are independent. Repeated measurements of one subject aren't:
  average them first, or test the differences (`pivot` puts before and after side by side).
- `t-test`, `anova` and `pairwise` compare means, which a few extreme values can dominate in a
  small sample. Look at the data with `box-stats` first.
- `anova` also assumes that the groups have a similar spread. If they don't, especially when their
  sizes differ, use `pairwise` alone, which doesn't assume it.
- `chisq-test` needs a row per observation, not a table of counts. It is approximate: as a rule of
  thumb, each combination should be expected at least about five times if the columns were
  unrelated. Merge rare categories first.
- For a relationship that rises or falls steadily but not in a straight line, give `corr-test`
  `method: "spearman"`.
- A small p-value says that a result at least this strong would be rare if there were really no
  difference or relationship, not that the effect is large. Report the estimate and its confidence
  interval too, where the test gives them.

= Concepts

/ Frames: A frame is a table of named columns of equal length. It is an opaque value: create
  and read it only through bamboo's functions, so its layout can change between versions.
  Use `bb.table(t)` to show it, `bb.nrow(t)` to count rows and `bb.rows(t)` to loop: `#t`,
  `t.len()` and `for r in t` see the internal dictionary instead.
/ Types: Every column has one type, shown by `bb.schema`: `int`, `float`, `bool`, `str`,
  `datetime` (dates and date-times), or whatever values you put in yourself. Integers and
  floats in one column become floats; other mixtures are errors, and so are times of day
  mixed with dates.
/ Missing values: are `none`. Statistics skip them, sorts put them last, joins never match
  them, and formulas give `none` for them. A column with no values at all is typed `str` but
  works wherever another type is needed.
/ Formulas: `filter` and `mutate` take Typst code that uses column names as variables, as a
  string (`"price * qty"`) or as raw text in backticks, which needs no escaped quotes
  (``` `region == "North"` ```). The code runs once per row and can be any Typst expression,
  e.g. `calc.round(price, digits: 2)` or `if units > 10 { "big" } else { "small" }`.
  Formulas run about twice as fast as functions.
  - If a column the formula uses is missing in a row, the result is `none` (`filter` leaves
    the row out), so formulas need no `none` checks, but they also can't test for missing
    values: use a function, `fill-missing` or `drop-missing` for that.
  - A formula is a code block: Typst joins the values of all its expressions, so when it has
    several, all but the last should be `let`s.
  - Put spaces around a minus: in code, Typst reads `price-qty` as one name.
  - A column name hides a Typst function of the same name (e.g. a column `type`). A local
    variable or closure parameter with a column's name counts as a use of that column, and
    so does any word matching a column after the first content block (`[...]`) or math
    (`$...$`) in the formula. Such a column's missing values blank rows too, and it can't
    share a name with a value passed to `expr`.
  - A column whose name isn't a valid Typst variable (it has a space, or is a word such as
    `in` or `none`) needs a function: `r => r.at("unit price")`.
  - A mistake in a formula is reported inside bamboo; the trace below the error shows your
    call. On a frame with no rows a formula never runs, so a mistake goes unnoticed there.
/ Verbs: take a frame first and return a new frame (frames are never changed in place).
  Called without the frame, a verb returns a _step_ for `bb.pipe`:
  `bb.sort(t, "x")` and `bb.pipe(t, bb.sort("x"))` give the same result. As a step, `join`
  takes the right-hand frame as its first argument.
/ Errors: name the function that failed, e.g. `bamboo.select: no column named "regoin"
  (columns: "date", "region", …)`.
/ Statistics: `describe`, `corr`, `cov`, `ols`, `fit`, `hist` and `box-stats` need finite numbers: they
  reject infinity and NaN with an error naming the column. They compute with centred values,
  so data far from zero, such as years or timestamps, keeps its precision.
/ Size: all operations take time roughly proportional to the number of rows. At 100,000 rows,
  loading a CSV file takes under a second, most operations 0.2 to 0.8 seconds, and `corr`
  of five columns about 1.5 seconds (measured on a laptop; see `bench/` in the repository).
  Show summaries rather than whole tables: laying out thousands of table rows
  is slow in any Typst document.

= Loading and creating frames <loading>

#fn("read-csv(source, schema: (:), na: (\"\", \"NA\"), delimiter: \",\", trim: false,\n  thousands: none, decimal: \".\", date-format: none, skip: 0, comment: none,\n  header: true, names: none, engine: \"plugin\")")[
  Reads CSV data with a header row and detects each column's type, trying in order: `int`,
  `float`, `bool` (`true`/`false` in lower, upper or title case), date (`2025-03-01`),
  date-time (`2025-03-01 14:30:00` or with a `T`), and finally `str`. A column holding both
  dates and date-times is read as date-times.
  - `source`: `path("data.csv")` or `bytes`.
  - `schema`: forces column types, e.g. `(zip: str, day: "date")`. Use it for codes with
    leading zeros, or for IDs longer than 18 digits (otherwise read as floats).
  - `na`: cell values that mean missing.
  - `delimiter`: one ASCII character, e.g. `";"` or `"\t"`.
  - `trim`: removes whitespace around every value and column name (before `na` is matched).
  - `thousands`: a separator grouping digits in threes, e.g. `","` reads `"1,234.5"` as
    `1234.5`. A number grouped any other way stays text.
  - `decimal`: the decimal separator, e.g. `","` with `thousands: "."` reads `"1.234,5"` as
    `1234.5`. With a decimal other than `"."`, a value such as `"2.5"` is text.
  - `date-format`: how dates are written, from `[year]` (4 digits), `[month]`, `[day]`,
    `[hour]`, `[minute]` and `[second]` (1 or 2 digits, or exactly 2 right before another
    component or a digit) and other text, e.g. `"[day]/[month]/[year]"` or
    `"[month]/[day]/[year] [hour]:[minute]"` (a time makes date-times). Values it doesn't
    match are still read as ISO dates. Digits only, as `"[year][month][day]"`, also read as
    numbers, which are detected first: add `schema: (day: "date")`.
  - `skip`: lines to skip before the header, such as a title and export date above the table
    (an error if nothing is left).
  - `comment`: a character that marks lines to ignore when they start with it, e.g. `"#"`.
  - `header`: `false` when the first line already holds data; give `names` then.
  - `names`: column names, replacing the header's (or naming the columns when there is none),
    e.g. `read-csv(path("raw.csv"), header: false, names: ("date", "units"))`.
  - `engine`: `"plugin"` (fast) or `"typst"` (pure Typst). Both give the same results and
    errors, except that malformed CSV (e.g. a row with too few fields) stops with Typst's
    own `csv()` error.
  Without `trim`, values are read as written, so `"East "` and `"East"` are different groups.
  Error messages count the header as row 1 and leave out blank, skipped and comment lines.
  For JSON, YAML and other data Typst can load, see Recipes.
]

#example(```
#bb.schema(sales)
```)

#fn("from-cols(cols)")[
  Builds a frame from a dictionary of equal-length arrays.
]
#fn("from-rows(rows)")[
  Builds a frame from an array of dictionaries. Columns appear in first-seen order; a key
  missing from a row becomes `none`.
]

#example(```
#let t = bb.from-rows((
  (name: "Ada", born: 1815),
  (name: "Grace", born: 1906, field: "Navy"),
))
#bb.table(t)
```)

= Inspecting frames <inspecting>

#fn("names(t)  schema(t)  nrow(t)  is-frame(x)")[
  Column names (in order), column types (a dictionary), the number of rows, and whether a
  value is a frame.
]
#fn("col(t, name, missing: none)")[
  A column's values as an array, with `none` for missing values: `bb.col(t, "x")`. Given an
  array of names it returns one array per name (also for one name), ready to spread into a
  plot. `missing` sets what missing values become; Lilaq leaves `float.nan` out, so plot
  with `lq.plot(..bb.col(t, ("x", "y"), missing: float.nan))`.
]
#fn("rows(t)")[
  The rows as an array of dictionaries, for packages that take rows (CeTZ-Plot, keisen) or
  for your own loops.
]

#example(```
#bb.nrow(sales) rows; first region: #bb.col(sales, "region").first()
```)

= Transforming frames <transforming>

#fn("pipe(t, ..steps)")[Applies steps in order and checks each returns a frame.]
#fn("select(t, ..names, types: none, matches: none)  drop(t, ..names, types: none,\n  matches: none)")[
  Keeps only the named columns (in the given order), or removes them. `types` (a type or
  an array of types) and `matches` (a regex, or text the name contains) pick more columns, in
  frame order: `select(t, "region", types: (int, float))` keeps `region` and every number
  column, and `drop(t, matches: regex("^tmp"))` removes the columns starting with `tmp`. A
  column whose values are all missing counts as `str`.
]
#fn("rename(t, ..pairs)")[Renames columns, written `new: "old"`; column order is kept.]
#fn("levels(t, ..orders)")[
  Gives columns an order for their values, written `column: (value, …)`, e.g.
  `bb.levels(t, size: ("S", "M", "L"))`. `sort`, `group-by` and `pivot` then follow that
  order instead of sorting the values (missing values still come last), and so does
  `value-counts` within equal counts.
  Every present value must be a level. The order stays through filtering, sorting, joining
  and reshaping; a column whose values change keeps it while they are all still levels.
  `min`, `max` and `rank` compare the values themselves. `column: none` removes an order,
  and `bb.levels(t)` returns the orders as a dictionary.
]

#example(```
#let sized = bb.mutate(sales,
  size: bb.cut("units", (0, 50, 100, 200), labels: ("small", "medium", "large")))
#bb.table(bb.group-by(sized, "size", orders: bb.count()))
```)
#fn("filter(t, cond)")[
  Keeps the rows for which `cond` is `true`: a formula, e.g. `"units > 10"`, or a function of
  the row as a dictionary, `r => r.units > 10`. A function must test for missing values
  (`none`) itself; a formula leaves those rows out.
]
#fn("mutate(t, ..cols, by: none)")[
  Adds or replaces columns, written `name: formula`, `name: row => value`, `name: array`, an
  aggregation (its value on every row, e.g. `total: bb.sum("units")`) or a column operation
  (e.g. `prev: bb.lag("units")`, see below). With `by:` (a column or an array of columns),
  aggregations and column operations work within each group: `by: "region"` gives each row
  its region's total (formulas and functions work row by row, so `by:` needs at least one
  aggregation or column operation). Every column is computed from the original frame, so a column made in
  the same call can't be used by another. Columns you don't touch keep their types. A plain
  string is a formula, so text needs quotes inside it: ``` label: `"North"` ```.
]
#fn("expr(formula, ..values)")[
  A formula that uses values from your document, passed by name:
  ``` bb.expr(`price * rate`, rate: 1.2)```. A value can't share a name with a column the formula uses.
]
#fn("sort(t, ..keys, desc: false)")[
  Sorts by one or more columns, descending with `desc: true`; give one direction per key to
  mix them, e.g. `bb.sort(t, "region", "units", desc: (false, true))`. Missing values go last
  (also when descending); equal rows keep their order. A column with `levels` sorts in their
  order.
]
#fn("head(t, n, by: none)  tail(t, n, by: none)")[
  The first or last `n` rows (default 5). With `by:` (a column or an array of columns), the
  first or last `n` rows of each group, in their original order: after sorting,
  `bb.head(t, 3, by: "region")` keeps each region's top three.
]

#example(```
#bb.table(bb.pipe(sales,
  bb.filter(`region == "North"`),
  bb.mutate(revenue: "units * price"),
  bb.select("date", "product", "revenue"),
  bb.sort("revenue", desc: true),
  bb.head(3),
))
```)

= Running totals, ranks and windows <windows>

Column operations are values for `mutate` that see a whole column at once, in row order (sort
first), and give one value per row. With `mutate(by: …)` they restart for each group.

#block({
  set par(justify: false)
  table(columns: 2, stroke: none, inset: 4pt,
  [`cumsum(col)`], [running total; a missing value gives `none` and the total carries on (after ∞ + −∞, the rest are `none`)],
  [`cummin(col)`, `cummax(col)`, `cumprod(col)`], [running minimum, maximum and product, likewise],
  [`row-number()`], [1, 2, 3, … in row order; with `by:`, within each group (so after sorting by date, 1 marks each customer's first order)],
  [`lag(col, n)`, `lead(col, n)`], [the value `n` rows earlier or later (default 1); `none` where there is none],
  [`diff(col, n)`], [the value minus the one `n` rows earlier],
  [`pct-change(col, n)`], [relative change from `n` rows earlier: `0.1` is a rise of 10% (`none` from 0)],
  [`rank(col, desc: false,` \ `  method: "average")`], [1 for the smallest value (the largest with `desc: true`); ties get the `"average"` rank (a float), the `"min"` or `"max"` rank, a `"dense"` rank without gaps, or ranks in row order (`"first"`). Missing values get `none`],
  [`rolling(agg, n)`], [an aggregation over the last `n` rows, e.g. `rolling(bb.mean("units"), 3)`; the first `n − 1` rows get `none`. Missing values are skipped as in `group-by` (a `sum` of nothing is 0), and time grows with the window size],
  [`ewm(col, span: none,` \ `  alpha: none)`], [exponentially weighted moving average, as pandas' `ewm(…).mean()`: recent rows weigh more, each earlier one by a factor `1 − alpha` (`alpha = 2 / (span + 1)`). A missing value gives `none` (pandas repeats the last average)],
  [`fill-forward(col)`, `fill-backward(col)`], [fills each missing value with the last present value before it, or the next one after it],
  [`interpolate(col)`], [fills missing numbers on a straight line between the present values on either side (by row position); gaps at the start or end stay `none`],
  [`clip(col, lower: none,` \ `  upper: none)`], [limits numbers to the bounds given],
  [`cut(col, edges, labels: auto)`], [puts numbers into bins between ascending edges (`float.inf` is allowed): bins include their start, and the last also its end, as in `hist`. Gives labels such as `"[0, 50)"`, or the matching one of `labels`; values outside the edges give `none`. The labels become the column's levels, so the bins sort in order],
  [`qcut(col, q, labels: auto)`], [quantile bins holding about equally many values: `qcut("x", 4)` gives quartiles 1 (lowest) to 4, as pandas' `qcut`; `q` may also be fractions, e.g. `(0, 0.9, 1)`. With `labels`, those (as levels) instead of numbers],
  [`share(col)`], [each value's share of the column's total (of its group's, with `by:`): `0.25` for a quarter (`none` when the total is 0)],
  [`zscore(col)`], [standard scores: (value − mean) / standard deviation (n − 1); `none` with fewer than two values or when all are equal],
  [`rescale(col)`], [rescales numbers to run from 0 (smallest) to 1 (largest); `none` when all are equal],
  [`rebase(col, base: 100)`], [an index against the first present value: the first is 100, one 10% higher is 110 (`none` when the first is 0)],
  [`row-sum(..cols)`, `row-mean(..cols)`], [sum or mean across columns, row by row, skipping missing values (a sum of none is 0), e.g. `row-sum("q1", "q2", "q3", "q4")`; spread an array with `..`],
  [`period(col, unit)`], [the calendar period of a date, as text that sorts in time order: `"year"` (`"2025"`), `"quarter"` (`"2025-Q1"`), `"month"` (`"2025-03"`), `"week"` (`"2025-W09"`, ISO weeks from Monday) or `"day"` (`"2025-03-04"`, dropping a time)],
)})

#example(```
#bb.table(bb.pipe(sales,
  bb.mutate(month: bb.period("date", "month")),
  bb.group-by("month", units: bb.sum("units")),
  bb.mutate(index: bb.rebase("units"), share: bb.share("units"),
    z: bb.zscore("units")),
  bb.head(4),
), format: (share: bb.percent(digits: 1)), digits: 2)
```)

#example(```
#bb.table(bb.pipe(sales,
  bb.filter(`product == "Tea"`),
  bb.sort("date"),
  bb.mutate(
    running: bb.cumsum("units"),
    change: bb.diff("units"),
    avg3: bb.rolling(bb.mean("units"), 3),
    region-total: bb.sum("units"),
    by: "region",
  ),
  bb.select("date", "region", "units", "running", "change", "avg3", "region-total"),
  bb.sort("region", "date"),
  bb.head(6),
), digits: 1)
```)

= Cleaning <cleaning>

#fn("drop-missing(t, ..names)")[
  Removes the rows with a missing value in any of the named columns (all columns by default).
]
#fn("fill-missing(t, ..fills)")[
  Replaces missing values, written `column: value`. The value must have the column's type
  (integers and floats may mix); a column whose values are all missing takes the value's type (one with no rows keeps its
  type).
]
#fn("replace(t, ..maps)")[
  Replaces values, written `column: mapping`: a dictionary from text to new values,
  `region: (N: "North", S: "South")`, or, for values of any type and for missing ones, an
  array of `(old, new)` pairs, `code: ((1, 10), (none, 0))`. Other values are kept, so the
  new values must keep the column one type (integers and floats may mix). To carry values
  forward instead, use `fill-forward` (see above).
]
#fn("separate(t, col, into: (..), sep: \",\", extra: \"error\", convert: false)")[
  Splits a text column into several, in its place: `into` names the new columns (`none`
  drops a piece) and `sep` is the separator, as text or a `regex(...)`. Values with fewer
  pieces get `none` for the rest. Values with more fail, unless `extra: "drop"` drops the
  extra pieces or `extra: "merge"` keeps them, separators included, in the last column.
  With `convert: true`, a new column whose pieces are all numbers, `true`/`false` or dates
  gets that type, as `read-csv` reads them; empty pieces then become `none`.
]
#fn("value-counts(t, ..names, normalize: false)")[
  Counts the rows of each distinct combination of the named columns (all columns by
  default), most common first, in a column named `count`; with `normalize: true`, their shares
  of all rows (0 to 1) in a column named `share`. Missing values are counted too.
]
#fn("distinct(t, ..names, keep: \"first\")")[
  Keeps the first row (or with `keep: "last"`, the last) of each distinct combination of the
  named columns (all columns by default), in their original order. All columns are kept.
]

#example(```
#let people = bb.from-cols((
  name: ("Okafor, Ada", "Lindqvist, Bo", "Moreau, Claire"),
  joined: ("2023-Q4", "2024-Q2", "2025-Q1"),
))
#bb.table(bb.pipe(people,
  bb.separate("name", into: ("last", "first"), sep: ", "),
  bb.separate("joined", into: ("year", "quarter"), sep: "-Q", convert: true),
))
```)

#example(```
#bb.table(bb.value-counts(sales, "product"))
#bb.table(bb.pipe(sales,
  bb.fill-missing(price: 0),
  bb.distinct("region", "product"),
  bb.select("region", "product", "price"),
  bb.head(4),
), digits: 2)
```)

= Grouping and aggregating <grouping>

#fn("group-by(t, ..keys, ..aggs)")[
  Computes one row per combination of the key columns, with one column per named
  aggregation. Groups are sorted by their keys (missing keys last, `levels` respected) when
  the keys can be sorted or have levels; otherwise they keep first-seen order. With no keys, the whole frame is one group.
]

Aggregations skip missing values, and a result with no defined value (such as the mean of
$infinity$ and $-infinity$) is missing:

#block(breakable: false, table(columns: 2, stroke: none, inset: 4pt,
  [`count()`, `count(col)`], [rows in the group, or present values of `col`],
  [`sum(col)`, `mean(col)`], [sum (0 when there are no values; an error if an integer sum passes 64 bits) and mean],
  [`weighted-mean(col, weights)`], [mean of `col` weighted by another column, over the rows where both are present, e.g. `weighted-mean("price", "units")` for the average price per unit sold],
  [`median(col)`, `quantile(col, q)`], [type-7 quantiles, as NumPy and R compute by default (next to an infinity, that infinity, as R)],
  [`var(col)`, `sd(col)`], [sample variance and standard deviation (n − 1)],
  [`se(col)`, `iqr(col)`], [standard error of the mean (sd / √n) and interquartile range (q3 − q1)],
  [`skew(col)`, `kurtosis(col)`], [skewness and excess kurtosis, adjusted for sample size as pandas' `skew` and `kurt` (0 when all values are equal)],
  [`ci-low(col, level: 0.95)`, `ci-high(…)`], [ends of a confidence interval for the mean, from Student's t distribution],
  [`cagr(col)`], [compound growth per row from the first value to the last, in row order (sort first): with one row per year, the compound annual growth rate],
  [`min(col)`, `max(col)`], [smallest and largest value; works on text and dates too],
  [`n-unique(col)`], [number of distinct values],
  [`first(col)`, `last(col)`], [first and last present value],
  [`mode(col)`], [most common value (of equally common ones, the smallest; levels are ignored, as by `min` and `max`)],
  [`agg(col, f)`], [`f` receives the group's values of `col`, including `none`],
))

#example(```
#bb.table(bb.group-by(sales, "product",
  orders: bb.count(),
  units: bb.sum("units"),
  avg-price: bb.mean("price"),
  per-unit: bb.weighted-mean("price", "units"),
  spread: bb.sd("units"),
), digits: 2)
```)

#fn("each(cols, f, suffix: \"\")")[
  The same aggregation (or column operation) for several columns, to spread into `group-by`
  or `mutate`. `..bb.each(("units", "price"), bb.mean)` stands for
  `units: bb.mean("units"), price: bb.mean("price")`, and `suffix` is added to the names, so
  several can be combined. With `select(t, types: …)`, it covers every number column.
]
#fn("split(t, ..keys)")[
  One frame per group of the key columns, as an array of `(key, frame)` pairs in
  `group-by`'s order; the key is the group's value, or an array of values for several key
  columns. Use it to draw one plot series per group (see Charts), or to repeat a
  table per group with a `for` loop.
]

#example(```
#let nums = bb.names(bb.select(sales, types: (int, float)))
#bb.table(bb.pipe(sales,
  bb.mutate(quarter: bb.period("date", "quarter")),
  bb.group-by("quarter", ..bb.each(nums, bb.mean),
    ..bb.each(nums, bb.sd, suffix: "-sd")),
), digits: 2)
```)

= Reshaping and joining <reshaping>

#fn("pivot(t, ..index, columns: none, value: none, fill: none, totals: false,\n  normalize: none)")[
  Spreads long data into a wide table: one row per combination of the `index` columns, one
  new column per distinct value of `columns` (named after the value), each cell the `value`
  aggregation over the matching rows. Combinations without rows get `fill`, which must have
  the same type as the values (integers and floats may mix). New columns are named after
  the values: text as is, numbers through `str` (so `1.0` gives `1`, and `-1` keeps an
  ASCII minus), dates as `2025-03-01`, content by its text.
  - `totals: true` adds a `Total` column and a `Total` row, each the `value` aggregation over
    all the matching rows (so a mean's total is the mean of those rows, not of the cells).
    The row's label goes in the first index column, which must hold text; with no index
    columns there is only the Total column.
  - `normalize`: `"all"`, `"rows"` or `"columns"` divides each cell by the sum of all cells,
    of its row or of its column (totals left out of the sums), turning counts into shares.
    It is meant for `sum` and `count` values. With totals, the totals are divided the same
    way, so the totals that would all be 1 are kept too (pandas drops them).
  - The Total row sorts like any other value unless the first index column has levels; then
    it sorts last (first when descending).
]

#example(```
#let quarter(d) = "Q" + str(calc.div-euclid(d.month() - 1, 3) + 1)
#let by-quarter = bb.mutate(sales, quarter: r => quarter(r.date))
#bb.table(bb.pivot(by-quarter, "region",
  columns: "quarter", value: bb.sum("units"), fill: 0, totals: true))
```)

#example(```
#let shares = bb.pivot(sales, "region", columns: "product",
  value: bb.count(), normalize: "rows")
#let pct = bb.percent()
#bb.table(shares, format: (Cocoa: pct, Coffee: pct, Tea: pct))
```)

#fn("unpivot(t, ..cols, names-to: \"name\", values-to: \"value\")")[
  Turns columns into rows, the inverse of `pivot`: each named column gives one row per input
  row, with the column's name in `names-to` and its value in `values-to`. The other columns
  are repeated, and rows stay in input order, each followed by its named columns in turn.
  The named columns must share a type (integers and floats may mix).
]

#example(```
#let wide = bb.from-cols((
  region: ("North", "South"), q1: (360, 150), q2: (277, 203),
))
#bb.table(bb.unpivot(wide, "q1", "q2", names-to: "quarter", values-to: "units"))
```)

#fn("complete(t, ..cols, fill: (:))")[
  Adds the missing combinations of the named columns' values, as tidyr's `complete`, so
  every group has a row for every month (say) and lines and bars line up. A column's values
  are its distinct present values (sorted), its levels if it has them, or an array given by
  name, e.g. `month: range(1, 13)` for months no row has. Combinations that have rows keep
  them; added rows get `fill` (e.g. `fill: (units: 0)`) and `none` elsewhere. Rows come in
  combination order, the first column varying slowest, then any rows whose values aren't
  among the combinations, such as those with a missing key. `fill` only sets added rows; for
  missing values that were already there, use `fill-missing`. Given values and `fill` must
  have the column's type, though integers and floats may mix (the column becomes float). A
  column named `fill` can't be given values by name; rename it first. At most a million
  combinations are made.
]

#example(```
#let tea = bb.pipe(sales,
  bb.filter(`product == "Tea" and region in ("North", "South")`),
  bb.mutate(quarter: "calc.ceil(date.month() / 3)"),
  bb.group-by("region", "quarter", units: bb.sum("units")),
)
#bb.table(bb.complete(tea, "region", quarter: range(1, 5), fill: (units: 0)))
```)

#fn("concat(..frames)")[
  Stacks frames that have the same columns (in any order; the first frame's order is kept),
  e.g. one frame per month; `concat(..parts)` stacks an array of frames, and one frame comes
  back as is. Integers and floats in one column become floats. Levels come from the first
  frame, where every stacked value fits them. It is not a pipe step.
]

#fn("join(left, right, on: none, how: \"inner\", suffix: \"_right\")")[
  Joins two frames on one or more key columns (`on: "id"` or `on: ("a", "b")`). Keys with
  different names are paired left to right, `on: (id: "customer")`; the result keeps the
  left name.
  - `how`: `"inner"` (matching rows), `"left"` (all left rows), `"full"` (all rows),
    `"semi"` (left rows that have a match) or `"anti"` (left rows that don't).
  - `suffix`: added to right-hand column names that clash with left-hand ones.
  Missing keys never match. A plain date matches midnight of the same day. In a pipe,
  write `join(right, on: "id")`.
]

#example(```
#let managers = bb.from-cols((
  region: ("North", "South", "East"),
  manager: ("Ines", "Tomás", "Wen"),
))
#bb.table(bb.pipe(sales,
  bb.group-by("region", units: bb.sum("units")),
  bb.join(managers, on: "region", how: "left"),
))
```)

= Statistics <statistics>

#fn("describe(t, ..names, by: none)")[
  Summary statistics, one row per column (all columns by default): type, count of present and
  missing values, number of distinct values and, for number columns, mean, standard
  deviation, minimum, quartiles and maximum. With `by:` (a column or an array of columns),
  the statistics of each group, with the group's key columns first.
]

#example(```
#bb.table(bb.describe(sales, "units", "price", "region"), digits: 2)
```)

#fn("corr(t, ..names, method: \"pearson\")")[
  Correlations between number columns (all of them by default), as a frame with a
  `column` column and one column per variable. `method` is `"pearson"` (linear) or
  `"spearman"` (Pearson's on the values' ranks, for any relation that steadily rises or
  falls). Each pair uses the rows where both values are
  present; the result is `none` with fewer than two such rows or when a column doesn't vary.
]
#fn("cov(t, ..names)")[
  Sample covariances (n − 1) between number columns, laid out as `corr`. Each pair uses the
  rows where both values are present; the result is `none` with fewer than two such rows.
]

#example(```
#let r = bb.corr(bb.mutate(sales, revenue: "units * price"))
#bb.table(r, digits: 2)
```)

#fn("t-test(t, col, by: none, mu: 0, equal-var: false, level: 0.95)")[
  Student's t-test of a number column's mean, as a dictionary with `statistic`, `df`,
  `p-value` (two-sided), `estimate` and a confidence interval `ci-low` and `ci-high` at
  `level`. Results match SciPy's `ttest_1samp` and `ttest_ind`, except that `statistic` and
  `p-value` are `none` when the values have no spread (SciPy gives infinity).
  - Without `by`: the mean against `mu`; `estimate` is the mean. For paired values (before
    and after), test their differences: `t-test(bb.mutate(t, d: "after - before"), "d")`.
  - With `by`: a column with exactly two groups (rows with a missing group are left out).
    `estimate` is the first group's mean minus the second's, in `group-by`'s order, tested
    against a difference of `mu`, and `groups` names the two. Welch's test by default;
    `equal-var: true` pools the variances.
]
#fn("chisq-test(t, row, col, correction: true)")[
  Pearson's chi-square test of whether two columns are independent, from the counts of their
  combinations (rows with a missing value in either are left out), as a dictionary with
  `statistic`, `df` and `p-value`. A 2 × 2 table gets Yates' continuity correction, as in
  SciPy and R, unless `correction: false`.
]
#fn("anova(t, col, by: none)")[
  One-way analysis of variance: whether a number column's mean differs between the groups
  of `by`, for more than the two groups a t-test compares. Returns a dictionary with
  `statistic` (F), `df-between`, `df-within`, `p-value` and `groups`, matching SciPy's
  `f_oneway` and R's `aov`. Rows with a missing group or value are left out; it needs two
  groups and more values than groups. When no group has any spread, `statistic` is infinite
  and `p-value` 0 if the means differ, and both are `none` if they don't.
]
#fn("pairwise(t, col, by: none, adjust: \"holm\", equal-var: false, level: 0.95)")[
  Which groups of `by` differ in a number column's mean, which `anova` doesn't say: a t-test of
  every pair of groups. Returns a frame with a row per pair and columns `group-1`, `group-2`,
  `estimate` (the first group's mean minus the second's), `ci-low`, `ci-high`, `statistic`,
  `df` and `p-value`. Rows with a missing group or value are left out, and so are groups
  with no values; every other group needs two. With 100 groups (4950 pairs) it takes about
  half a minute.
  - `adjust`: with many pairs some will differ by chance, so p-values are raised to allow for
    it: by Holm's method (`"holm"`, as R does by default), by `"bonferroni"` (stricter), or not
    at all (`none`). Unless it is `none`, the intervals are widened by Bonferroni's method, so
    that all of them hold at once at `level`. As this is stricter than Holm's, an interval can
    include 0 when its p-value is just below 0.05.
  - `equal-var`: `false` for Welch's tests, or `true` to pool the variance of all the groups, as
    `anova` does.
]
#fn("corr-test(t, x, y, method: \"pearson\", level: 0.95)")[
  Whether two number columns are correlated, over the rows where both are present: a
  dictionary with `estimate` (the correlation), `statistic` (t), `df` (n − 2), `p-value`
  (two-sided) and `n`, matching SciPy's `pearsonr` and `spearmanr`. Pearson's also gets a
  confidence interval `ci-low`, `ci-high` at `level` (Fisher's z, from four rows).
  `estimate`, `statistic` and `p-value` are `none` when a column doesn't vary.
]

#example(```
#let north-south = bb.filter(sales, `region in ("North", "South")`)
#let r = bb.t-test(north-south, "units", by: "region")
#r.groups.join(" − "): #calc.round(r.estimate, digits: 1) units per order,
95% CI #calc.round(r.ci-low, digits: 1) to #calc.round(r.ci-high, digits: 1),
#bb.p-value(r.p-value).

#let c = bb.chisq-test(sales, "region", "product")
Region and product: $chi^2 = #calc.round(c.statistic, digits: 2)$,
df = #c.df, #bb.p-value(c.p-value).

#let a = bb.anova(sales, "units", by: "region")
#let f = calc.round(a.statistic, digits: 2)
Units by region: $F(#a.df-between, #a.df-within) = #f$,
#bb.p-value(a.p-value).

#let k = bb.corr-test(sales, "price", "units")
Price and units: $r = #calc.round(k.estimate, digits: 2)$ (95% CI
#calc.round(k.ci-low, digits: 2) to #calc.round(k.ci-high, digits: 2)),
#bb.p-value(k.p-value), n = #k.n.
```)

#example(```
#bb.table(bb.pairwise(sales, "units", by: "region"), digits: 1,
  format: (p-value: bb.p-value()))
```)

#fn("ols(t, y, ..xs, intercept: true, level: 0.95)")[
  Fits `y` as a linear function of the predictors by least squares, using the rows where every
  value is present. A text or boolean predictor stands for its categories: each but the first
  gets a term, its difference from the first, named like `feed: Compost`. The first is the
  first in sorted order, or the first of the column's `levels`; without an intercept, the first
  such predictor gets a term for every category, as in R. To treat numbers as categories, make
  them text first, e.g. ``` mutate(year: `str(year)`)```. Returns a dictionary:
  - `coef`: estimates by name, e.g. `fit.coef.units`, `fit.coef.intercept` and
    `fit.coef.at("feed: Compost")`;
  - `summary`: a frame with columns `term`, `estimate`, `std-error`, `t-value`, `p-value`
    (two-sided, from Student's t with n − k degrees of freedom, as R and statsmodels report),
    and `ci-low` and `ci-high`, a confidence interval at `level`;
  - `r2`, `adj-r2`: the coefficient of determination and its adjusted form (`none` when `y`
    is constant and there is an intercept, or all zero without one). Without an intercept
    they use the uncentred total sum of squares, as R does;
  - `sigma`: the residual standard error; `n`: the number of rows used.
  It fails when the predictors are collinear, when one has a single value (with an intercept), or
  when there are no more rows than terms.
]

#example(```
#let fit = bb.ols(sales, "units", "price")
#bb.table(fit.summary, digits: 3)
$R^2 = #calc.round(fit.r2, digits: 3)$ from #fit.n rows.
```)

#example(```
// each region compared with the first
#bb.table(bb.ols(sales, "units", "price", "region").summary, digits: 3,
  format: (p-value: bb.p-value()))
```)

A fit slows down with the square of its terms: a column of 100 or more categories can take
seconds.

#fn("fit(t, formula, start: none, level: 0.95)")[
  Fits a curve by least squares. The formula is a column, `~` and the curve, e.g.
  `"y ~ a * exp(-b * x)"`. `start` names the parameters and gives each a value to search from;
  the curve's other names are columns. Rows with a missing value are left out. Returns a
  dictionary:
  - `coef`, `summary`, `n`: as `ols` gives them, with a term per parameter. As in R's `nls` and
    SciPy's `curve_fit`, the standard errors and intervals are approximate, and better the more
    rows there are;
  - `sigma`: the residual standard error, in the units of the column;
  - `predict`: a function giving the curve's values for a number or an array of numbers (when
    it uses one column), or for a frame with the columns it uses. Call it with brackets around
    it: `(f.predict)(5)`. Where there is no value it gives NaN, a gap in a plot.
  There is no R², which is misleading for curves.

  The curve can use numbers, `+ - * / ^`, brackets, `pi`, and `exp`, `ln`, `log10`, `sqrt`, `abs`,
  `pow(a, b)`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `sinh`, `cosh` and `tanh`, with angles
  in radians. Unlike other formulas it isn't Typst code. Put spaces around a minus, as `x-b` is
  one name in Typst. `expr` passes in constants: ``` expr(`y ~ a * exp(-k * x) + base`, base: 5)```.

  Good starting values matter: read them off a plot of the data. The search fails with an
  explanation when it can't settle on a fit. It can also settle on one that is only the best
  nearby, so always plot the curve over the data. A search that fails tries for longer, which
  can take minutes with many rows and parameters; try a few hundred of the rows first. When $x$
  is far from zero, as years are, subtract a typical value in the curve, e.g. `(year - 2010)`:
  powers of large numbers lose precision.
]

#example(```
#let cooling = bb.from-cols((
  minutes: (0, 5, 10, 15, 20, 30, 40, 50, 60),
  temp: (89.6, 74.1, 62.8, 53.0, 46.9, 36.1, 30.4, 26.0, 24.1),
))
#let curve = bb.fit(cooling, "temp ~ room + drop * exp(-k * minutes)",
  start: (room: 20, drop: 70, k: 0.05))
#bb.table(curve.summary, digits: 3, format: (p-value: bb.p-value()))
The temperature gap halves every #calc.round(calc.ln(2) / curve.coef.k, digits: 1) minutes.

#let x = range(61)
#lq.diagram(width: 9cm, height: 4.5cm, xlabel: [Minutes], ylabel: [Temperature (°C)],
  lq.scatter(..bb.col(cooling, ("minutes", "temp"))),
  lq.plot(x, (curve.predict)(x), mark: none),
)
```)

#fn("ols-table(..fits, headers: auto, labels: (:), digits: 3,\n  stars: (0.05, 0.01, 0.001), stats: (n: $n$, r2: $R^2$, adj-r2: [Adjusted $R^2$]),\n  note: auto, ..args)")[
  Shows fits from `ols` side by side, as papers do: a column per fit and a row per term, with
  each standard error in brackets under its estimate. Spread an array of fits: `..fits`.
  - `headers`: one header per fit, e.g. `([Base], [Full])`; by default (1), (2) and so on.
  - `labels`: text or content for terms, e.g. `(price: [Price (€)], intercept: [Constant])`.
  - `digits`: decimals of every number but the row count. A very small estimate shows as
    `0.000`; give more digits, or rescale the predictor first (e.g. to thousands).
  - `stars`: p-value levels. An estimate gets one star for each level its p-value is below, so
    by default \* means $p < 0.05$, \*\* $p < 0.01$ and \*\*\* $p < 0.001$. Fields differ:
    economics often uses `(0.1, 0.05, 0.01)`. `none` leaves stars out.
  - `stats`: the rows under the terms, as labels for any of `n`, `r2`, `adj-r2` and `sigma`,
    e.g. `(n: [Observations], r2: $R^2$)`.
  - `note`: the line under the table, by default what the brackets and stars mean; give your
    own (e.g. in another language) or `none`. In a table that breaks across pages the note
    can end up alone on the last one.
  - Other named arguments, such as `stroke`, go to `table()`.

  Each fit uses the rows complete for its own columns, so compare the `n` row before comparing
  models. The headers don't name the $y$ column; say it in the caption.
]

#example(```
#let monthly = bb.mutate(sales, month: `date.month()`)
#figure(
  bb.ols-table(
    bb.ols(monthly, "units", "price"),
    bb.ols(monthly, "units", "price", "month"),
    headers: ([Price only], [With month]),
    labels: (intercept: [Constant], price: [Price (\$)], month: [Month]),
  ),
  caption: [Units per order, by least squares],
)
```)

= Tables <tables>

#fn("table(t, format: (:), digits: none, labels: (:), max-rows: 50, totals: none,\n  group: none, highlight: (:), bars: (:), bar-width: 2.5cm, sparklines: (:), scale: (:),\n  scale-range: \"column\", icons: (:), header-groups: (:), subtotals: none,\n  merge: (), row-fill: none, striped: false, top: (:), bottom: (:), ..args)")[
  Renders a frame with Typst's `table()`; the header repeats on every page.
  - `format`: per-column functions from value to content, e.g. `(price: v => [\$#v])`. They
    also receive `none` for missing values.
  - `digits`: decimals shown for float columns, e.g. `digits: 2` shows `2.50`; digits beyond
    about 15 significant figures are cut rather than rounded. A `format` function for a
    column replaces it, so round there too, e.g. `v => [\$#calc.round(v, digits: 2)]`.
  - `labels`: what the header shows for a column, as text or content, e.g.
    `(price: [Price (€)], r2: $R^2$)`; other columns show their name. Sparkline columns can
    have one too. Every other option still takes the column's own name.
  - Number columns are right-aligned unless you pass `align`. Wide frames such as
    `describe` output fit better in smaller text: `#set text(size: 8pt)` before the table.
  - `max-rows`: rows shown before a "… more rows" line (`none` shows all).
  - `totals`: a bold last row, written `column: aggregation` over all rows (not only those
    shown), e.g. `(units: bb.sum("units"))`, formatted like the column (so with `digits: 2` a
    count in a float column shows as `3.00`). The first column says
    "Total", or the text you give it: `(region: [Gesamt], units: bb.sum("units"))`.
  - `group`: a column whose values become full-width heading rows wherever they change, and
    which is then left out of the columns. Sort by it first.
  - `highlight`: per-column functions from a present value to a cell fill (or `none`), e.g.
    `(units: v => if v > 100 { green.lighten(70%) })`.
  - `bars`: number columns that get a bar behind each value, as a spreadsheet's data bars,
    scaled to the column's largest absolute value over all rows: `("units",)`, or with a
    fill, `(units: green.lighten(60%))`. Negative values get a red bar. `bar-width` is the
    longest bar. Bars line up whatever the column's alignment (`align: left` or `center`
    work too); a value wider than `bar-width` runs past its bar. To put the value beside the
    bar instead of on it, give the bar's side: `(units: (align: left))`, or with a fill,
    `(units: (align: left, fill: green))`. `align` can be `left`, `right`, `start`, `end` or
    `auto` (the default, behind the value).
  - `sparklines`: new columns, after the others, each a small line chart of a row's values
    in the columns named, e.g. `(trend: ("Q1", "Q2", "Q3", "Q4"))` after a `pivot`.
  - `scale`: number columns whose cells are shaded by value, as a spreadsheet's colour
    scales: `("Q1", "Q2")` shades from clear to blue, and per column `"diverging"` shades
    values below 0 red and above 0 blue (centred on 0), or a `gradient` is sampled from low
    to high, e.g. `(change: "diverging", Q1: gradient.linear(white, green))`. A `highlight`
    fill wins over the scale. `scale-range` sets what the shades span: `"column"` (each
    column's own smallest to largest value), `"all"` (one range over all the scaled
    columns, for a heatmap) or two numbers such as `(0, 1)`, used as given (a diverging
    scale is then centred on their middle).
  - `icons`: number columns with an icon before each value: `"arrows"` (green ▲
    above 0, red ▼ below, grey ▶ at 0) or `"dots"` (green, amber and red for the top, middle
    and bottom third of the column's range), e.g. `(change: "arrows")`. The icon is centred
    on the cell's height, so keep such columns wide enough for values not to wrap.
  - `header-groups`: labels over adjacent columns, as an extra header row, e.g.
    `(Units: ("Q1", "Q2", "Q3", "Q4"))`; the other column names span both header rows.
  - `subtotals`: with `group`, a bold row after each group's rows, written as `totals` but
    worked out over the group: `(units: bb.sum("units"))`. The first column says
    "Subtotal", or the text given for it. A group cut short by `max-rows` gets none. As with
    the headings, each run of a group's value counts as a group, so sort by it first.
  - `merge`: columns whose repeated values are shown once, in a cell spanning their rows,
    e.g. `("region", "quarter")`. A run also ends where a group starts or where the run of
    an earlier column in `merge` ends, so quarters nest within regions. A merged cell split
    by a page break shows its value only on the first page.
  - `row-fill`: a function from a row (a dictionary of all its values, shown or not) to a
    fill for the whole row, or `none`: `row => if row.units > 100 { yellow.lighten(60%) }`.
    `striped: true` shades every other row light grey (afresh in each group), or give a fill.
  - `top` and `bottom`: number columns whose largest or smallest $n$ values are filled
    green or red, ties included: `(units: 3)`, or with a fill, `(units: (3, yellow))`.
  - When several fills apply to a cell, the first of `highlight`, `top` and `bottom`,
    `scale`, then `row-fill` and `striped` wins. Merged cells spanning rows take no row fill.
  - Bars, colour scales, icons and `top` and `bottom` are worked out over all rows, also
    those `max-rows` hides; infinite values get none of them.
  - Named arguments such as `columns`, `align` and `stroke` go to `table()`; style it further
    with `show` and `set` rules as usual.
]

#example(```
#let quarterly = bb.pipe(sales,
  bb.mutate(quarter: `"Q" + str(calc.ceil(date.month() / 3))`),
  bb.pivot("region", columns: "quarter", value: bb.sum("units"), fill: 0),
  bb.mutate(year: bb.row-sum("Q1", "Q2", "Q3", "Q4")),
)
#bb.table(quarterly, bars: (year: (align: left)),
  sparklines: (trend: ("Q1", "Q2", "Q3", "Q4")))
```)

#example(```
#let change = bb.pipe(sales,
  bb.mutate(quarter: `"Q" + str(calc.ceil(date.month() / 3))`),
  bb.pivot("region", columns: "quarter", value: bb.sum("units"), fill: 0),
  bb.mutate(year: bb.row-sum("Q1", "Q2", "Q3", "Q4"),
    change: `Q4 - Q1`, growth: `Q4 / Q1 - 1`),
)
#bb.table(change,
  scale: ("Q1", "Q2", "Q3", "Q4"), scale-range: "all",
  icons: (change: "arrows", growth: "dots"),
  header-groups: (Units: ("Q1", "Q2", "Q3", "Q4", "year"),
    "Q4 vs Q1": ("change", "growth")),
  format: (growth: bb.percent(digits: 1,
    negative: "parens", negative-fill: red)))
```)

#example(```
#let by-quarter = bb.pipe(sales,
  bb.mutate(quarter: `"Q" + str(calc.ceil(date.month() / 3))`),
  bb.filter(`region in ("East", "North") and quarter in ("Q1", "Q2")`),
  bb.group-by("region", "quarter", "product",
    units: bb.sum("units")),
  bb.sort("region", "quarter", "product"),
)
#bb.table(by-quarter, group: "region", merge: ("quarter",),
  subtotals: (units: bb.sum("units")),
  totals: (units: bb.sum("units")),
  top: (units: 3), striped: true)
```)

#fn("sparkline(values, width: 2cm, height: 1em, stroke: 0.8pt + rgb(\"#3a6ea5\"))")[
  A small line chart of an array of numbers, for a table cell or running text: each line is
  scaled to its own smallest and largest value, `none` leaves a gap, and the last value (and
  any value with gaps on both sides) gets a dot. In text, e.g. `Units #bb.sparkline(bb.col(monthly, "units")) by month`.
]

#fn("number(digits: none, thousands: none, decimal: \".\", prefix: \"\", suffix: \"\",\n  negative: \"minus\", negative-fill: none)")[
  A function for `format`: shows numbers with `digits` decimals (default: as Typst shows
  them), digits grouped by `thousands` (e.g. `","`), `decimal` for the point, and a `prefix`
  and `suffix`: `bb.number(digits: 2, thousands: ",", prefix: "$")` shows `$1,234.50`, and
  `−$5.00` for −5 (the sign goes before the prefix). As accountants write them,
  `negative: "parens"` shows negative numbers in brackets, `($5.00)`, and `negative-fill`
  colours them, e.g. `negative-fill: red`.
]
#fn("percent(digits: 0, thousands: none, decimal: \".\", negative: \"minus\",\n  negative-fill: none)")[
  A function for `format` that shows fractions as percentages: `0.256` as `26%`, or `25.6%`
  with `digits: 1`. Unlike for `number`, `digits` can't be `none`; `negative` and
  `negative-fill` are as for `number`.
]

#fn("p-value(p, digits: 3, decimal: \".\")\np-value(digits: 3, decimal: \".\")")[
  A p-value as papers write it. In running text, `bb.p-value(0.188)` gives #bb.p-value(0.188)
  and `bb.p-value(0.00002)` gives #bb.p-value(0.00002), kept on one line. Without a value it
  is a function for `format`, whose cells leave out the _p_: `0.188` or `<0.001`. A value too
  small for `digits` decimals shows as below the smallest they can show, and one that would
  round to 1 as above the largest, such as `>0.999`. `digits` can be 1 to 14. A missing p-value shows as `–`.
]

#example(```
#let report = bb.pipe(sales,
  bb.mutate(revenue: "units * price"),
  bb.group-by("region", "product",
    units: bb.sum("units"), revenue: bb.sum("revenue")),
)
#bb.table(report,
  group: "region",
  labels: (product: [Product], units: [Units sold],
    revenue: [Revenue (\$)]),
  format: (revenue: bb.number(digits: 2, thousands: ",")),
  highlight: (units: v => if v > 300 { green.lighten(70%) }),
  totals: (product: [All regions],
    units: bb.sum("units"), revenue: bb.sum("revenue")),
)
```)

= Charts <charts>

bamboo shapes the data and a plotting package draws it. The examples here use
#link("https://typst.app/universe/package/lilaq")[Lilaq], imported with
`#import "@preview/lilaq:0.6.0" as lq`, and every chart follows the same pattern: get a frame
with one row per point, then pass its columns as arrays with `bb.col` (see Inspecting
frames). Lilaq leaves out
`float.nan`, so give `missing: float.nan` for columns with gaps. Packages that take rows,
such as CeTZ-Plot, get them from `bb.rows`. When a group has no row for some x value, its line skips it
and bars shift; `complete` adds the missing rows first (see Reshaping and joining).

== Lines over time

#example(```
#let monthly = bb.pipe(sales,
  bb.mutate(month: "date.month()"),
  bb.group-by("month", units: bb.sum("units")),
  bb.mutate(trend: bb.rolling(bb.mean("units"), 3)),
)
#lq.diagram(width: 10cm, height: 4cm, xlabel: [Month], ylabel: [Units],
  legend: (position: top + left),
  lq.plot(..bb.col(monthly, ("month", "units")), mark: "o", label: [Units]),
  lq.plot(..bb.col(monthly, ("month", "trend"), missing: float.nan),
    mark: none, stroke: 1.5pt, label: [3-month mean]),
)
```)

For one line per group, `split` the frame and plot each part. Here `rebase` makes every
product start at 100, so the lines compare growth rather than size:

#example(```
#let by-product = bb.pipe(sales,
  bb.mutate(quarter: "calc.ceil(date.month() / 3)"),
  bb.group-by("product", "quarter", units: bb.sum("units")),
  bb.mutate(index: bb.rebase("units"), by: "product"),
)
#lq.diagram(width: 9cm, height: 4.5cm, xlabel: [Quarter], ylabel: [Units (Q1 = 100)],
  xaxis: (ticks: range(1, 5), subticks: none),
  legend: (position: (100% + 0.5em, 0%)),
  ..bb.split(by-product, "product").map(((product, f)) =>
    lq.plot(..bb.col(f, ("quarter", "index")), mark: "o", label: product)),
)
```)

== Bars by category

Bars stand at positions 0, 1, 2, …, and the axis ticks name them. Sorting first orders the
bars by size:

#example(```
#let by-region = bb.pipe(sales,
  bb.group-by("region", units: bb.sum("units")),
  bb.sort("units", desc: true),
)
#let regions = bb.col(by-region, "region")
#lq.diagram(width: 8cm, height: 4cm, ylabel: [Units],
  xaxis: (ticks: regions.enumerate(), subticks: none), yaxis: (exponent: 0),
  lq.bar(range(regions.len()), bb.col(by-region, "units")),
)
```)

`pivot` gives one column per series. Side by side, each series moves over by its `offset`,
so the bars of a group are centred on its tick:

#example(```
#let p = bb.pivot(sales, "region", columns: "product",
  value: bb.sum("units"), fill: 0)
#let regions = bb.col(p, "region")
#let products = bb.names(p).slice(1)
#let x = range(regions.len())
#let w = 0.8 / products.len()
#lq.diagram(width: 10cm, height: 4.5cm, ylabel: [Units],
  xaxis: (ticks: regions.enumerate(), subticks: none),
  legend: (position: (100% + 0.5em, 0%)),
  ..products.enumerate().map(((i, product)) => lq.bar(x, bb.col(p, product),
    offset: (i - (products.len() - 1) / 2) * w, width: w, label: product)),
)
```)

Stacked, each series starts where the ones before it end; with `normalize: "rows"` the
stacks show each region's mix and reach 1:

#example(```
#let p = bb.pivot(sales, "region", columns: "product",
  value: bb.sum("units"), fill: 0, normalize: "rows")
#let regions = bb.col(p, "region")
#let products = bb.names(p).slice(1)
#let x = range(regions.len())
#let base = (0,) * regions.len()
#let bars = ()
#for product in products {
  let top = base.zip(bb.col(p, product)).map(((b, v)) => b + v)
  bars.push(lq.bar(x, top, base: base, label: product))
  base = top
}
#lq.diagram(width: 10cm, height: 4.5cm, ylabel: [Share of units],
  xaxis: (ticks: regions.enumerate(), subticks: none),
  legend: (position: (100% + 0.5em, 0%)),
  ..bars,
)
```)

== Means with error bars

`ci-low` and `ci-high` give a confidence interval for each group's mean; Lilaq's `yerr` takes
the distances above and below the mean:

#example(```
#let m = bb.pipe(sales,
  bb.group-by("region", mean: bb.mean("units"),
    low: bb.ci-low("units"), high: bb.ci-high("units")),
  bb.mutate(up: "high - mean", down: "mean - low"),
)
#let regions = bb.col(m, "region")
#let n = regions.len()
#lq.diagram(width: 8cm, height: 4.5cm, ylabel: [Mean units per order (95% CI)],
  xaxis: (ticks: regions.enumerate(), subticks: none, lim: (-0.5, n - 0.5)),
  lq.plot(range(n), bb.col(m, "mean"),
    yerr: (p: bb.col(m, "up"), m: bb.col(m, "down")), stroke: none, mark: "o"),
)
```)

== Scatter with a fitted line

`ols` gives the line's coefficients (it leaves out rows with a missing value, as the
scatter does here); draw the line between the smallest and largest price:

#example(```
#let fit = bb.ols(sales, "units", "price")
#let (x, y) = bb.col(bb.drop-missing(sales, "price"), ("price", "units"))
#let ends = (calc.min(..x), calc.max(..x))
#lq.diagram(width: 9cm, height: 4.5cm, xlabel: [Price], ylabel: [Units],
  lq.scatter(x, y),
  lq.plot(ends, ends.map(v => fit.coef.intercept + fit.coef.price * v), mark: none,
    label: [Fit: $R^2$ = #calc.round(fit.r2, digits: 2)]),
)
```)

== Distributions

#fn("hist(t, name, bins: 10)")[
  Counts a number column's values into bins, as a frame with columns `start`, `end` and
  `count`. `bins` is a whole number of equal-width bins between the smallest and largest value, or
  an ascending array of edges. Each bin includes its start; the last also includes its end.
  Missing values and values outside the edges are not counted. A column with a single
  distinct value gets its bins spread over that value ± 0.5, as NumPy does (wider for very
  large values).
]

#example(```
#let h = bb.hist(sales, "units", bins: (0, 40, 80, 120, 160, 200))
#lq.diagram(width: 10cm, height: 4cm, xlabel: [Units per order], ylabel: [Orders],
  lq.bar(..bb.col(h, ("start", "count")), align: left, width: 40),
)
```)

#fn("box-stats(t, name, by: none, whisker: 1.5)")[
  Box-plot statistics of a number column in the form `lq.boxplot` accepts: median, quartiles
  (type 7), mean, whiskers reaching the furthest values within `whisker` × the
  interquartile range of the box, and the values beyond them as outliers. Without `by`, it
  returns one dictionary; with `by`, a dictionary of group label to statistics, sorted by
  group when the groups can be sorted. Rows with a missing group or value are left out.
]

#example(```
#let b = bb.box-stats(sales, "units", by: "region")
#lq.diagram(width: 10cm, height: 4.5cm, ylabel: [Units],
  xaxis: (ticks: b.keys().enumerate(start: 1), subticks: none),
  lq.boxplot(..b.values()),
)
```)

= Recipes

Short answers to common questions. Most use formulas (in `mutate` and `filter`), which can
run any Typst code.

*Data from JSON, YAML or TOML.* `from-rows` takes an array of dictionaries, which is what
Typst's loaders give for a list of records; missing keys become `none`.

```typ
#let orders = bb.from-rows(json(path("orders.json")))
```

*Text tests.* Formulas can call string methods and regular expressions.

```typ
bb.filter("product.contains(\"Co\")")
bb.filter("region.starts-with(\"N\")")
bb.mutate(code: "upper(region.slice(0, 1))")
```

*Dates.* Formulas give parts of a date, `period` gives months, quarters and weeks to group
by, and subtracting dates gives a duration.

```typ
bb.mutate(month: "date.month()", day: "date.display(\"[weekday]\")")
bb.mutate(age: bb.expr("(today - date).days()", today: datetime.today()))
```

*Categories from conditions* (pandas' `np.select`): an `if` chain in a formula, then
`levels` so that the categories sort in that order.

```typ
bb.mutate(size: `if units >= 100 {"L"} else if units >= 50 {"M"} else {"S"}`)
bb.levels(size: ("S", "M", "L"))
```

*Each row's share of its group.* Put the group's total on every row, then divide:

#example(```
#bb.table(bb.pipe(sales,
  bb.group-by("region", "product", units: bb.sum("units")),
  bb.mutate(region-units: bb.sum("units"), by: "region"),
  bb.mutate(share: "units / region-units"),
  bb.head(3),
), format: (share: bb.percent(digits: 1)))
```)

*The top row of each group.* Sort, then keep the first row per group. For each customer's
first order, sort by date instead, or number the orders with `row-number`.

```typ
bb.pipe(sales, bb.sort("units", desc: true), bb.head(1, by: "region"))
bb.mutate(n: bb.row-number(), by: "customer")
```
