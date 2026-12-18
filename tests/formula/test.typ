#import "/src/lib.typ" as bb

#let t = bb.from-cols((
  name: ("a", "bb", "c", "dd", "e"),
  score: (3, none, 1, 3, 2),
  w: (1.0, 2.0, 3.0, 4.0, 5.0),
))

// mutate: formulas match the equivalent function, and a missing input gives none
#assert.eq(bb.col(bb.mutate(t, s2: "score * 2"), "s2"), (6, none, 2, 6, 4))
#assert.eq(bb.mutate(t, x: "score * w"), bb.mutate(t, x: r => if r.score == none { none } else { r.score * r.w }))
#assert.eq(bb.schema(bb.mutate(t, x: "score * w")).x, float)
#assert.eq(bb.col(bb.mutate(t, x: `if w > 2 { "big" } else { "small" }`), "x"), ("small", "small", "big", "big", "big"))
#assert.eq(bb.col(bb.mutate(t, x: "let d = w * 2\nd + 1"), "x"), (3.0, 5.0, 7.0, 9.0, 11.0)) // a block of code
#assert.eq(bb.col(bb.mutate(t, x: "calc.round(w / 3, digits: 2)"), "x"), (0.33, 0.67, 1.0, 1.33, 1.67))
#assert.eq(bb.col(bb.mutate(t, x: "1"), "x"), (1,) * 5) // no columns used
#assert.eq(bb.pipe(t, bb.mutate(x: "w + 1")), bb.mutate(t, x: "w + 1"))

// a column name inside a string, or after a dot, is not a use of that column
#let u = bb.mutate(t, len: (none,) * 5)
#assert.eq(bb.col(bb.mutate(u, x: `name + "score"`), "x"), ("ascore", "bbscore", "cscore", "ddscore", "escore"))
#assert.eq(bb.col(bb.mutate(u, x: "name.len()"), "x"), (1, 2, 1, 2, 1))

// names with hyphens and non-ASCII letters work; other names need a function
#let h = bb.from-cols((avg-w: (1, 2), größe: (3, 4), "unit price": (5, 6)))
#assert.eq(bb.col(bb.mutate(h, x: "avg-w * größe"), "x"), (3, 8))
#assert(catch(() => bb.mutate(t, x: "w-score")).contains("put spaces around the minus: w - score.")) // Typst reads one name
#assert(catch(() => bb.mutate(t, x: "nope * 2")).contains("the formula uses \"nope\", which is not a column. The columns are"))
// typos and names a formula can't reach are named, with the columns
#let tq = bb.from-cols((price: (1, 2), qty: (3, 4), "unit price": (5, 6), Region: ("a", "b")))
#assert(catch(() => bb.mutate(tq, x: "price * qtty")).contains("\"qtty\", which is not a column. Did you mean \"qty\"? The columns are \"price\", \"qty\", \"unit price\", \"Region\"."))
#assert(catch(() => bb.filter(tq, "region == \"a\"")).contains("Did you mean \"Region\"?"))
#assert(catch(() => bb.mutate(tq, x: "unit * 2")).contains("use a function such as r => r.at(\"unit price\")"))
#assert(catch(() => bb.mutate(tq, x: "price * rate")).contains("pass it with expr"))
#assert(catch(() => bb.mutate(tq, x: bb.expr("price * rat", rate: 2))).contains("not a column or a value passed to expr. Did you mean \"rate\"?"))
// names Typst defines, and names the formula binds itself, are left alone
#assert.eq(bb.col(bb.mutate(tq, x: "calc.round(price / 3, digits: 2) + str(qty).len()"), "x"), (1.33, 1.67))
#assert.eq(bb.col(bb.mutate(tq, x: "let r = 2; price * r"), "x"), (2, 4))

// expr passes values from the document
#let rate = 1.5
#assert.eq(bb.col(bb.mutate(t, x: bb.expr(`w * rate`, rate: rate)), "x"), (1.5, 3.0, 4.5, 6.0, 7.5))
#assert.eq(bb.filter(t, bb.expr("w > lim", lim: 3)), bb.filter(t, "w > 3"))
#assert(catch(() => bb.mutate(t, x: bb.expr("w * w", w: 2))).contains("both a column and a value"))
#assert(catch(() => bb.expr()).contains("expected one formula"))
#assert(catch(() => bb.expr(5)).contains("must be a string or raw text"))

