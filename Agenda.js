function validDate(key) {
  if (typeof key !== "string" || !/^[1-9]\d{3}-\d\d-\d\d$/.test(key)) return false
  const date = new Date(key + "T12:00:00Z")
  return isFinite(date.getTime()) && date.toISOString().slice(0, 10) === key
}

function validTime(time) {
  return typeof time === "string" && /^(?:[01]\d|2[0-3]):[0-5]\d$/.test(time)
}

function clock(value) {
  const parts = value.trim().match(/^(\d{1,2})(?::?(\d\d))?$/)
  if (!parts) return ""
  const time = ("0"+parts[1]).slice(-2) + ":" + (parts[2] || "00")
  return validTime(time) ? time : ""
}

function minutes(time) {
  return Number(time.slice(0,2))*60 + Number(time.slice(3))
}

function timeAt(n) {
  if (n < 0 || n >= 1440 || !Number.isInteger(n)) return ""
  return ("0"+Math.floor(n/60)).slice(-2) + ":" + ("0"+n%60).slice(-2)
}

// A point in time reserves only its label, not an invented hour of the day.
function lanes(items, labelMinutes) {
  const slots = items.filter(item=>item.time).map(item=>{
    const start = minutes(item.time)
    const end = item.end ? minutes(item.end) : start
    return {item, start, end:Math.max(start+labelMinutes,end), lane:0, count:1}
  }).sort((a,b)=>a.start-b.start || b.end-a.end)
  let ends = [], group = 0
  function finish(to) {
    for (let i=group;i<to;i++) slots[i].count = ends.length
  }
  slots.forEach((slot,i)=>{
    if (ends.every(end=>end <= slot.start)) {
      finish(i)
      group = i
      ends = []
    }
    const free = ends.findIndex(end=>end <= slot.start)
    slot.lane = free < 0 ? ends.length : free
    ends[slot.lane] = slot.end
  })
  finish(slots.length)
  return slots
}

