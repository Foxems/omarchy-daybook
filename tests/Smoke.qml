import QtQuick
import QtTest
import Quickshell
import qs.Commons as Commons
import "plugin" as Plugin

ShellRoot {
  Plugin.Store { id: store; Component.onCompleted: start() }
  TestEvent { id: events }
  FloatingWindow {
    visible: true
    implicitWidth: 894
    implicitHeight: 530
    Rectangle {
      id: frame
      anchors.fill: parent
      color: Commons.Color.background
      Plugin.Planner {
        id: planner
        anchors.centerIn: parent
        width: 854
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
  function findField(item) {
    if (item.objectName === "entry") return item
    for (const child of item.children) {
      const found = findField(child)
      if (found) return found
    }
    return null
  }
  function plain(item) {
    if (item.text === "<b>Plain</b>" && item.textFormat === Text.PlainText) return true
    return item.children.some(child => plain(child))
  }
  Timer {
    property int phase: 0
    interval: 130
    repeat: true
    running: true
    onTriggered: {
      try {
        if (!store.ready || store.pending) return
        const field = findField(planner)
        switch (phase++) {
        case 0:
          store.save(["09:30 Design review", "13:00 Lunch with Eva", "17:30 Climbing",
                      "Book train tickets", "Send meeting notes", "Pack for Prague"].map((title, i) => ({
            title: i < 3 ? title.slice(6) : title, time: i < 3 ? title.slice(0, 5) : "",
            day: i === 5 ? "2026-12-18" : "2026-12-14", done: i === 4,
            category: ["work","personal","health","projects","work","personal"][i]
          })))
          break
        case 1:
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
          field.text = "2027-01-01 10:00 Brunch"
          planner.commit()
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
          planner.reset()
          planner.timeline = true
          break
        case 8:
          frame.grabToImage(image => image.saveToFile(Quickshell.env("XDG_DATA_HOME") + "/week.png"))
          break
        case 9:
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
