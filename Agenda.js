function validDate(key) {
  if (typeof key !== "string" || !/^[1-9]\d{3}-\d\d-\d\d$/.test(key)) return false
  const date = new Date(key + "T12:00:00Z")
  return isFinite(date.getTime()) && date.toISOString().slice(0, 10) === key
}

function validTime(time) {
  return typeof time === "string" && /^(?:[01]\d|2[0-3]):[0-5]\d$/.test(time)
}

function decode(text) {
  const data = JSON.parse(text)
  if (!data || data.version !== 1 || !Array.isArray(data.items) || data.items.length > 5000)
    throw Error("Unknown agenda format")
  return data.items.map(item => {
    if (!item || !validDate(item.day) || !(item.time === "" || validTime(item.time))
        || typeof item.done !== "boolean" || typeof item.title !== "string"
        || !item.title.trim() || item.title.length > 180 || /[\r\n]/.test(item.title))
      throw Error("Invalid agenda entry")
    return { day: item.day, time: item.time, title: item.title, done: item.done }
  })
}

function parse(line, day, done) {
  let title = line.trim()
  const date = title.match(/^(\d{4}-\d\d-\d\d)(?:\s+|$)/)
  if (date) {
    day = date[1]
    title = title.slice(date[0].length)
  }
  const prefix = title.match(/^(\d{1,2}:\d{2})(?:\s+|$)/)
  const time = prefix ? ("0" + prefix[1]).slice(-5) : ""
  if (prefix) title = title.slice(prefix[0].length)
  if (!validDate(day) || (time && !validTime(time)) || !title || title.length > 180) return null
  return { day, time, title, done }
}

// Build the calendar markers once per edit, not for every cell or cursor move.
function indexDays(items) {
  const days = {}
  items.forEach(item => { days[item.day] = item.done ? (days[item.day] || 1) : 2 })
  return days
}

function rows(items, day, mode, query) {
  const needle = query.trim().toLowerCase()
  const result = []
  items.forEach((item, index) => {
    if (mode === "search" ? item.title.toLowerCase().includes(needle)
        : mode === "late" ? !item.done && item.day < day
        : mode === "next" ? !item.done && item.day >= day : item.day === day)
      result.push({ index, item })
  })
  return result.sort((a, b) => {
    const x = a.item, y = b.item
    if (x.day !== y.day) return x.day < y.day ? -1 : 1
    if (x.done !== y.done) return x.done ? 1 : -1
    return x.time === y.time ? a.index - b.index : (x.time || "z") < (y.time || "z") ? -1 : 1
  })
}

if (typeof module !== "undefined") module.exports = { parse, decode, rows, indexDays }
