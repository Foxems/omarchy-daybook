import QtQuick
import Quickshell.Io
import qs.Commons
import "Agenda.js" as Agenda

Item {
  id: root
  required property var repository
  required property string today
  required property double minute
  property var history: ({})
  property var batch: []
  property double retryAfter: 0
  readonly property var alarms: Agenda.alarms(repository.items,today,history)
  Translations { id: tr; directory: Qt.resolvedUrl("i18n") }
  FileView {
    id: records
    path: root.repository.location + ".alerts"
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try { root.history = JSON.parse(text()) || {} } catch (e) { root.history = {} }
    }
  }
  // The host already wakes on each minute boundary and resyncs after sleep.
  function check() {
    if (worker.running || !repository.ready || minute < retryAfter || !alarms.length || alarms[0].at > minute) return
    batch = alarms.filter(a => a.at <= minute && a.at > minute-86400000).slice(0,5)
    if (!batch.length) return
    retryAfter = minute + 60000
    worker.running = true
  }
  onMinuteChanged: Qt.callLater(check)
  onAlarmsChanged: Qt.callLater(check)
  Process {
    id: worker
    command: ["python3","-B",decodeURIComponent(String(Qt.resolvedUrl("daybook.py")).replace(/^file:\/\//,""))]
    stdinEnabled: true
    onStarted: write(JSON.stringify({op:"alert",batch:root.batch,expected:Qt.md5(root.repository.raw),
      labels:[tr.t("alarm"),tr.t("done"),tr.t("snooze")]})+"\n")
    onExited: code => {
      if (code) console.warn("Daybook: notification delivery failed")
      records.reload()
    }
  }
}
