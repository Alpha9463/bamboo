#import "frame.typ": fail, is-frame, expect-frame, expect-columns, make, build, take, rows, key-of, all-missing, unify-dates, label-of
#import "agg.typ": is-agg

// Makes a verb usable both ways: `verb(t, ..args)` applies it now;
// `verb(..args)` without a frame returns a step for `pipe`.
#let verb(name, impl) = (..args) => {
  let pos = args.pos()
  if pos.len() > 0 and is-frame(pos.first()) { impl(..args) }
  // a step's first argument is a column name, function or count; anything else is a misplaced frame
  else if pos.len() > 0 and type(pos.first()) not in (str, function, int) { expect-frame(name, pos.first()) }
  else { t => { expect-frame(name, t); impl(t, ..args) } }
}

#let no-named(fn, args) = if args.named().len() > 0 {
  fail(fn, "unexpected argument " + repr(args.named().keys().first()))
}

/// Applies steps in order: `pipe(t, filter(r => r.x > 0), sort("x"))`.
#let pipe(t, ..steps) = {
  expect-frame("pipe", t)
  no-named("pipe", steps)
  for (i, f) in steps.pos().enumerate() {
    if type(f) != function { fail("pipe", "step " + str(i + 1) + " is " + str(type(f)) + ", not a function") }
    t = f(t)
    if not is-frame(t) { fail("pipe", "step " + str(i + 1) + " returned " + str(type(t)) + ", not a frame") }
  }
  t
}

/// Keeps only the named columns, in the given order.
#let select = verb("select", (t, ..names) => {
  no-named("select", names)
  let names = names.pos()
  expect-columns("select", t, names)
  if names.dedup().len() != names.len() { fail("select", "a column is listed twice") }
  make(names.map(n => (n, t.schema.at(n))).to-dict(), names.map(n => (n, t.cols.at(n))).to-dict(), t.n)
})

/// Removes the named columns.
#let drop = verb("drop", (t, ..names) => {
  no-named("drop", names)
  let names = names.pos()
  expect-columns("drop", t, names)
  let keep = t.cols.keys().filter(n => n not in names)
  make(keep.map(n => (n, t.schema.at(n))).to-dict(), keep.map(n => (n, t.cols.at(n))).to-dict(), t.n)
})

/// Renames columns, written `new: "old"`. Column order is kept.
#let rename = verb("rename", (t, ..pairs) => {
  if pairs.pos().len() > 0 { fail("rename", "write renames as new: \"old\"") }
  let mapping = (:)
  for (new, old) in pairs.named() {
    expect-columns("rename", t, (old,))
    if old in mapping { fail("rename", "column " + repr(old) + " is renamed twice") }
    mapping.insert(old, new)
  }
  let names = t.cols.keys().map(k => mapping.at(k, default: k))
  if names.dedup().len() != names.len() { fail("rename", "the new names would duplicate a column") }
  make(
    t.schema.keys().zip(names).map(((k, n)) => (n, t.schema.at(k))).to-dict(),
    t.cols.keys().zip(names).map(((k, n)) => (n, t.cols.at(k))).to-dict(),
    t.n,
  )
})

/// Keeps the rows for which `pred(row)` is true; `row` is a dictionary of the row's values.
#let filter = verb("filter", (t, ..args) => {
  no-named("filter", args)
  let pred = args.pos().at(0, default: none)
  if type(pred) != function or args.pos().len() != 1 { fail("filter", "expected one function, e.g. r => r.x > 0") }
  let keep = ()
  for (i, r) in rows(t).enumerate() {
    let ok = pred(r)
    if type(ok) != bool { fail("filter", "the function must return true or false, but returned " + str(type(ok))) }
    if ok { keep.push(i) }
  }
  take(t, keep)
})

/// Adds or replaces columns, written `name: row => value` (or `name: array` of values).
/// Every function sees the original row, so a new column can't use another one made in the same call.
#let mutate = verb("mutate", (t, ..cols) => {
  if cols.pos().len() > 0 { fail("mutate", "write new columns as name: row => value") }
  let all = if cols.named().values().any(f => type(f) == function) { rows(t) } else { () }
  let added = (:)
  for (name, f) in cols.named() {
    added.insert(name, if type(f) == function { all.map(f) }
      else if type(f) == array and f.len() == t.n { f }
      else { fail("mutate", "column " + repr(name) + " must be a function or an array of " + str(t.n) + " values") })
  }
  // only new and replaced columns are typed again; the rest keep their types
  let new = build("mutate", added, t.n)
  make(t.schema + new.schema, t.cols + new.cols, t.n)
})

