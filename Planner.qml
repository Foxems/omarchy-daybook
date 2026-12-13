import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model
import "Agenda.js" as Agenda

PanelKeyCatcher {
  id: root
  required property var repository
  required property string todayKey
  required property int weekStart
  signal changeStart()
  readonly property var locale: Qt.locale(I18n.formatLocale)
  readonly property color ink: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  readonly property color wash: Qt.alpha(ink, 0.07)
  readonly property int gap: Style.space(12)
  readonly property bool stacked: width < Style.space(640)
  implicitHeight: Style.space(stacked ? 660 : 358)
  property string selected: todayKey
  readonly property date date: new Date(selected + "T12:00:00")
  readonly property int year: date.getFullYear()
  readonly property int month: date.getMonth()
  readonly property var weeks: Model.monthGrid(year, month, weekStart, todayKey)
  readonly property var marks: Agenda.indexDays(repository.items)
  property string mode: "day"
  property int editing: -1
  property string original: ""
  property int deleting: -1
  property bool invalid: false
  readonly property bool composing: editing >= 0 || input.text.length > 0 && mode !== "search"
  readonly property bool writable: repository.ready && !repository.pending
  readonly property var entries: Agenda.rows(repository.items, mode === "late" ? todayKey : selected, mode, mode === "search" ? input.text : "")
  Connections {
    target: root.repository
    function onItemsChanged() { root.deleting = -1 }
  }
  blocked: input.activeFocus
  Commons.Translations { id: tr; directory: Qt.resolvedUrl("i18n") }

  function cancel() {
    editing = deleting = -1
    input.clear()
    invalid = false
    forceActiveFocus()
  }
  function reset() {
    cancel()
    mode = "day"
    selected = todayKey
    list.positionViewAtBeginning()
  }
  function selectDay(key) {
    if (editing >= 0 || !Agenda.validDate(key)) return
    selected = key
    deleting = -1
    if (mode === "search") cancel()
    mode = "day"
    list.positionViewAtBeginning()
  }
  function step(days, months) {
    const y = date.getFullYear(), m = date.getMonth() + months
    const last = new Date(y, m + 1, 0, 12).getDate()
    selectDay(Model.keyForDate(new Date(y, m, Math.min(date.getDate(), last) + days, 12)))
  }
  function switchMode(value) {
    if (composing) return
    cancel()
    mode = value
    list.positionViewAtBeginning()
    if (mode === "search") input.forceActiveFocus()
  }
  function beginEntry() {
    if (mode === "late") switchMode("day")
    input.forceActiveFocus()
  }
  function edit(index) {
    if (!writable || composing) return
    const item = repository.items[index]
    selectDay(item.day)
    editing = index
    original = JSON.stringify(item)
    input.text = (item.time ? item.time + " " : "") + item.title
    input.forceActiveFocus()
    input.selectAll()
  }
  function commit() {
    if (mode === "search" || !writable) return
    const next = repository.items.slice()
    if (editing >= 0 && JSON.stringify(next[editing]) !== original) {
      invalid = true
      return
    }
    const item = Agenda.parse(input.text, selected, editing >= 0 && next[editing].done)
    if (!item) { invalid = true; return }
    if (editing < 0) next.push(item)
    else next[editing] = item
    if ((editing < 0 || JSON.stringify(item) !== original) && !repository.save(next)) {
      invalid = true
      return
    }
    cancel()
    selectDay(item.day)
  }
  function modify(index, remove) {
    if (!writable || composing) return
    if (remove && deleting !== index) { deleting = index; return }
    deleting = -1
    const next = repository.items.slice()
    if (remove) next.splice(index, 1)
    else next[index] = Object.assign({}, next[index], { done: !next[index].done })
    repository.save(next)
  }
  onTodayKeyChanged: if (!composing) reset()
  onMoveRequested: (dx, dy) => step(dx + 7 * dy, 0)
  onActivateRequested: beginEntry()
  onTextKey: t => {
    if (t === "[") step(0, -1)
    else if (t === "]") step(0, 1)
    else if (t === "t") reset()
    else if (t === "w") changeStart()
    else if (t === "/") switchMode("search")
    else if (t === "n") beginEntry()
    else if (t === "a") switchMode(mode === "next" ? "day" : "next")
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
  }
  component Chip: Rectangle {
    id: chip
    property alias label: caption.text
    property bool chosen: false
    signal clicked()
    implicitHeight: Style.space(30)
    implicitWidth: caption.implicitWidth + Style.space(18)
    radius: Style.cornerRadius
    color: chosen ? Qt.alpha(root.accent, 0.18) : hover.containsMouse ? root.wash : "transparent"
    opacity: enabled ? 1 : 0.45
    Label {
      id: caption
      anchors.centerIn: parent
      color: chip.chosen || hover.containsMouse ? root.accent : root.ink
      font.bold: chip.chosen
    }
    MouseArea {
      id: hover
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: chip.clicked()
    }
  }

  GridLayout {
    anchors.fill: parent
    columns: root.stacked ? 1 : 2
    columnSpacing: root.gap
    rowSpacing: root.gap
    ColumnLayout {
      Layout.fillHeight: true
      Layout.fillWidth: true
      Layout.preferredWidth: Style.space(350)
      Layout.preferredHeight: Style.space(350)
      spacing: Style.space(5)
      RowLayout {
        Label {
          Layout.fillWidth: true
          font.bold: true
          font.pixelSize: Style.font.heading
          text: root.locale.standaloneMonthName(root.date.getMonth(), Locale.LongFormat)
                + " " + root.date.toLocaleDateString(root.locale, "yyyy")
        }
        Chip { label: I18n.rightToLeft ? ">" : "<"; onClicked: root.step(0, -1) }
        Chip { label: tr.t("today"); chosen: root.selected === root.todayKey; onClicked: root.selectDay(root.todayKey) }
        Chip { label: I18n.rightToLeft ? "<" : ">"; onClicked: root.step(0, 1) }
      }
      Grid {
        id: calendar
        Layout.fillWidth: true
        Layout.fillHeight: true
        columns: 8
        property real delta: 0
        WheelHandler {
          onWheel: event => {
            calendar.delta += event.angleDelta.y
            if (Math.abs(calendar.delta) >= 120) {
              root.step(0, calendar.delta > 0 ? -1 : 1)
              calendar.delta = 0
            }
          }
        }
        Repeater {
          model: 56
          delegate: Item {
            id: cell
            required property int index
            readonly property int rowNumber: Math.floor(index / 8)
            readonly property int col: index % 8
            readonly property var day: rowNumber && col ? root.weeks[rowNumber - 1].days[col - 1] : null
            readonly property bool chosen: !!day && day.key === root.selected
            width: calendar.width / 8
            height: calendar.height / 7
            Rectangle {
              anchors.fill: parent
              anchors.margins: Style.space(2)
              radius: Style.cornerRadius
              color: cell.chosen ? root.accent : pointer.containsMouse ? root.wash : "transparent"
              border.width: cell.day && cell.day.today ? 1 : 0
              border.color: root.accent
            }
            Label {
              anchors.centerIn: parent
              font.pixelSize: cell.day ? Style.font.subtitle : Style.font.bodySmall
              font.bold: cell.chosen || !!cell.day && cell.day.today
              text: cell.day ? I18n.formatNumber(cell.day.day)
                : cell.rowNumber ? I18n.formatNumber(root.weeks[cell.rowNumber - 1].week)
                : cell.col ? root.locale.dayName((root.weekStart + cell.col - 1) % 7, Locale.ShortFormat) : "W"
              opacity: cell.day ? (cell.day.inMonth ? 1 : 0.4) : cell.col ? 0.8 : 0.55
              color: cell.chosen ? Commons.Color.background : cell.day && cell.day.weekend ? root.accent : root.ink
            }
            Rectangle {
              anchors.horizontalCenter: parent.horizontalCenter
              anchors.bottom: parent.bottom
              anchors.bottomMargin: Style.space(5)
              width: Style.space(8)
              height: Style.space(3)
              radius: height / 2
              visible: !!cell.day && !!root.marks[cell.day.key]
              opacity: cell.day && root.marks[cell.day.key] === 1 ? 0.4 : 1
              color: cell.chosen ? Commons.Color.background : root.accent
            }
            MouseArea {
              id: pointer
              anchors.fill: parent
              enabled: (!!cell.day || cell.index === 0) && root.editing < 0
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: cell.day ? root.selectDay(cell.day.key) : root.changeStart()
            }
          }
        }
      }
      RowLayout {
        Label {
          text: tr.t("year").arg(root.date.toLocaleDateString(root.locale, "yyyy"))
          opacity: 0.7
          font.pixelSize: Style.font.bodySmall
        }
        Rectangle {
          Layout.fillWidth: true
          height: Style.space(4)
          color: root.wash
          Rectangle {
            height: parent.height
            width: parent.width * Model.yearProgress(root.date.getFullYear(), root.date.getMonth(), root.date.getDate())
            color: root.accent
          }
        }
        Label { text: I18n.formatNumber(Model.yearProgressPercent(root.date.getFullYear(), root.date.getMonth(), root.date.getDate())) + "%" }
      }
    }

    Rectangle {
      Layout.fillHeight: true
      Layout.fillWidth: true
      Layout.preferredWidth: Style.space(390)
      Layout.preferredHeight: Style.space(300)
      color: Qt.alpha(root.ink, 0.04)
      radius: Style.cornerRadius
      ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.gap
        spacing: Style.space(6)
        RowLayout {
          Repeater {
            model: ["day", "next", "late", "search"]
            delegate: Chip {
              required property string modelData
              label: tr.t(modelData)
              chosen: root.mode === modelData
              enabled: !root.composing
              onClicked: root.switchMode(modelData)
            }
          }
        }
        Label {
          Layout.fillWidth: true
          Layout.leftMargin: Style.space(6)
          font.bold: true
          font.pixelSize: Style.font.heading
          text: root.mode === "search" ? tr.t("all") : root.mode === "late" ? tr.t("before")
            : root.date.toLocaleDateString(root.locale, "dddd d MMMM")
        }
        Rectangle {
          Layout.fillWidth: true
          visible: root.mode !== "late"
          implicitHeight: Style.space(38)
          color: root.wash
          radius: Style.cornerRadius
          border.width: input.activeFocus ? 1 : 0
          border.color: root.accent
          TextInput {
            id: input
            objectName: "entry"
            anchors.fill: parent
            anchors.leftMargin: Style.space(9)
            anchors.rightMargin: action.width + Style.space(4)
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            maximumLength: 197
            color: root.ink
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            selectByMouse: true
            onTextChanged: { root.invalid = false; root.deleting = -1 }
            onAccepted: root.commit()
            Keys.onEscapePressed: {
              root.cancel()
              if (root.mode === "search") root.mode = "day"
            }
            Label {
              anchors.fill: parent
              visible: !input.text && !input.preeditText
              opacity: 0.65
              text: tr.t(root.mode === "search" ? "find" : "hint")
            }
          }
          Chip {
            id: action
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            chosen: root.composing
            label: root.mode === "search" ? "×" : root.editing >= 0 ? tr.t("save") : "+"
            onClicked: {
              if (root.mode === "search") root.switchMode("day")
              else if (input.text) root.commit()
              else input.forceActiveFocus()
            }
          }
        }
        Label {
          Layout.fillWidth: true
          visible: root.repository.failed || root.invalid
          text: tr.t(root.repository.failed ? "failure" : "invalid")
          color: Commons.Color.urgent
          wrapMode: Text.Wrap
        }
        ListView {
          id: list
          Layout.fillWidth: true
          Layout.fillHeight: true
          clip: true
          model: root.entries
          boundsBehavior: Flickable.StopAtBounds
          Label {
            anchors.centerIn: parent
            visible: !list.count && root.repository.ready
            opacity: 0.65
            text: tr.t(root.mode === "search" ? "missing" : "empty")
          }
          delegate: RowLayout {
            id: line
            required property var modelData
            readonly property var entry: modelData.item
            width: list.width
            height: Style.space(root.mode === "day" ? 40 : 50)
            spacing: Style.space(3)
            Chip {
              label: line.entry.done ? "✓" : "○"
              chosen: line.entry.done
              onClicked: root.modify(line.modelData.index, false)
            }
            Item {
              Layout.fillWidth: true
              Layout.fillHeight: true
              Column {
                width: parent.width
                anchors.verticalCenter: parent.verticalCenter
                Label {
                  visible: root.mode !== "day"
                  text: new Date(line.entry.day + "T12:00:00").toLocaleDateString(root.locale, "ddd d MMM yyyy")
                  font.pixelSize: Style.font.bodySmall
                  opacity: 0.7
                }
                RowLayout {
                  width: parent.width
                  Label { visible: !!text; color: root.accent; text: line.entry.time }
                  Label {
                    Layout.fillWidth: true
                    text: line.entry.title
                    font.strikeout: line.entry.done
                    opacity: line.entry.done ? 0.55 : 1
                  }
                }
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.edit(line.modelData.index)
              }
            }
            Chip {
              chosen: root.deleting === line.modelData.index
              label: chosen ? tr.t("delete") : "×"
              onClicked: root.modify(line.modelData.index, true)
            }
          }
        }
        Label {
          Layout.fillWidth: true
          font.pixelSize: Style.font.bodySmall
          opacity: 0.7
          text: tr.t(root.composing ? "keysEdit" : "keys")
        }
      }
    }
  }
}
