const test = require("node:test")
const assert = require("node:assert/strict")
const calendar = require("../Model.js")
const { parse, decode, rows, indexDays } = require("../Agenda.js")

const day = "2028-02-29"
test("dates and times are civil, including leap days", () => {
  assert.deepEqual(parse("2028-02-29 9:05 Coffee", "2026-01-01", false),
    { day, time: "09:05", title: "Coffee", done: false })
  for (const bad of ["2027-02-29 Coffee", "25:01 Coffee", "9:60 Coffee", "  ", "12:45", "a".repeat(181)])
    assert.equal(parse(bad, day, false), null)
  assert.equal(calendar.monthGrid(2028, 1, 1, day).flatMap(w => w.days).find(d => d.today).day, 29)
  assert.equal(calendar.isoWeek(2021, 0, 1), 53)
})
test("sort, filter and mark mixed days without changing stored order", () => {
  const items = ["Task", "14:00 Book club", "2028-02-28 Order book", "9:05 Coffee", "8:00 Done"]
    .map((line, i) => parse(line, day, i === 4))
  const indexes = (mode, q = "") => rows(items, day, mode, q).map(r => r.index)
  assert.deepEqual(indexes("next"), [3, 1, 0])
  assert.deepEqual(indexes("late"), [2])
  assert.deepEqual(indexes("day"), [3, 1, 0, 4])
  assert.deepEqual(indexes("search", "BOOK"), [2, 1])
  assert.equal(indexDays(items)[day], 2)
  assert.equal(indexDays(items.slice(-1))[day], 1)
})
test("refuse unknown or corrupt state; preserve plain text and neutralize shared labels", () => {
  const title = '<img src="https://example.invalid/test">'
  const item = parse(title, day, false)
  const encode = x => JSON.stringify({ version: 1, items: [x] })
  assert.equal(decode(encode(item))[0].title, title)
  assert.ok(!calendar.safeLabel(title).includes("<"))
  assert.throws(() => decode('{"version":2,"items":[]}'))
  assert.throws(() => decode(encode({ ...item, done: 1 })))
  assert.throws(() => decode(encode({ ...item, day: "2026-04-31" })))
})
