import QtQuick
import QtTest
import Quickshell
import qs.Commons as Commons
import "plugin" as Plugin
import "plugin/Agenda.js" as Agenda

ShellRoot {
  id: host
  readonly property bool narrow: !!Quickshell.env("NARROW")
  Plugin.Store { id: store; Component.onCompleted: start() }
  Plugin.Alerts {
    id: alerts
    repository: store
    today: "2026-12-12"
    minute: new Date(2026,11,12,9,29).getTime()
  }
  TestEvent { id: events }
  FloatingWindow {
    visible: true
    implicitWidth: host.narrow ? 490 : 894
    implicitHeight: host.narrow ? 850 : 530
    Rectangle {
      id: frame
      anchors.fill: parent
      color: Commons.Color.background
      Plugin.Planner {
        id: planner
        anchors.centerIn: parent
        width: host.narrow ? 450 : 854
        minute: Date.parse("2026-12-14T09:07:00")
        height: implicitHeight
        repository: store
        todayKey: "2026-12-14"
        weekStart: 1
      }
    }
  }
  function check(ok, what) {
    if (!ok) throw Error(what)
  }
  function click(name) {
    const target = findItem(planner,name)
    check(target && target.visible, "missing control "+name)
    events.mouseClick(target,target.width/2,target.height/2,Qt.LeftButton,0,1)
  }
  function findField(item) {
    if (item.objectName === "entry") return item
    for (const child of item.children) {
      const found = findField(child)
      if (found) return found
    }
    return null
  }
  function findItem(item,name) {
    if (item.objectName === name) return item
    for (const child of item.children) {
      const found = findItem(child,name)
      if (found) return found
    }
    return null
  }
  function plain(item) {
    if (item.text === "<b>Plain</b>" && item.textFormat === Text.PlainText) return true
    return item.children.some(child => plain(child))
  }
  Timer {
    property int phase: -1
    interval: 130
    repeat: true
    running: true
    onTriggered: {
      try {
        if (!store.ready || store.pending) return
        const field = findField(planner)
        switch (phase++) {
        case -1:
          frame.grabToImage(image => image.saveToFile(Quickshell.env("XDG_DATA_HOME") + "/empty.png"))
          break
        case 0:
          if (host.narrow) {
            Commons.Color.background = "#f5efe4"
            Commons.Color.foreground = "#272324"
            Commons.Color.popups.text = "#272324"
            Commons.Color.popups.background = "#f5efe4"
            Commons.Color.accent = "#8f3220"
            Commons.Style.fontBaseSize = 13
          }
          store.save(["09:30 Design review", "13:00 Lunch with Eva", "17:30 Climbing",
                      "Book train tickets", "Send meeting notes", "Pack for Prague"].map((title, i) => ({
            title: i < 3 ? title.slice(6) : title, time: i < 3 ? title.slice(0, 5) : "",
            day: i === 5 ? "2026-12-18" : "2026-12-14", done: i === 4,
            category: ["work","personal","health","projects","work","personal"][i],
            end: i === 0 ? "10:45" : i === 1 ? "14:00" : ""
          })))
          break
        case 1:
          store.prefs = Object.assign({},store.prefs,{country:"CZ"})
          check(planner.entries.length === 5, "day")
          frame.grabToImage(image => image.saveToFile(Quickshell.env("XDG_DATA_HOME") + "/preview.png"))
          break
        case 2:
          planner.forceActiveFocus()
          events.keyClick(Qt.Key_Right, 0, 0)
          check(planner.selected === "2026-12-15", "navigation")
          events.keyClick(Qt.Key_Return, 0, 0)
          check(field.activeFocus, "new")
          field.text = "9:05 <b>Plain</b>"
          events.keyClick(Qt.Key_Return, 0, 0)
          break
        case 3:
          check(planner.entries[0].item.time === "09:05", "add")
          check(plain(planner), "plain text")
          planner.edit(6)
          findItem(planner,"eventTitle").text = "Brunch"
          planner.selectDay("2027-01-01")
          findItem(planner,"startTime").text = "10:00"
          click("saveEvent")
          break
        case 4:
          check(planner.selected === "2027-01-01", "move")
          planner.modify(6, true)
          check(store.items.length === 7 && !store.pending, "confirm")
          planner.modify(6, true)
          break
        case 5:
          planner.switchMode("search")
          field.text = "PRAGUE"
          check(planner.entries.length === 1, "search")
          planner.modify(5, true)
          planner.modify(5, true)
          break
        case 6:
          check(store.items.length === 5, "delete")
          planner.switchMode("day")
          planner.modify(0, false)
          break
        case 7:
          check(store.items[0].done, "completed")
          store.items = store.items.concat([
            ["15","09:00","10:00","Sync","work"],["16","","","Travel","personal"],
            ["17","10:00","12:00","Studio","projects"],["17","10:30","11:30","Call","work"],
            ["18","12:00","","Train","health"],["19","","","Hike","health"]
          ].map((v,i)=>({day:"2026-12-"+v[0],time:v[1],end:v[2],title:v[3],category:v[4],done:false,id:"week"+i})))
          planner.reset()
          planner.timeline = true
          break
        case 8: {
          const marker = findItem(planner,"now-2026-12-14")
          const travel = findItem(planner,"dayBand-week1")
          check(marker.visible && !findItem(planner,"now-2026-12-15").visible, "today only")
          check(Math.abs(marker.y-travel.height*(9*60+7)/1440) < 1, "current minute on 24-hour grid")
          frame.grabToImage(image => image.saveToFile(Quickshell.env("XDG_DATA_HOME") + "/week.png"))
          break
        }
        case 9:
          store.items = store.items.slice(0,5)
          planner.settingsOpen = true
          break
        case 10:
          frame.grabToImage(image => image.saveToFile(Quickshell.env("XDG_DATA_HOME") + "/settings.png"))
          break
        case 11:
          if (Quickshell.env("EXCHANGE")) store.run({op:"export"})
          break
        case 12:
          if (Quickshell.env("EXCHANGE")) check(store.status === "exported","export "+store.status)
          store.undo()
          break
        case 13:
          check(!store.items[0].done,"undo")
          store.undo()
          break
        case 14:
          planner.settingsOpen = planner.timeline = false
          planner.edit(0)
          planner.reset()
          check(planner.composing && findItem(planner,"eventTitle").text === "Design review","restore draft")
          frame.grabToImage(image => image.saveToFile(Quickshell.env("XDG_DATA_HOME") + "/edit.png"))
          break
        case 15:
          planner.cancel()
          break
        case 16: {
          const drag = findItem(planner,"drag-Lunch with Eva")
          const day = findItem(planner,"day-2026-12-16")
          const point = day.mapToItem(drag,day.width/2,day.height/2)
          events.mousePress(drag,8,8,Qt.LeftButton,0,0)
          events.mouseMove(drag,-10,8,1,Qt.LeftButton,0)
          events.mouseMove(drag,-12,8,1,Qt.LeftButton,0)
          events.mouseMove(drag,point.x,point.y,1,Qt.LeftButton,0)
          events.mouseRelease(drag,point.x,point.y,Qt.LeftButton,0,0)
          break
        }
        case 17:
          check(store.items[1].day === "2026-12-16","drag to date: "+store.items[1].day)
          store.undo()
          break
        case 18:
          check(store.items[1].day === "2026-12-14","undo move")
          planner.dragging = store.items[1]
          planner.destination = "2026-12-16"
          const newer = store.items.slice()
          newer[1] = Object.assign({},newer[1],{title:"Updated elsewhere"})
          store.items = newer
          planner.finishDrag()
          check(!store.pending && store.items[1].title === "Updated elsewhere","stale drag cancelled")
          store.items = JSON.parse(store.raw).items
          check(!store.save(Array(5001)) && store.status === "invalid","capacity error reported")
          store.status = ""
          planner.forceActiveFocus()
          events.keyClick(Qt.Key_N,0,0)
          break
        case 19: {
          const title = findItem(planner,"eventTitle")
          check(title && title.activeFocus,"N focuses the editor")
          title.text = "Friday #literal"
          click("day-2026-12-15")
          click("kind-allDay")
          click("tint-#69c893")
          click("eventPriority")
          break
        }
        case 20: {
          check(findItem(planner,"eventPriority").popupOpen,"priority opened")
          events.keyClick(Qt.Key_Down,0,0)
          events.keyClick(Qt.Key_Return,0,0)
          check(findItem(planner,"eventPriority").selected === "high","picked priority")
          click("saveEvent")
          break
        }
        case 21:
          check(store.items[5].title === "Friday #literal" && !store.items[5].time &&
            store.items[5].day === "2026-12-15" && store.items[5].priority === "high" &&
            store.items[5].color === "#69c893","literal all-day title, date and color")
          planner.timeline = true
          break
        case 22: {
          check(findItem(planner,"allDay-"+store.items[5].id),"pinned all-day banner")
          const band = findItem(planner,"dayBand-"+store.items[5].id)
          check(band && band.y === 0 && band.height === 24*Commons.Style.space(42),"all-day coverage")
          planner.edit(5)
          click("kind-range")
          findItem(planner,"startTime").text = "930"
          findItem(planner,"endTime").text = "09:00"
          click("saveEvent")
          check(!store.pending && planner.composing,"reject reversed range")
          click("duration-45")
          click("eventAlert")
          break
        }
        case 23:
          events.keyClick(Qt.Key_Down,0,0)
          events.keyClick(Qt.Key_Return,0,0)
          click("saveEvent")
          break
        case 24:
          check(store.items[5].time === "09:30" && store.items[5].end === "10:15" && store.items[5].remind === 0,"duration preset and alert")
          planner.edit(5)
          click("kind-at")
          click("saveEvent")
          break
        case 25:
          check(store.items[5].time === "09:30" && !store.items[5].end,"single time has no implied duration")
          planner.edit(5)
          click("kind-allDay")
          click("saveEvent")
          break
        case 26:
          check(!store.items[5].time && !store.items[5].end && store.items[5].remind === undefined,"clear time")
          planner.edit(5)
          click("reminderBell")
          break
        case 27:
          check(findItem(planner,"eventAlert").popupOpen,"all-day bell opens")
          for (let i=0;i<8;i++) events.keyClick(Qt.Key_Down,0,0)
          events.keyClick(Qt.Key_Return,0,0)
          break
        case 28: {
          const start = findItem(planner,"startTime")
          check(start.visible && start.activeFocus && !start.text,"prompt for reminder time")
          click("saveEvent")
          check(!store.pending && planner.composing,"no silent default time")
          start.text = "09:30"
          click("saveEvent")
          break
        }
        case 29:
          check(store.items[5].remind === 4320 && store.items[5].time === "09:30","72-hour reminder saved")
          check(alerts.alarms.length === 1 && alerts.alarms[0].at === alerts.minute+60000,"local alarm time")
          alerts.minute += 60000
          break
        case 30:
          if (alerts.alarms.length) { phase--; break }
          planner.modify(5,true)
          planner.modify(5,true)
          planner.timeline = false
          break
        case 31:
          if (!Quickshell.env("BENCH")) break
          const many = Array.from({length:5000},(_,i) => ({
            id:"e"+i, title:"Task "+i, day:Agenda.shift("2026-01-01",i%730),
            time:"10:00", done:i%4===1, repeat:i%100===0 ? "week" : ""
          }))
          const start = Date.now()
          store.items = many
          console.log("BENCH replace 5000 rows + active bindings (ms)",Date.now()-start)
          break
        case 32:
          if (Quickshell.env("BENCH")) {
            const samples = []
            for (let j=0;j<50;j++) {
              const t = Date.now()
              planner.step(1,0)
              check(planner.entries.length>0,"day query")
              samples.push(Date.now()-t)
            }
            samples.sort((a,b)=>a-b)
            console.log("BENCH day step median / p95 (ms)",samples[25],samples[47])
          }
          break
        default:
          console.log("Daybook passed")
          Qt.quit()
        }
      } catch (e) {
        console.error(e, e.stack)
        Qt.quit()
      }
    }
  }
}