// filter: rows where the formula uses a missing value are left out
#assert.eq(bb.col(bb.filter(t, "score > 1"), "name"), ("a", "dd", "e"))
#assert.eq(bb.filter(t, `name == "bb" or w > 4`), bb.filter(t, r => r.name == "bb" or r.w > 4))
#assert.eq(bb.pipe(t, bb.filter(`w > 2`)), bb.filter(t, "w > 2"))
#assert.eq(bb.pipe(t, bb.filter("w > 2")), bb.filter(t, "w > 2"))
#assert(catch(() => bb.filter(t, "w")).contains("the formula must return true or false, but returned float for row 1"))
#assert(catch(() => bb.filter(t, r => r.w)).contains("the function must return true or false"))
#assert(catch(() => bb.filter(t, "")).contains("the formula is empty"))
#assert(catch(() => bb.filter(t, 5)).contains("expected one formula or function"))

// no rows: formulas run on nothing
#let empty = bb.filter(t, "w > 99")
#assert.eq(bb.nrow(bb.mutate(empty, x: "w * 2")), 0)
#assert.eq(bb.nrow(bb.filter(empty, "w > 1")), 0)

// errors
#assert(catch(() => bb.mutate(t, x: 5)).contains("must be a formula, a function, an aggregation, a column operation or an array of 5 values"))

// comments, argument names and dictionary keys don't count as using a column
#let k = bb.from-cols((name: ("a", "bb", "c"), score: (3, none, 1), w: (1.0, 2.0, 3.0), digits: (none, none, none)))
#assert.eq(bb.col(bb.filter(k, "w > 0 // not score"), "name"), ("a", "bb", "c"))
#assert.eq(bb.col(bb.filter(k, "w > 0 /* score */"), "name"), ("a", "bb", "c"))
#assert.eq(bb.col(bb.mutate(k, x: "calc.round(w / 3, digits: 2)"), "x"), (0.33, 0.67, 1.0))
#assert.eq(bb.col(bb.mutate(k, x: "(score: w).score"), "x"), (1.0, 2.0, 3.0))
#assert.eq(bb.col(bb.filter(k, "(w > 0 // the \"best\n  and score > 2) // \"x"), "name"), ("a",))
#assert.eq(bb.col(bb.mutate(k, x: "1 // one"), "x"), (1, 1, 1))
#assert.eq(bb.col(bb.mutate(k, x: "let d = w * 2\nd + 1"), "x"), (3.0, 5.0, 7.0))

// a missing value in any used column gives none
#let m2 = bb.from-cols((a: (1, none, 3, 4), b: (1, 2, none, 4)))
#assert.eq(bb.col(bb.mutate(m2, x: "a + b"), "x"), (2, none, none, 8))

// pipe steps: mutate with raw text and expr, filter with expr
#assert.eq(bb.pipe(t, bb.mutate(x: `w * 2`)), bb.mutate(t, x: "w * 2"))
#assert.eq(bb.pipe(t, bb.mutate(x: bb.expr("w * f", f: 2))), bb.mutate(t, x: "w * 2"))
#assert.eq(bb.pipe(t, bb.filter(bb.expr("w > f", f: 2))), bb.filter(t, "w > 2"))
#assert(catch(() => bb.sort(`w`)).contains("expected a frame (or, for a pipe step, a column name or function), found content"))


// no rows: a formula that uses no column doesn't run
#assert.eq(bb.nrow(bb.mutate(bb.head(t, 0), x: "1 / 0")), 0)

// a column after a minus or a spread is a use; a field, method or unit is not
#assert.eq(bb.col(bb.mutate(k, x: "-score"), "x"), (-3, none, -1))
#assert.eq(bb.col(bb.mutate(k, x: "w*-score"), "x"), (-3.0, none, -3.0))
#assert.eq(bb.col(bb.mutate(k, x: "2-score"), "x"), (-1, none, 1))
#assert.eq(bb.col(bb.filter(k, "-score < -2"), "name"), ("a",))
#let sp = bb.from-cols((xs: ((1, 5), (2, 3)), euclid: (none, none), pt: (none, none)))
#assert.eq(bb.col(bb.mutate(sp, x: "calc.max(..xs)"), "x"), (5, 3))
#assert.eq(bb.col(bb.mutate(sp, x: "calc.rem-euclid(7, 3) * 2pt"), "x"), (2pt, 2pt))

// nested block comments, and a hyphenated local name
#assert.eq(bb.col(bb.filter(k, "w > 0 /* /* */ score */"), "name"), ("a", "bb", "c"))
#assert.eq(bb.col(bb.mutate(k, x: "let w-score = 1\nw-score + w"), "x"), (2.0, 3.0, 4.0))

// filter: a formula that itself gives none is an error, not a dropped row
#assert(catch(() => bb.filter(k, "if w > 2 { true }")).contains("returned none for row 1"))

