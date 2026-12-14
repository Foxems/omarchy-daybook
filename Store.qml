import QtQuick
import Quickshell
import Quickshell.Io
import "Agenda.js" as Agenda

Item {
  id: store
  property var items: []
  property var prefs: ({})
  property string raw: ""
  property var previous: null
  property string status: ""
  signal committed()
  property bool ready: false
  property bool failed: false
  property var pending: null
  property string location: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/omarchy-daybook.json"

  function start() {
    if (!file.path) file.path = location
    else if (!pending) file.reload()
  }
  function accept(value) {
    if (ready && raw === value) return
    try {
      const data = value === "" ? {items: [], prefs: {}} : Agenda.read(value)
      previous = null
      raw = value
      items = data.items
      prefs = data.prefs
      ready = true
      failed = false
    } catch (error) {
      ready = false
      failed = true
    }
  }
  FileView {
    id: file
    printErrors: false
    watchChanges: true
    onFileChanged: if (!store.pending) reload()
    onLoaded: {
      if (store.pending) return
      if (text()) store.accept(text())
      else { store.ready = false; store.failed = true }
    }
    onLoadFailed: error => {
      if (error === FileViewError.FileNotFound && !store.raw) store.accept("")
      else { store.ready = false; store.failed = true }
    }
  }
  function run(request) {
    if (pending || (!ready && request.op !== "folder")) return false
    if (["export","import","sync"].includes(request.op))
      request.snapshot = JSON.stringify({version:2,items,prefs})
    status = ""
    pending = request
    io.running = true
    return true
  }
  function save(next, options) {
    if (!ready || pending) return false
    if (next.length > 5000) { status = "invalid"; return false }
    const text = JSON.stringify({version: 2, items: next.map(v => v.id ? v : Object.assign({id: Agenda.uid()},v)), prefs: options || prefs}) + "\n"
    try { Agenda.read(text) } catch (error) { status = "invalid"; return false }
    return run({op:"save", expected: Qt.md5(raw), text})
  }
  function configure(key,value) {
    const next = Object.assign({},prefs)
    next[key] = value
    return save(items,next)
  }
  function undo() {
    if (previous) save(previous.items,previous.prefs)
  }
  Process {
    id: io
    readonly property string helper: decodeURIComponent(String(Qt.resolvedUrl("daybook.py")).replace(/^file:\/\//,""))
    readonly property string calendarTools: decodeURIComponent(String(Qt.resolvedUrl("calendar_tools.py")).replace(/^file:\/\//,""))
    command: store.pending && store.pending.snapshot
      ? ["timeout","30","python3","-I","-B",calendarTools,"run"]
      : ["python3","-B",helper]
    stdinEnabled: true
    onStarted: write(JSON.stringify(store.pending)+"\n")
    stdout: StdioCollector { id: output }
    onExited: code => {
      const request = store.pending
      store.pending = null
      const response = output.text.trim()
      if (code || !response) store.status = code === 2 && request.snapshot ? "missingLib" : "failure"
      else if (request.op === "save" && response === "saved") {
        const old = {items: store.items,prefs: store.prefs}
        store.accept(request.text)
        store.previous = old
        store.committed()
        if (request.message) store.status = request.message
      } else if (response === "missingLib") store.status = response
      else if (["restore","previous","sync","import"].includes(request.op)) {
        try {
          const data = Agenda.read(response)
          Qt.callLater(() => {
            if (Qt.md5(store.raw) !== request.expected) store.status = "conflict"
            else if (store.save(data.items,data.prefs)) store.pending.message = "synced"
          })
        } catch (error) { store.status = "invalid" }
      } else store.status = response === "ok" ? "" : response
      file.reload()
    }
  }
}