#let sortable = (int, float, str, bool, datetime)

/// Sorts rows by one or more columns. Missing values go last; equal rows keep their order.
#let sort = verb("sort", (t, ..keys, desc: false) => {
  no-named("sort", keys)
  let keys = keys.pos()
  if keys.len() == 0 { fail("sort", "name at least one column to sort by") }
  if type(desc) != bool { fail("sort", "desc must be true or false") }
  expect-columns("sort", t, keys)
  for k in keys {
    if t.schema.at(k) not in sortable { fail("sort", "column " + repr(k) + " has type " + repr(t.schema.at(k)) + ", which can't be sorted") }
  }
  let cols = keys.map(k => t.cols.at(k))
  // Each row sorts by a flat key (flag, value, flag, value, …, ±index, index); flat
  // arrays compare about 100× faster than nested ones. Descending sorts ascending
  // with flags and index flipped, then reverses: values descend, missing values
  // still come last, and ties keep their original order.
  let (present, missing, sign) = if desc { (1, 0, -1) } else { (0, 1, 1) }
  let keyed = range(t.n).map(i => {
    let k = ()
    for c in cols {
      let v = c.at(i)
      k += if v == none { (missing, 0) } else { (present, v) }
    }
    k + (sign * i, i)
  })
  let order = keyed.sorted().map(k => k.last())
  take(t, if desc { order.rev() } else { order })
})

#let count-arg(fn, n) = {
  if n.pos().len() > 1 { fail(fn, "expected at most one row count") }
  let n = n.pos().at(0, default: 5)
  if type(n) != int or n < 0 { fail(fn, "the row count must be a non-negative integer") }
  n
}

/// The first `n` rows (default 5).
#let head = verb("head", (t, ..n) => {
  no-named("head", n)
  take(t, range(calc.min(count-arg("head", n), t.n)))
})

/// The last `n` rows (default 5).
#let tail = verb("tail", (t, ..n) => {
  no-named("tail", n)
  take(t, range(calc.max(0, t.n - count-arg("tail", n)), t.n))
})

/// Groups rows by the named key columns and computes one row per group,
/// e.g. `group-by(t, "region", total: sum("revenue"), n: count())`.
/// Groups are sorted by their keys (missing keys last) when every key column can be
/// sorted (int, float, str, bool, datetime); otherwise they keep first-seen order.
/// With no keys, the whole frame is one group.
#let group-by = verb("group-by", (t, ..args) => {
  let keys = args.pos()
  let aggs = args.named()
  expect-columns("group-by", t, keys)
  if keys.dedup().len() != keys.len() { fail("group-by", "a key column is listed twice") }
  if aggs.len() == 0 { fail("group-by", "name at least one aggregation, e.g. total: bamboo.sum(\"x\")") }
  for (name, a) in aggs {
    if not is-agg(a) { fail("group-by", repr(name) + " must be an aggregation such as bamboo.sum(\"x\"), found " + str(type(a))) }
    if name in keys { fail("group-by", repr(name) + " is already a key column") }
    if a.col != none {
      expect-columns("group-by", t, (a.col,))
      let ty = t.schema.at(a.col)
      // an all-missing column is typed str but stands for any type
      if a.needs != none and ty not in a.needs and not all-missing(t.cols.at(a.col)) {
        fail("group-by", a.fn + "(" + repr(a.col) + ") needs a column of type " + a.needs.map(repr).join(" or ") + ", but it has type " + repr(ty))
      }
    }
  }

  // Rows per group, in first-seen order; groups are told apart by the repr of their key values.
  // Keys are built with zip: passing whole columns to a function called per row
  // would make Typst hash each column on every call (quadratic time).
  let key-cols = keys.map(k => t.cols.at(k))
  let groups = (:)
  if keys.len() > 0 {
    for (i, id) in array.zip(..key-cols).map(key-of).enumerate() {
      if id in groups { groups.at(id).push(i) } else { groups.insert(id, (i,)) }
    }
  }
  let members = if keys.len() == 0 { (range(t.n),) } else { groups.values() }

  let out = (:)
  for (k, c) in keys.zip(key-cols) { out.insert(k, members.map(m => c.at(m.first()))) }
  for (name, a) in aggs {
    let vals = if a.col == none { members } else {
      let c = t.cols.at(a.col)
      // a loop, not `m.map(i => c.at(i))`: a new closure per group would capture,
      // and so hash, the whole column each time (quadratic in the number of groups)
      members.map(m => { let vs = (); for i in m { vs.push(c.at(i)) }; vs })
    }
    out.insert(name, vals.map(a.reduce))
  }
  let result = build("group-by", out, members.len())
  for k in keys { result.schema.insert(k, t.schema.at(k)) } // keep key types even if every key is missing
  for (name, a) in aggs {
    if a.gives == none or not all-missing(result.cols.at(name)) { continue }
    result.schema.insert(name, if a.gives == "same" { t.schema.at(a.col) } else { a.gives })
  }
  // `sum` gives 0 for a group with no values; in a float column that should be 0.0
  for (name, a) in aggs {
    if a.gives == "same" and t.schema.at(a.col) == float and result.schema.at(name) == int {
      result.schema.insert(name, float)
      result.cols.insert(name, result.cols.at(name).map(v => if v == none { none } else { float(v) }))
    }
  }
  let sortable = (int, float, str, bool, datetime)
  if keys.len() > 0 and keys.all(k => t.schema.at(k) in sortable) { sort(result, ..keys) } else { result }
})