// content: `#name` is a use even before a colon; plain words, quotes and URLs in content are not code
#assert.eq(bb.mutate(k, x: "[#name: #w]"), bb.mutate(k, x: r => [#r.name: #r.w]))
// a word in content that names a column counts as a use (the safe side: it can only blank rows)
#assert.eq(bb.col(bb.mutate(k, x: "[score #name]"), "x").at(1), none)
#assert.eq(bb.col(bb.mutate(k, x: "([5\"], w).last()"), "x"), (1.0, 2.0, 3.0))
#assert.eq(bb.mutate(k, x: "[see https://x.org #w]"), bb.mutate(k, x: r => [see https://x.org #r.w]))
#assert.eq(bb.mutate(k, x: "[#calc.round(w * score)]"), bb.mutate(k, x: r => if r.score == none { none } else [#calc.round(r.w * r.score)]))
#assert.eq(bb.col(bb.mutate(k, x: "(`\"`, w).last()"), "x"), (1.0, 2.0, 3.0))
#assert.eq(bb.col(bb.mutate(k, x: "(```a \" // score```, w).last()"), "x"), (1.0, 2.0, 3.0))

// strings with escapes, empty and nested comments, line breaks other than \n
#assert.eq(bb.col(bb.mutate(k, x: "\"a\\\"b\" + name"), "x"), ("a\"ba", "a\"bbb", "a\"bc"))
#assert.eq(bb.col(bb.filter(k, "w > 0 /**/ and true /*/ score */"), "name"), ("a", "bb", "c"))
#assert.eq(bb.col(bb.filter(k, "(w > 0 // c\rand score > 2)"), "name"), ("a",))
#assert(catch(() => bb.mutate(k, x: "\"open + w")).contains("unclosed"))

// hyphenated names bound in the formula work
#assert.eq(bb.col(bb.mutate(k, x: "let (w-score, z) = (1, 2)\nw-score + w"), "x"), (2.0, 3.0, 4.0))
#assert.eq(bb.col(bb.mutate(k, x: "(w-score => w-score * 2)(w)"), "x"), (2.0, 4.0, 6.0))
#assert.eq(bb.mutate(k, x: "[w-2 #name]"), bb.mutate(k, x: r => [w-2 #r.name]))

// code embedded in content: keywords, method chains, strings, escapes, blocks, comments, raw
#assert.eq(bb.mutate(k, x: "[#if w > 2 [big] else [small]]"), bb.mutate(k, x: r => [#if r.w > 2 [big] else [small]]))
#assert.eq(bb.mutate(k, x: "[#for i in range(int(w)) [x]]"), bb.mutate(k, x: r => [#for i in range(int(r.w)) [x]]))
#assert.eq(bb.mutate(k, x: "[#let v = w * 2; #v]"), bb.mutate(k, x: r => [#let v = r.w * 2; #v]))
#assert.eq(bb.mutate(k, x: "[#str(w).replace(\"1\", name)]"), bb.mutate(k, x: r => [#str(r.w).replace("1", r.name)]))
#let ty = bb.from-cols((type: ("a", "b"), w: (1, 2)))
#assert.eq(bb.col(bb.mutate(ty, x: "[#if type == \"a\" [yes] else [no]]"), "x"), ([yes], [no]))
#assert.eq(bb.mutate(k, x: "[\\# \\] #w]"), bb.mutate(k, x: r => [\# \] #r.w]))
#assert.eq(bb.mutate(k, x: "[#{ w * 2 } #[#name]]"), bb.mutate(k, x: r => [#{ r.w * 2 } #[#r.name]]))
#assert.eq(bb.mutate(k, x: "[a /* ] */ #w]"), bb.mutate(k, x: r => [a /* ] */ #r.w]))
#assert.eq(bb.mutate(k, x: "[`a```#w]"), bb.mutate(k, x: r => [`a```#r.w]))
#assert.eq(bb.col(bb.mutate(k, x: "(````a ``` score````, ``, w).last()"), "x"), (1.0, 2.0, 3.0))
#assert.eq(bb.mutate(k, x: "[$w + 1$]"), bb.mutate(k, x: r => { let w = r.w; [$w + 1$] }))

