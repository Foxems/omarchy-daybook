import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

ColumnLayout {
  id: root
  required property var planner
  readonly property var repo: planner.repository
  readonly property string runningVersion: "0.4.0"
  property string installed: ""
  property string confirm: ""
  signal dismiss()
  Keys.onEscapePressed: dismiss()
  Commons.Translations { id: tr; directory: Qt.resolvedUrl("i18n") }
  FileView {
    path: root.visible ? decodeURIComponent(String(Qt.resolvedUrl("manifest.json")).replace(/^file:\/\//,"")) : ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { root.installed = JSON.parse(text()).version } catch (e) { root.installed = "?" }
    }
  }
  component Caption: Text {
    color: root.planner.ink
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    textFormat: Text.PlainText
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
  }
  component Choice: Rectangle {
    id: choice
    property string title: ""
    property string value: ""
    signal pick()
    implicitHeight: Style.space(32)
    radius: Style.cornerRadius
    color: area.containsMouse ? root.planner.wash : "transparent"
    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: Style.space(6)
      anchors.rightMargin: Style.space(6)
      Caption { Layout.fillWidth: true; text: choice.title }
      Caption { color: root.planner.accent; text: choice.value }
    }
    MouseArea {
      id: area
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: choice.pick()
    }
  }
  Choice {
    Layout.fillWidth: true
    title: "Daybook  " + root.runningVersion + (root.installed && root.installed !== root.runningVersion ? " → " + root.installed : "")
    value: tr.t("back") + "  ×"
    onPick: root.dismiss()
  }
  Flickable {
    Layout.fillWidth: true
    Layout.fillHeight: true
    clip: true
    contentHeight: options.height
    boundsBehavior: Flickable.StopAtBounds
    Column {
      id: options
      width: parent.width
      Repeater {
        model: [
          ["defaultView",["day","next","late"]],["compact"],["numbers", [true,false]],["weekends",[true,false]],
          ["yearMeter",[true,false]],["collapse",[true,false]],["showLate",[true,false]],
          ["country",["off","CZ","US"]],["reminder",[-1,0,5,10,15,30,60]],
          ["snooze",[10,5,15,30]],["bar"],["window",[0,15,30,60,120,240]],["count"],["overdue"],["private",[true,false]]
        ]
        delegate: Choice {
          required property var modelData
          readonly property string key: modelData[0]
          readonly property var choices: modelData[1] || [false,true]
          readonly property var current: root.repo.prefs[key] === undefined ? choices[0] : root.repo.prefs[key]
          width: options.width
          title: tr.t(key)
          value: key === "bar" ? "" : typeof current === "boolean" ? tr.t(current ? "on" : "off")
            : typeof current === "number" ? current < 0 || (key === "window" && !current) ? tr.t("off") : I18n.formatNumber(current)+"m"
            : ["CZ","US"].includes(current) ? current : tr.t(current)
          onPick: if (key !== "bar") root.repo.configure(key,choices[(choices.indexOf(current)+1)%choices.length])
        }
      }
      Caption { text: tr.t("palette"); height: Style.space(32); color: root.planner.accent }
      Rectangle {
        width: parent.width
        height: Style.space(36)
        color: root.planner.wash
        TextInput {
          id: colorField
          anchors.fill: parent
          anchors.margins: Style.space(6)
          color: root.planner.ink
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          maximumLength: 34
          onAccepted: {
            const match = text.match(/^([\w\u00c0-\u024f-]{1,24})\s+(#[a-f0-9]{6})$/i)
            if (!match) return
            const colors = Object.assign({},root.repo.prefs.colors || {})
            colors[match[1].toLowerCase()] = match[2]
            if (root.repo.configure("colors",colors)) clear()
          }
          Caption { anchors.fill: parent; visible: !colorField.text; opacity: 0.65; text: "work #75aaff   ↵" }
        }
      }
      Repeater {
        model: ["backup","restore","previous","export","import","sync","folder"]
        delegate: Choice {
          required property string modelData
          width: options.width
          title: tr.t(modelData)
          value: root.confirm === modelData ? tr.t("confirm") : "→"
          onPick: {
            if (["restore","previous","import","sync"].includes(modelData) && root.confirm !== modelData) {
              root.confirm = modelData
              return
            }
            root.confirm = ""
            root.repo.run({op:modelData,expected:Qt.md5(root.repo.raw)})
          }
        }
      }
    }
  }
}