/// Spreads long data into a wide table: one row per combination of the `index`
/// columns, one new column per distinct value of `columns` (named after it), each
/// cell the `value` aggregation over the matching rows. Combinations with no rows get
/// `fill`, which must have the same type as the values (numbers may mix).
/// e.g. `pivot(t, "region", columns: "year", value: sum("sales"), fill: 0)`.
#let pivot = verb("pivot", (t, ..index, columns: none, value: none, fill: none) => {
  no-named("pivot", index)
  let index = index.pos()
  if type(columns) != str { fail("pivot", "columns must name the column whose values become new columns, e.g. columns: \"year\"") }
  if not is-agg(value) { fail("pivot", "value must be an aggregation, e.g. value: bamboo.sum(\"sales\")") }
  expect-columns("pivot", t, index + (columns,))
  if columns in index { fail("pivot", repr(columns) + " can't be both an index column and the columns column") }
  if index.dedup().len() != index.len() { fail("pivot", "an index column is listed twice") }
  if value.col != none {
    expect-columns("pivot", t, (value.col,))
    let ty = t.schema.at(value.col)
    if value.needs != none and ty not in value.needs and not all-missing(t.cols.at(value.col)) {
      fail("pivot", value.fn + "(" + repr(value.col) + ") needs a column of type " + value.needs.map(repr).join(" or ") + ", but it has type " + repr(ty))
    }
  }
  if none in t.cols.at(columns) { fail("pivot", "column " + repr(columns) + " has missing values; filter or replace them first") }
  let vname = "__pivot-value"
  let g = group-by(t, ..index, columns, ..((vname): value))

  // new columns, in sorted order of their values when those can be sorted
  let col-keys = (:)
  for k in t.cols.at(columns) { let id = key-of((k,)); if id not in col-keys { col-keys.insert(id, k) } }
  let ids = col-keys.keys()
  if col-keys.values().all(k => type(k) in sortable) { ids = ids.sorted(key: id => col-keys.at(id)) }
  let labels = ids.map(id => label-of(col-keys.at(id)))
  let seen = index.map(k => (k, none)).to-dict()
  for l in labels {
    if l in seen { fail("pivot", "two output columns would both be named " + repr(l)) }
    seen.insert(l, none)
  }
  let pos = ids.enumerate().map(((i, id)) => (id, i)).to-dict()

  // walk the grouped rows; each new index combination starts a row of `fill`
  let rows-of = (:)
  let index-out = index.map(_ => ())
  let cells = ids.map(_ => ())
  let (gk, gc, gv) = (index.map(k => g.cols.at(k)), g.cols.at(columns), g.cols.at(vname))
  for i in range(g.n) {
    let kv = gk.map(c => c.at(i))
    let rid = key-of(kv)
    if rid not in rows-of {
      rows-of.insert(rid, rows-of.len())
      for (j, v) in kv.enumerate() { index-out.at(j).push(v) }
      for j in range(cells.len()) { cells.at(j).push(fill) }
    }
    cells.at(pos.at(key-of((gc.at(i),)))).at(rows-of.at(rid)) = gv.at(i)
  }
  let n = rows-of.len()
  let vty = g.schema.at(vname)
  if fill != none and not all-missing(gv) and type(fill) != vty and not (type(fill) in (int, float) and vty in (int, float)) {
    fail("pivot", "fill has type " + repr(type(fill)) + ", but the values have type " + repr(vty))
  }
  let out = index.zip(index-out).to-dict() + labels.zip(cells).to-dict()
  let result = build("pivot", out, n)
  for k in index { result.schema.insert(k, t.schema.at(k)) }
  for l in labels { if all-missing(result.cols.at(l)) { result.schema.insert(l, g.schema.at(vname)) } }
  result
})