// round 5: text inside content can't hide a column, and math names count
#let k5 = bb.from-cols((name: ("a", "bb"), w: (1.0, 2.0), price: (2, 3), qty: (5, 7), type: ("x", "y")))
#let same(f, g) = assert.eq(bb.mutate(k5, x: f), bb.mutate(k5, x: g))
#same("[#\"`\" #w]", r => [#"`" #r.w])
#same("[a // don't `x\n#w]", r => [a // don't `x
#r.w])
#same("[a /* ` */ #w]", r => [a /* ` */ #r.w])
#same("[a // ]\n\" #w]", r => [a // ]
" #r.w])
#same("[#\"]\" #w \" ]", r => [#"]" #r.w " ])
#same("[$(0, 1]$ \" #w]", r => [$(0, 1]$ " #r.w])
#same("[#\"]\" #type \" ]", r => [#"]" #r.type " ])
#same("$price: 1$", r => { let price = r.price; $price: 1$ })
#same("[$price-qty$]", r => { let (price, qty) = (r.price, r.qty); [$price-qty$] })
#same("$price_qty$", r => { let (price, qty) = (r.price, r.qty); $price_qty$ })
#same("$2price$", r => { let price = r.price; $2price$ })
#same("($\\\"$, w).last()", r => r.w)
// keys: a name after `(` or `,` and before a colon is a key; elsewhere it is a use
#let kr = bb.from-cols((region: ("N", "S"), units: (3, 4), keyword: ("a", "b")))
#assert.eq(bb.col(bb.mutate(kr, x: `("units-" + region: units)`), "x"), ((units-N: 3), (units-S: 4)))
#assert.eq(bb.mutate(kr, x: "show keyword: strong\n[abc]"), bb.mutate(kr, x: r => { show r.keyword: strong; [abc] }))
#assert.eq(bb.col(bb.mutate(kr, x: "let f(units-x) = 1\nf(2) + units"), "x"), (4, 5))
#same("(price-qty: w).at(\"price-qty\")", r => r.w)

// round 7: return, unused columns, odd keys and spreads, the filter step error
#assert.eq(bb.col(bb.mutate(kr, x: "return 1"), "x"), (1, 1))
#assert.eq(bb.col(bb.mutate(kr, x: "if units > 3 { return 1 }\n2"), "x"), (2, 1))
#assert.eq(bb.filter(t, "true"), t)
#let odd = bb.from-cols((units: (3, 5), "in": (none, none), "none": (none, none), "_": (none, none)))
#assert.eq(bb.col(bb.mutate(odd, x: "units in (5,)"), "x"), (false, true))
#assert.eq(bb.col(bb.mutate(k, x: "(.. (w,)).len() + (score: w) .score"), "x"), (2.0, 3.0, 4.0))
#assert.eq(bb.col(bb.mutate(k, x: "(/* c */ score: w).score"), "x"), (1.0, 2.0, 3.0))
#assert.eq(bb.col(bb.mutate(bb.from-cols((score: ("s", "t"), w: (1, 2))), x: "((score): w)"), "x"), ((s: 1), (t: 2)))
#assert(catch(() => bb.filter(5)).contains("for a pipe step, a formula or function), found int"))
// text without double quotes
#assert(catch(() => bb.filter(tq, "Region == a")).contains("which is not a column. To compare with text, quote it with double quotes, e.g. Region == \"a\"."))
#assert(catch(() => bb.filter(tq, "Region == 'x'")).contains("quote it with double quotes."))
// std. and labels are no columns
#assert.eq(bb.col(bb.mutate(tq, x: "std.calc.round(price / 3)"), "x"), (0.0, 1.0))
#assert.eq(bb.col(bb.mutate(tq, x: "str(<foo>)"), "x"), ("foo", "foo"))
#assert(catch(() => bb.mutate(tq, x: "qty-1")).contains("put spaces around the minus: qty - 1."))
#assert(catch(() => bb.mutate(bb.head(tq, 0), x: "qtty")).contains("Did you mean \"qty\"?"))
// operators and names from other languages
#for (code, says) in (
  ("price > 1 && qty > 3", "uses &&, which Typst doesn't have; write and"),
  ("price > 1 || qty > 3", "write or"),
  ("!(price > 1)", "write not"),
  ("qty % 2 == 0", "calc.rem(a, b)"),
  ("price ** 2 > 1", "calc.pow(a, b)"),
  ("price ^ 2 > 1", "calc.pow(a, b)"),
  ("price > 1 ? true : false", "if c { a } else { b }"),
  ("price<10", "put a space after it, e.g. price < 10"),
  ("round(price) > 1", "Typst's maths is in calc: calc.round(…)."),
  ("price > 1 AND qty > 3", "Typst's words are lowercase: and."),
  ("price != null", "A missing value is none."),
  ("price != nan", "Not-a-number is float.nan."),
  ("price- 1 > 0", "put spaces around the minus: price - …"),
) { assert(catch(() => bb.filter(tq, code)).contains(says), message: code + ": " + catch(() => bb.filter(tq, code))) }
#assert(catch(() => bb.filter(tq, "price = 2")).contains("returned none for row 1; to compare, write == (a single = assigns)"))
// still fine: != , <=, a ratio, labels
#assert.eq(bb.nrow(bb.filter(tq, "price != 1 and price <= 2 and 50% < 60%")), 1)
#assert(catch(() => bb.mutate(tq, x: "pi * price")).contains("Typst's maths is in calc: calc.pi."))
#assert(not catch(() => bb.filter(tq, "let y = price; if y > 1 { true }")).contains("write =="))
#assert(not catch(() => bb.filter(tq, "if price > 1 { true } else if str(price) == \"a=b\" { false }")).contains("write =="))
