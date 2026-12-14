const test = require("node:test")
const assert = require("node:assert/strict")
const calendar = require("../Model.js")
const { holidays } = require("../Holidays.js")
const { parse, decode, rows, schedule } = require("../Agenda.js")

const day = "2028-02-29"
test("editor accepts compact clocks but never rolls a range into tomorrow", () => {
  const {clock,timeAt} = require("../Agenda.js")
  assert.equal(clock("9:05"), "09:05")
  assert.equal(clock("935"), "09:35")
  assert.equal(clock("18"), "18:00")
  for (const bad of ["24:00","9:60","14:","abc"]) assert.equal(clock(bad),"")
  assert.equal(timeAt(1440),"")
})
test("overlapping events use separate lanes and point events reserve only their label", () => {
  const {lanes} = require("../Agenda.js")
  const items = ["All day","10:00-11:00 A","10:30 B","10:50 C","11:10 D"].map(v=>parse(v,day,false))
  const layout = lanes(items,20)
  assert.deepEqual(layout.map(v=>[v.lane,v.count]),[[0,2],[1,2],[1,2],[0,1]])
  assert.equal(layout[1].end-layout[1].start,20)
})
test("holiday rules and advance reminders across midnight", () => {
  assert.equal(holidays("CZ",2026)["2026-04-06"],"Velikonoční pondělí")
  assert.equal(holidays("US",2026)["2026-11-26"],"Thanksgiving")
  const {alarms} = require("../Agenda.js")
  const item = {...parse("0:05 Birthday ~15m",day,false),id:"b"}
  const alarm = alarms([item],"2028-02-28",{})[0]
  assert.equal(alarm.at,Date.parse("2028-02-28T23:50:00"))
  assert.equal(alarms([item],day,{[alarm.key]:{sent:123}}).length,0)
})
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
  assert.equal(schedule(items,day).late, 1)
  assert.equal(schedule(items,day).timed[0].event.title, "Coffee")
})
test("refuse unknown or corrupt state; preserve plain text and neutralize shared labels", () => {
  const title = '<img src="https://example.invalid/test">'
  const item = parse(title, day, false)
  const encode = x => JSON.stringify({ version: 1, items: [x] })
  assert.equal(decode(encode(item))[0].title, title)
  assert.ok(!calendar.safeLabel(title).includes("<"))
  assert.throws(() => decode('{"version":3,"items":[]}'))
  assert.throws(() => decode(encode({ ...item, done: 1 })))
  assert.throws(() => decode(encode({ ...item, day: "2026-04-31" })))
})

test("quick add resolves relative dates and rejects reversed durations", () => {
  const base = "2026-12-13"
  assert.equal(parse("Tomorrow 15:00 Dentist", day, false, base).day,"2026-12-14")
  assert.equal(parse("Friday 18:30 Dinner", base,false).day,"2026-12-18")
  assert.equal(parse("In 3 days Rent", base,false).day,"2026-12-16")
  assert.deepEqual(parse("Every Monday 9:00-10:15 Review #Work !high ~15m", base,false),
    {day:"2026-12-14",time:"09:00",end:"10:15",repeat:"week",title:"Review",category:"work",priority:"high",remind:15,done:false})
  assert.equal(parse("11:00-10:00 Coffee",base,false), null)
})

test("Quick Add requires a start time for reminders, including at-start alerts", () => {
  assert.equal(parse("Tomorrow Coffee ~10m",day,false), null)
  assert.equal(parse("Tomorrow 09:00 Coffee ~30m ~0m",day,false), null)
  assert.equal(parse("Tomorrow 09:00 Coffee ~100000m",day,false), null)
  assert.equal(parse("Every Monday Coffee ~0m",day,false), null)
  assert.equal(parse("Tomorrow Coffee",day,false).time, "")
  assert.equal(parse("Tomorrow 00:00 Coffee ~0m",day,false).remind, 0)
})

test("a three-day lead fires once, while a daily series has one alarm per date", () => {
  const {alarms} = require("../Agenda.js")
  const today = "2026-12-14"
  const item = {...parse("In 3 days 09:00 Trip ~4320m",today,false),id:"trip"}
  const [alarm] = alarms([item],today,{})
  assert.equal(alarm.at,Date.parse(today+"T09:00:00"))
  const history = {[alarm.key]:{sent:alarm.at}}
  assert.deepEqual(alarms([item],"2026-12-15",history),[])
  const daily = {...parse("Every day 09:00 Walk ~10m",today,false),id:"walk"}
  const dates = alarms([daily],today,{})
  assert.equal(dates[1].at,Date.parse("2026-12-15T08:50:00"))
  assert.notEqual(dates[0].key,dates[1].key)
})

test("series jump across gaps and support skipping, detaching and splitting", () => {
  const {occurrences,change} = require("../Agenda.js")
  const item = {...parse("Every month Bills","2026-01-31",false),id:"bill"}
  const dates = series => occurrences(series,item.day,"2026-05-31",10).map(v=>v.day)
  assert.deepEqual(dates(item),["2026-01-31","2026-03-31","2026-05-31"])
  const march = {...item,day:"2026-03-31"}
  const [rest,done] = change([item],march,{...march,done:true},false)
  assert.deepEqual(dates(rest),["2026-01-31","2026-05-31"])
  assert.equal(done.repeat,undefined)
  assert.notEqual(done.id,item.id)
  assert.deepEqual(dates(change([item],march,null,true)[0]),["2026-01-31"])
  assert.equal(occurrences({...item,repeat:"day"},"2099-04-01","2099-04-30",1)[0].day,"2099-04-01")
})

test("search cannot complete an already detached or skipped date again", () => {
  const {change} = require("../Agenda.js")
  const first = {...parse("Every day Walk until 2028-03-01",day,false),id:"walk"}
  const entries = change([first],first,{...first,done:true},false)
  const search = items => rows(items,day,"search","walk","").map(r=>r.item)
  const [done,next] = search(entries)
  assert.equal(done.done,true)
  assert.equal(next.day,"2028-03-01")
  assert.deepEqual(search(change(entries,next,null,false)),[done])
  assert.equal(parse("Away until 2028-03-01",day,false).title,"Away until 2028-03-01")
})