#let join-impl(left, right, on: none, how: "inner", suffix: "_right") = {
  expect-frame("join", right)
  let on = if type(on) == str { (on,) } else if type(on) == array and on.len() > 0 { on } else {
    fail("join", "on must name the key column(s), e.g. on: \"id\" or on: (\"a\", \"b\")")
  }
  if how not in ("inner", "left", "full", "semi", "anti") {
    fail("join", "how must be \"inner\", \"left\", \"full\", \"semi\" or \"anti\", found " + repr(how))
  }
  if type(suffix) != str or suffix == "" { fail("join", "suffix must be a non-empty string") }
  expect-columns("join", left, on)
  expect-columns("join", right, on)
  for k in on {
    let (a, b) = (left.schema.at(k), right.schema.at(k))
    // an all-missing column is typed str but stands for any type, so it can join anything
    if a != b and not (all-missing(left.cols.at(k)) or all-missing(right.cols.at(k))) {
      fail("join", "key " + repr(k) + " is " + repr(a) + " on the left but " + repr(b) + " on the right")
    }
  }

  // Index the right rows by key. Missing keys never match (as in SQL). Keys are
  // built with zip, never by passing whole columns to a per-row function.
  let key-ids(t) = array.zip(..on.map(k => t.cols.at(k))).map(kv => if none in kv { none } else { key-of(kv) })
  let lids = key-ids(left)
  let index = (:)
  for (j, id) in key-ids(right).enumerate() {
    if id == none { continue }
    if id in index { index.at(id).push(j) } else { index.insert(id, (j,)) }
  }
  let matches(i) = {
    let id = lids.at(i)
    if id == none { () } else { index.at(id, default: ()) }
  }

  if how in ("semi", "anti") {
    return take(left, range(left.n).filter(i => (matches(i).len() > 0) == (how == "semi")))
  }

  // Row pairs (left index, right index); `none` marks the side without a match.
  let pairs = ()
  let used = (:)
  for i in range(left.n) {
    let ms = matches(i)
    for j in ms { pairs.push((i, j)) }
    if ms.len() == 0 and how != "inner" { pairs.push((i, none)) }
    if how == "full" { for j in ms { used.insert(str(j), true) } }
  }
  if how == "full" {
    for j in range(right.n) { if str(j) not in used { pairs.push((none, j)) } }
  }

  let pick(col, idx) = idx.map(i => if i == none { none } else { col.at(i) })
  let li = pairs.map(p => p.first())
  let ri = pairs.map(p => p.last())
  let schema = (:)
  let cols = (:)
  for (k, c) in left.cols {
    // a full join's key values may all come from the right when the left keys are all missing
    let from-right = k in on and how == "full" and all-missing(c) and not all-missing(right.cols.at(k))
    schema.insert(k, if from-right { right.schema.at(k) } else { left.schema.at(k) })
    // Unmatched right rows (full join) take their key values from the right.
    // a date-only key joined to a datetime key would mix the two, so dates become midnight
    cols.insert(k, if k in on { unify-dates(pairs.map(((i, j)) => if i == none { right.cols.at(k).at(j) } else { c.at(i) })) } else { pick(c, li) })
  }
  for (k, c) in right.cols {
    if k in on { continue }
    let name = if k in left.cols { k + suffix } else { k }
    if name in cols { fail("join", "column " + repr(name) + " would appear twice; choose another suffix") }
    schema.insert(name, right.schema.at(k))
    cols.insert(name, pick(c, ri))
  }
  make(schema, cols, pairs.len())
}

/// Joins two frames on key columns: `join(left, right, on: "id", how: "left")`.
/// - how: "inner" (matching rows), "left" (all left rows), "full" (all rows),
///   "semi" (left rows with a match), "anti" (left rows without one).
/// - Right columns whose names clash get `suffix` (default "_right").
/// Missing key values never match. In `pipe`, write `join(right, on: "id")`.
#let join(..args) = {
  for k in args.named().keys() {
    if k not in ("on", "how", "suffix") { fail("join", "unexpected argument " + repr(k)) }
  }
  let pos = args.pos()
  if pos.len() == 2 and is-frame(pos.first()) {
    expect-frame("join", pos.last())
    join-impl(..args)
  } else if pos.len() == 1 {
    expect-frame("join", pos.first())
    t => { expect-frame("join", t); join-impl(t, ..args) }
  } else {
    fail("join", "expected two frames, e.g. join(left, right, on: \"id\")")
  }
}
