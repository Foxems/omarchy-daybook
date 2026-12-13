pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

ColumnLayout {
  id: root
  required property var planner
  readonly property var repo: planner.repository
  readonly property string runningVersion: "0.5.0"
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
    font.family: root.planner.fonts.family
    font.pixelSize: root.planner.fonts.body
    textFormat: Text.PlainText
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
  }
  component Section: RowLayout {
    property alias title: heading.text
    Layout.fillWidth: true
    Layout.preferredHeight: Style.space(34)
    spacing: Style.space(10)
    Caption {
      id: heading
      font.capitalization: Font.AllUppercase
      font.bold: true
      font.letterSpacing: 1
      font.pixelSize: root.planner.fonts.bodySmall
      color: root.planner.accent
    }
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: root.planner.wash }
  }
  component Setting: RowLayout {
    id: setting
    required property string key
    property var choices: []
    property bool initial: false
    readonly property var current: root.repo.prefs[key] ?? (choices.length ? choices[0] : initial)
    Layout.fillWidth: true
    Layout.preferredHeight: Style.space(37)
    function caption(value) {
      if (typeof value === "number") {
        if (value < 0 || (key === "window" && value === 0)) return tr.t("off")
        return value === 0 ? tr.t("atStart") : tr.t("minutes").arg(I18n.formatNumber(value))
      }
      return ["CZ","US"].includes(value) ? value : tr.t(value)
    }
    Caption {
      Layout.fillWidth: true
      text: tr.t(setting.key)
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          if (setting.choices.length) (select.item as Picker).toggle()
          else root.repo.configure(setting.key,!setting.current)
        }
      }
    }
    Loader {
      id: select
      Layout.preferredWidth: setting.choices.length ? Style.space(133) : Style.space(48)
      sourceComponent: setting.choices.length ? dropdown : toggle
      Component {
        id: toggle
        ToggleSwitch {
          checked: !!setting.current
          trackHeight: Style.space(18)
          busy: !!root.repo.pending
          Accessible.name: tr.t(setting.key)
          onToggled: root.repo.configure(setting.key,!setting.current)
        }
      }
      Component {
        id: dropdown
        Picker {
          objectName: "setting-"+setting.key
          label: tr.t(setting.key)
          selected: String(setting.current)
          options: setting.choices.map(v=>({value:String(v),label:setting.caption(v)}))
          onPicked: value => root.repo.configure(setting.key,typeof setting.choices[0] === "number" ? Number(value) : value)
        }
      }
    }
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
  RowLayout {
    Layout.fillWidth: true
    Caption { Layout.fillWidth: true; text: tr.t("settings"); font.pixelSize: root.planner.fonts.heading; font.bold: true }
    DayButton { icon: "󰅖"; description: tr.t("back"); onClicked: root.dismiss() }
  }
  Flickable {
    id: scroll
    Layout.fillWidth: true
    Layout.fillHeight: true
    clip: true
    contentHeight: options.height
    boundsBehavior: Flickable.StopAtBounds
    ColumnLayout {
      id: options
      spacing: 0
      width: scroll.width-Style.space(8)
      Section { title: tr.t("appearance") }
      Setting { key: "defaultView"; choices: ["day","next","late"] }
      Setting { key: "compact" }
      Section { title: tr.t("calendar") }
      Setting { key: "numbers"; initial: true }
      Setting { key: "weekends"; initial: true }
      Setting { key: "yearMeter"; initial: true }
      Setting { key: "country"; choices: ["off","CZ","US"] }
      Section { title: tr.t("agenda") }
      Setting { key: "collapse"; initial: true }
      Setting { key: "showLate"; initial: true }
      Caption { text: tr.t("palette"); Layout.preferredHeight: Style.space(32); color: root.planner.accent }
      Rectangle {
        Layout.fillWidth: true
        implicitHeight: Style.space(36)
        color: root.planner.wash
        TextInput {
          id: colorField
          anchors.fill: parent
          anchors.margins: Style.space(6)
          color: root.planner.ink
          font.family: root.planner.fonts.family
          font.pixelSize: root.planner.fonts.body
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
      Section { title: tr.t("notifications") }
      Setting { key: "reminder"; choices: [-1,0,5,10,15,30,60] }
      Setting { key: "snooze"; choices: [10,5,15,30] }
      Setting { key: "private"; initial: true }
      Section { title: tr.t("bar") }
      Setting { key: "window"; choices: [0,15,30,60,120,240] }
      Setting { key: "count" }
      Setting { key: "overdue" }
      Section { title: tr.t("data") }
      Repeater {
        model: ["backup","restore","previous","export","import","sync","folder"]
        delegate: Choice {
          required property string modelData
          Layout.fillWidth: true
          title: tr.t(modelData)
          value: root.confirm === modelData ? tr.t("confirm") : I18n.rightToLeft ? "󰅁" : "󰅂"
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
      Section { title: tr.t("about") }
      Caption {
        Layout.preferredHeight: Style.space(32)
        text: "Daybook  " + root.runningVersion + (root.installed && root.installed !== root.runningVersion ? " → " + root.installed : "")
      }
    }
    Rectangle {
      parent: scroll
      anchors.right: parent.right
      width: Style.space(3)
      y: scroll.visibleArea.yPosition*scroll.height
      height: scroll.visibleArea.heightRatio*scroll.height
      color: Qt.alpha(root.planner.ink,0.25)
    }
  }
}
