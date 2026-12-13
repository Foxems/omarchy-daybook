import QtQuick
import Quickshell
import Quickshell.Io
import "Agenda.js" as Agenda

FileView {
  id: store
  property var items: []
  property bool ready: false
  property bool failed: false
  property var pending: null
  property string location: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/omarchy-daybook.json"

  function start() {
    if (!path) path = location
  }
  atomicWrites: true
  printErrors: false
  watchChanges: true
  onFileChanged: if (!pending) reload()
  onLoaded: {
    if (pending) return
    try {
      items = Agenda.decode(text())
      ready = true
      failed = false
    } catch (error) {
      ready = false
      failed = true
    }
  }
  onLoadFailed: error => {
    ready = error === FileViewError.FileNotFound && !items.length
    failed = !ready
  }
  function save(next) {
    if (!ready || pending || next.length > 5000) return false
    pending = next
    setText(JSON.stringify({ version: 1, items: next }) + "\n")
    return true
  }
  onSaved: {
    items = pending
    pending = null
    failed = false
  }
  onSaveFailed: {
    pending = null
    failed = true
    ready = false
  }
}