function read(text) {
  if (text.length > 16000000) throw Error("Agenda too large")
  const data = JSON.parse(text)
  if (!data || ![1,2].includes(data.version) || !Array.isArray(data.items) || data.items.length > 5000)
    throw Error("Unknown agenda format")
  const ids = new Set()
  const items = data.items.map((item, i) => {
    if (!item || !validDate(item.day) || !(item.time === "" || validTime(item.time))
        || typeof item.done !== "boolean" || typeof item.title !== "string"
        || !item.title.trim() || item.title.length > 180 || /[\r\n]/.test(item.title))
      throw Error("Invalid agenda entry")
    const id = data.version === 1 ? "legacy-" + i : item.id
    if (typeof id !== "string" || !/^[a-zA-Z0-9_-]{1,80}$/.test(id) || ids.has(id)
        || (item.end && (!validTime(item.end) || !item.time || item.end <= item.time))
        || (item.repeat && !["day","week","weekday","month","year"].includes(item.repeat))
        || (item.until && !validDate(item.until))
        || (item.interval !== undefined && (!Number.isInteger(item.interval) || item.interval < 1 || item.interval > 365))
        || (item.remind !== undefined && (!Number.isInteger(item.remind) || item.remind < -1 || item.remind > 10080))
        || (item.skip && (!Array.isArray(item.skip) || item.skip.length > 5000 || !item.skip.every(validDate)))
        || (item.notes && (typeof item.notes !== "string" || item.notes.length > 500))
        || (item.location !== undefined && (typeof item.location !== "string" || item.location.length > 200))
        || (item.color !== undefined && (typeof item.color !== "string" || !/^#[0-9a-f]{6}$/i.test(item.color)))
        || (item.priority && !["high","low","normal"].includes(item.priority))
        || (item.external !== undefined && typeof item.external !== "boolean")
        || (item.pin !== undefined && typeof item.pin !== "boolean")
        || (item.category && (typeof item.category !== "string" || !/^[\w\u00c0-\u024f-]{1,24}$/.test(item.category))))
      throw Error("Invalid entry fields")
    ids.add(id)
    return Object.assign({}, item, {id})
  })
  const prefs = data.prefs || {}
  if (typeof prefs !== "object" || Array.isArray(prefs)) throw Error("Invalid settings")
  if (prefs.defaultView && !["day","late","next"].includes(prefs.defaultView)) throw Error("Invalid view")
  if (prefs.colors && (typeof prefs.colors !== "object" || Array.isArray(prefs.colors)
      || Object.keys(prefs.colors).length > 256 || Object.values(prefs.colors).some(v=>typeof v !== "string" || !/^#[0-9a-f]{6}$/i.test(v))))
    throw Error("Invalid palette")
  return {version: 2, items, prefs}
}

function decode(text) { return read(text).items }
function uid() { return Date.now().toString(36) + "-" + Math.random().toString(36).slice(2) }
function shift(day, days) {
  const date = new Date(day + "T12:00:00Z")
  date.setUTCDate(date.getUTCDate() + days)
  return date.toISOString().slice(0, 10)
}

function alarms(items,today,history) {
  if (!validDate(today)) return []
  const result = []
  for (const item of items) {
    if (item.done || !item.time || !(item.remind >= 0)) continue
    for (const event of occurrences(item,shift(today,-1),shift(today,8),10)) {
      const key = [event.id,event.day,event.time,event.remind].join("/")
      const record = history[key]
      if (record && !record.snooze) continue
      const at = record ? record.snooze : Date.parse(event.day+"T"+event.time+":00") - event.remind*60000
      if (Number.isFinite(at)) result.push({key,at})
    }
  }
  return result.sort((a,b)=>a.at-b.at)
}
function distance(a,b) { return (Date.parse(b+"T12:00:00Z") - Date.parse(a+"T12:00:00Z")) / 86400000 }

function parse(line, day, done, today) {
  let title = line.trim()
  const extra = {}
  const base = today || day
  const weekdays = ["sunday","monday","tuesday","wednesday","thursday","friday","saturday"]
  const words = title.toLowerCase().split(/\s+/)
  const every = words[0] === "every"
  const weekday = weekdays.indexOf(words[every ? 1 : 0])
  if (weekday >= 0 && words.length > (every ? 2 : 1)) {
    const delta = (weekday - new Date(base+"T12:00:00Z").getUTCDay() + 7) % 7
    day = shift(base, delta || (every ? 0 : 7))
    if (every) extra.repeat = "week"
    title = title.replace(/^(?:every\s+)?\w+\s+/i, "")
  }
  const relative = title.match(/^(today|tomorrow|dnes|zítra|in (\d{1,4}) days?)\s+/i)
  if (relative) {
    day = shift(base, relative[2] ? Number(relative[2]) : /^(tomorrow|zítra)$/i.test(relative[1]) ? 1 : 0)
    title = title.slice(relative[0].length)
  }
  const cycle = title.match(/^every\s+(?:(\d{1,3})\s+)?(weekday|day|week|month|year)s?\s+/i)
  if (cycle) {
    extra.repeat = cycle[2].toLowerCase()
    extra.interval = Number(cycle[1] || 1)
    if (!extra.interval || extra.interval > 365 || (extra.repeat === "weekday" && extra.interval !== 1)) return null
    title = title.slice(cycle[0].length)
  }
  const date = title.match(/^(\d{4}-\d\d-\d\d)(?:\s+|$)/)
  if (date) {
    day = date[1]
    title = title.slice(date[0].length)
  }
  const prefix = title.match(/^(\d{1,2}:\d{2})(?:-(\d{1,2}:\d{2}))?(?:\s+|$)/)
  const time = prefix ? ("0" + prefix[1]).slice(-5) : ""
  if (prefix) title = title.slice(prefix[0].length)
  if (prefix && prefix[2]) {
    extra.end = ("0" + prefix[2]).slice(-5)
    if (!validTime(extra.end) || extra.end <= time) return null
  }
  let reminderCount = 0
  title = title.replace(/(?:^|\s)(?:#([\w\u00c0-\u024f-]{1,24})|!(high|normal|low)|~(\d+)m|until (\d{4}-\d\d-\d\d))(?=\s|$)/gi,
    (token, category, priority, reminder, until) => {
      if (category) extra.category = category.toLowerCase()
      if (priority) extra.priority = priority.toLowerCase()
      if (reminder) {
        reminderCount++
        extra.remind = Number(reminder)
      }
      if (until && !extra.repeat) return token
      if (until) extra.until = until
      return ""
    }).trim()
  if (extra.repeat === "weekday") {
    while (validDate(day) && [0,6].includes(new Date(day+"T12:00:00Z").getUTCDay())) day = shift(day,1)
  }
  if (reminderCount > 1 || (reminderCount && !time)) return null
  if (!validDate(day) || (time && !validTime(time)) || !title || title.length > 180 || /[\r\n]/.test(title)
      || extra.remind > 10080 || (extra.until && (!validDate(extra.until) || extra.until < day))) return null
  return Object.assign({ day, time, title, done }, extra)
}

// Jump to the requested window instead of walking a series from its origin.
function occurrences(item, from, to, limit) {
  const stop = item.until && item.until < to ? item.until : to
  if (item.day > stop) return []
  if (!item.repeat) return item.day < from ? [] : [item]
  const skipped = new Set(item.skip || [])
  const first = new Date(item.day + "T12:00:00Z")
  const target = new Date(from + "T12:00:00Z")
  const months = item.repeat === "month" || item.repeat === "year"
  const step = (item.interval || 1) * (item.repeat === "week" ? 7 : item.repeat === "year" ? 12 : 1)
  const diff = months ? (target.getUTCFullYear()-first.getUTCFullYear())*12 + target.getUTCMonth()-first.getUTCMonth() : distance(item.day,from)
  const result = []
  for (let i = Math.max(0,Math.floor(diff/step)); result.length < limit; i++) {
    const d = new Date(first.getTime())
    if (months) d.setUTCMonth(first.getUTCMonth()+i*step)
    else d.setUTCDate(first.getUTCDate()+i*step)
    if (d.getUTCFullYear() > 9999) break
    const day = d.toISOString().slice(0,10)
    if (day > stop) break
    if (day < from || skipped.has(day) || (months && d.getUTCDate() !== first.getUTCDate())
        || (item.repeat === "weekday" && [0,6].includes(d.getUTCDay()))) continue
    result.push(Object.assign({}, item, {day}))
  }
  return result
}

function change(items, occurrence, replacement, future) {
  const index = items.findIndex(v => v.id === occurrence.id)
  if (index < 0) throw Error("Missing entry")
  const next = items.slice(), old = items[index]
  if (!old.repeat || (future && old.day === occurrence.day)) {
    if (!replacement) next.splice(index,1)
    else next[index] = Object.assign({},replacement,{id:old.id})
  } else {
    next[index] = future ? Object.assign({},old,{until:shift(occurrence.day,-1)})
      : Object.assign({},old,{skip:(old.skip || []).concat(occurrence.day)})
    if (replacement) {
      const copy = Object.assign({},replacement,{id:uid()})
      if (!future) {
        delete copy.repeat
        delete copy.interval
        delete copy.until
        delete copy.skip
      }
      next.push(copy)
    }
  }
  return next
}

// Build the calendar markers once per edit, not for every cell or cursor move.
function calendar(items, weeks, filter) {
  const days = {}
  const first = weeks[0].days[0].key, last = weeks[5].days[6].key
  for (const item of items) {
    if (filter && item.category !== filter) continue
    for (const event of occurrences(item,first,last,42)) {
      const bucket = days[event.day] || (days[event.day] = [])
      if (bucket.length < 64) bucket.push(event)
    }
  }
  return days
}

function schedule(items, today) {
  const day = [], timed = []
  let late = 0
  const tomorrow = shift(today,1), yesterday = shift(today,-1)
  for (const item of items) {
    if (item.done) continue
    if (!item.external && item.day < today && occurrences(item,item.day,yesterday,1).length) late++
    for (const event of occurrences(item,today,tomorrow,2)) {
      if (event.day === today) day.push(event)
      if (event.time) timed.push({event,at:Date.parse(event.day+"T"+event.time+":00")})
    }
  }
  return {day,late,timed:timed.sort((a,b)=>a.at-b.at)}
}

function editText(item) {
  return [item.time ? item.time + (item.end ? "-"+item.end : "") : "", item.title,
    item.category ? "#"+item.category : "", item.priority ? "!"+item.priority : "",
    item.remind >= 0 ? "~"+item.remind+"m" : "", item.until ? "until "+item.until : ""].filter(Boolean).join(" ")
}

function categoryColor(name, prefs, fallback) {
  const colors = {work:"#75aaff",personal:"#69c893",health:"#bd9bf3",finance:"#e5bc5e",important:"#ff6969",projects:"#f2995b"}
  if (!name) return fallback
  const custom = (prefs.colors || {})[name]
  return /^#[a-f0-9]{6}$/i.test(custom) ? custom : typeof colors[name] === "string" ? colors[name] : fallback
}

function eventColor(item, prefs, fallback) {
  return item.color || categoryColor(item.category,prefs,fallback)
}

function buildIndex(items) {
  const days = {}, series = []
  items.forEach((item,index) => {
    if (item.repeat) series.push(index)
    else (days[item.day] || (days[item.day] = [])).push(index)
  })
  return {days,series,items}
}

function rows(items, day, mode, query, filter, lookup) {
  const needle = query.trim().toLowerCase()
  const result = []
  const to = mode === "late" ? shift(day,-1) : mode === "next" ? "9999-12-31" : day
  function visit(item,index) {
    if (filter && item.category !== filter) return
    if (mode === "search") {
      if (![item.title,item.notes,item.location].join(" ").toLowerCase().includes(needle)) return
      // The original date may already be detached, completed or deleted.
      const match = item.repeat ? occurrences(item,item.day,"9999-12-31",1)[0] : item
      if (match) result.push({index,item:match})
      return
    }
    if (mode !== "day" && item.done) return
    if (mode === "late" && (item.external || item.day >= day)) return
    const from = mode === "late" ? item.day : day
    for (const occurrence of occurrences(item,from,to,mode === "next" ? 4 : 1))
      result.push({index,item:occurrence})
  }
  if (lookup && mode === "day") {
    for (const index of (lookup.days[day] || []).concat(lookup.series)) visit(items[index],index)
  } else items.forEach(visit)
  return result.sort((a, b) => {
    const x = a.item, y = b.item
    if (x.day !== y.day) return x.day < y.day ? -1 : 1
    if (x.done !== y.done) return x.done ? 1 : -1
    if (!!x.pin !== !!y.pin) return x.pin ? -1 : 1
    const rank = {high: -1, low: 1}
    if ((rank[x.priority] || 0) !== (rank[y.priority] || 0)) return (rank[x.priority] || 0) - (rank[y.priority] || 0)
    return x.time === y.time ? a.index - b.index : (x.time || "z") < (y.time || "z") ? -1 : 1
  })
}

if (typeof module !== "undefined") module.exports = { parse, decode, rows, calendar, schedule, occurrences, change, shift, read, alarms, clock, timeAt, lanes }
