import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model
import "Agenda.js" as Agenda
import "Holidays.js" as Holidays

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
  implicitHeight: Style.space(stacked ? 730 : prefs.compact ? 424 : 490)
  property double minute: Date.now()
  readonly property var prefs: repository.prefs
  property bool settingsOpen: false
  property bool picking: false
  property bool timeline: false
  property bool future: false
  property bool pinned: false
  property bool keyboardList: false
  property bool expanded: false
  property string filter: ""
  property string hovered: ""
  property string repeatRule: ""
  property int period: 1
  property int alertMinutes: -1
  property var source: null
  property var dragging: null
  property string destination: ""
  property string afterSave: ""
  readonly property var parsed: composing ? Agenda.parse(input.text,selected,source ? source.done : false,todayKey) : null
  readonly property var categories: ["", ...new Set(repository.items.map(v => v.category).filter(Boolean))]
  property var summary: Agenda.schedule(repository.items,todayKey)
  readonly property var upcoming: summary.timed.find(v => v.at >= minute && v.event.day === todayKey)
  property string selected: todayKey
  readonly property date date: new Date(selected + "T12:00:00")
  readonly property int year: date.getFullYear()
  readonly property int month: date.getMonth()
  readonly property var weeks: Model.monthGrid(year, month, weekStart, todayKey)
  readonly property var marks: Agenda.calendar(repository.items,weeks,filter)
  readonly property var holidays: Holidays.holidays(prefs.country,year)
  property string mode: "day"
  property int editing: -1
  property string original: ""
  property string deleting: ""
  property bool invalid: false
  readonly property bool composing: editing >= 0 || input.text.length > 0 && mode !== "search"
  readonly property bool writable: repository.ready && !repository.pending
  readonly property var lookup: Agenda.buildIndex(repository.items)
  readonly property var entries: Agenda.rows(lookup.items, mode === "late" ? todayKey : selected, mode, mode === "search" ? input.text : "",filter,lookup)
  readonly property int completed: entries.filter(r => r.item.done).length
  readonly property var visibleEntries: mode === "day" && !expanded && prefs.collapse !== false && completed
    ? entries.filter(r => !r.item.done) : entries
  readonly property var overdue: prefs.showLate !== false && summary.late ? Agenda.rows(repository.items,todayKey,"late","",filter) : []
  readonly property var lateRows: mode === "day" && selected === todayKey ? overdue : []
  Connections {
    target: root.repository
    function onItemsChanged() { root.deleting = "" }
    function onCommitted() {
      if (!root.afterSave) return
      const day = root.afterSave
      root.cancel()
      root.selectDay(day)
    }
    function onStatusChanged() { if (root.repository.status) root.afterSave = "" }
  }
  blocked: input.activeFocus || notes.activeFocus || settingsOpen
  Commons.Translations { id: tr; directory: Qt.resolvedUrl("i18n") }

  function cancel() {
    editing = -1
    deleting = afterSave = repeatRule = ""
    source = null
    future = pinned = false
    period = 1
    alertMinutes = prefs.reminder === undefined ? -1 : prefs.reminder
    notes.clear()
    input.clear()
    repository.status = ""
    invalid = false
    forceActiveFocus()
  }
  function reset() {
    if (composing) return
    cancel()
    mode = prefs.defaultView || "day"
    timeline = settingsOpen = picking = keyboardList = expanded = false
    filter = ""
    selected = todayKey
    list.positionViewAtBeginning()
  }
  function selectDay(key) {
    if (editing >= 0 || !Agenda.validDate(key)) return
    selected = key
    deleting = ""
    expanded = picking = keyboardList = false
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
    keyboardList = false
    list.positionViewAtBeginning()
    if (mode === "search") input.forceActiveFocus()
  }
  function beginEntry() {
    if (mode === "late") switchMode("day")
    input.forceActiveFocus()
  }
  Component.onCompleted: reset()
  function edit(index, occurrence) {
    if (!writable || composing) return
    const item = occurrence || repository.items[index]
    if (item.external) { selectDay(item.day); return }
    selectDay(item.day)
    editing = index
    source = item
    original = JSON.stringify(repository.items[index])
    repeatRule = item.repeat || ""
    period = item.interval || 1
    pinned = !!item.pin
    alertMinutes = item.remind === undefined ? -1 : item.remind
    notes.text = item.notes || ""
    input.text = Agenda.editText(item)
    input.forceActiveFocus()
    input.selectAll()
  }
  function commit() {
    if (mode === "search" || !writable) return
    let next = repository.items.slice()
    if (source && JSON.stringify(next.find(i => i.id === source.id)) !== original) {
      repository.status = "conflict"
      return
    }
    if (!parsed) { invalid = true; return }
    if (source && future && parsed.day < source.day && repository.items.find(i=>i.id===source.id).day !== source.day) {
      invalid = true
      return
    }
    const item = Object.assign({},parsed,{pin:pinned,notes:notes.text})
    if (!item.repeat && repeatRule) { item.repeat = repeatRule; item.interval = period }
    if (!item.repeat) delete item.until
    if (source && item.repeat && source.skip) item.skip = source.skip
    if (item.time && item.remind === undefined && alertMinutes >= 0) item.remind = alertMinutes
    if (item.repeat === "weekday") {
      while ([0,6].includes(new Date(item.day+"T12:00:00").getDay())) item.day = Agenda.shift(item.day,1)
    }
    if (!source) next.push(item)
    else next = Agenda.change(next,source,item,future)
    if (!repository.save(next)) {
      invalid = true
      return
    }
    afterSave = item.day
  }
  function modify(index, remove, occurrence) {
    if (!writable || composing) return
    const item = occurrence || repository.items[index]
    if (item.external) return
    const key = item.id + ":" + item.day
    if (remove && deleting !== key) { deleting = key; return }
    deleting = ""
    repository.save(Agenda.change(repository.items,item,remove ? null : Object.assign({},item,{done:!item.done}),false))
  }
  function dropAt(point) {
    const pos = calendar.mapFromItem(point,0,0)
    const cell = calendar.childAt(pos.x,pos.y)
    destination = cell && cell.day ? cell.day.key : ""
  }
  function finishDrag() {
    if (destination && dragging && !dragging.external && destination !== dragging.day && writable && repository.items.some(i=>i.id===dragging.id))
      repository.save(Agenda.change(repository.items,dragging,Object.assign({},dragging,{day:destination}),false))
    dragging = null
    destination = ""
  }
  function cycleFilter() {
    filter = categories[(categories.indexOf(filter)+1)%categories.length]
  }
  onTodayKeyChanged: if (prefs && !composing) reset()
  onMoveRequested: (dx, dy) => {
    if (keyboardList && dy) list.currentIndex = Math.max(0,Math.min(list.count-1,list.currentIndex+dy))
    else step(dx + 7 * dy, 0)
  }
  onActivateRequested: {
    if (keyboardList && list.currentItem) edit(list.currentItem.modelData.index,list.currentItem.entry)
    else beginEntry()
  }
  onDeleteRequested: if (keyboardList && list.currentItem) modify(list.currentItem.modelData.index,true,list.currentItem.entry)
  onTextKey: t => {
    if (t === "g") { keyboardList = !keyboardList; list.currentIndex = 0 }
    else if (t === "c" && keyboardList && list.currentItem) modify(list.currentItem.modelData.index,false,list.currentItem.entry)
    else if (t === "u" && writable) repository.undo()
    else if (t === "v") timeline = !timeline
    else if (t === "[") step(0, -1)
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
    property string icon: ""
    property string description: label
    property bool chosen: false
    Accessible.role: Accessible.Button
    Accessible.name: description
    Accessible.onPressAction: if (enabled) clicked()
    signal clicked()
    implicitHeight: Style.space(30)
    implicitWidth: icon ? implicitHeight : caption.implicitWidth + Style.space(18)
    radius: Style.cornerRadius
    color: chosen ? Qt.alpha(root.accent, 0.18) : hover.containsMouse ? root.wash : "transparent"
    opacity: enabled ? 1 : 0.45
    Label {
      id: caption
      visible: !chip.icon
      anchors.centerIn: parent
      color: chip.chosen || hover.containsMouse ? root.accent : root.ink
      font.bold: chip.chosen
    }
    Loader {
      anchors.fill: parent
      active: !!chip.icon
      sourceComponent: OpticalGlyph {
        text: chip.icon
        fontSize: Style.font.iconLarge
        paintedSize: Style.space(chip.icon === "󰅖" ? 11 : 15)
        opacity: chip.icon === "󰅖" && !hover.containsMouse ? 0.65 : 1
        color: caption.color
      }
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
      visible: !root.settingsOpen
      Layout.topMargin: root.stacked ? 0 : root.gap
      Layout.bottomMargin: root.stacked ? 0 : root.gap
      Layout.fillHeight: true
      Layout.fillWidth: true
      Layout.preferredWidth: Style.space(382)
      Layout.preferredHeight: Style.space(350)
      spacing: Style.space(5)
      RowLayout {
        spacing: Style.space(3)
        Chip {
          icon: "󰢻"
          description: tr.t("settings")
          onClicked: { root.settingsOpen = true; settings.forceActiveFocus() }
        }
        Label {
          Layout.fillWidth: true
          Layout.preferredHeight: Style.space(30)
          font.bold: true
          font.pixelSize: Style.font.heading
          text: root.locale.standaloneMonthName(root.date.getMonth(), Locale.LongFormat)
                + " " + root.date.toLocaleDateString(root.locale, "yyyy")
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: { root.picking = !root.picking; root.timeline = false }
          }
        }
        Chip { label: tr.t(root.timeline ? "month" : "week"); chosen: root.timeline; onClicked: { root.timeline = !root.timeline; root.picking = false } }
        Chip { icon: I18n.rightToLeft ? "󰅂" : "󰅁"; description: tr.t("prevPeriod"); onClicked: root.timeline ? root.step(-7,0) : root.step(0, -1) }
        Chip { label: tr.t("today"); chosen: root.selected === root.todayKey; onClicked: root.selectDay(root.todayKey) }
        Chip { icon: I18n.rightToLeft ? "󰅁" : "󰅂"; description: tr.t("nextPeriod"); onClicked: root.timeline ? root.step(7,0) : root.step(0, 1) }
      }
      GridLayout {
        visible: root.picking
        Layout.fillWidth: true
        Layout.fillHeight: true
        columns: 3
        Chip { label: "-10"; onClicked: root.step(0,-120), root.picking = true }
        Chip { label: "-1"; onClicked: root.step(0,-12), root.picking = true }
        Chip { label: "+1"; onClicked: root.step(0,12), root.picking = true }
        Repeater {
          model: 12
          delegate: Chip {
            required property int index
            Layout.fillWidth: true
            label: root.locale.standaloneMonthName(index,Locale.ShortFormat)
            chosen: root.month === index
            onClicked: root.step(0,index-root.month)
          }
        }
        Chip { label: "+10"; onClicked: root.step(0,120), root.picking = true }
      }
      Loader {
        Layout.fillHeight: true
        Layout.fillWidth: true
        active: root.timeline
        visible: active
        sourceComponent: Week { planner: root }
      }
      Grid {
        id: calendar
        visible: !root.picking && !root.timeline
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
            objectName: day ? "day-"+day.key : ""
            required property int index
            readonly property int rowNumber: Math.floor(index / 8)
            readonly property int col: index % 8
            readonly property var day: rowNumber && col ? root.weeks[rowNumber - 1].days[col - 1] : null
            readonly property bool chosen: !!day && day.key === root.selected
            readonly property var bucket: day ? root.marks[day.key] || [] : []
            width: calendar.width / 8
            height: calendar.height / 7
            Rectangle {
              anchors.fill: parent
              anchors.margins: Style.space(2)
              radius: Style.cornerRadius
              color: cell.chosen ? root.accent : pointer.containsMouse ? root.wash :
                cell.day && root.weeks[cell.rowNumber-1].days.some(v=>v.today) ? Qt.alpha(root.accent,0.07) : "transparent"
              border.width: cell.day && (cell.day.today || root.destination === cell.day.key) ? 2 : 0
              border.color: root.accent
            }
            Label {
              anchors.centerIn: parent
              font.pixelSize: cell.day ? Style.font.subtitle : Style.font.bodySmall
              font.bold: cell.chosen || !!cell.day && cell.day.today
              text: cell.day ? I18n.formatNumber(cell.day.day)
                : cell.rowNumber ? root.prefs.numbers === false ? "" : I18n.formatNumber(root.weeks[cell.rowNumber - 1].week)
                : cell.col ? root.locale.dayName((root.weekStart + cell.col - 1) % 7, Locale.ShortFormat) : "W"
              opacity: cell.day ? (cell.day.inMonth ? 1 : 0.4) : cell.col ? 0.8 : 0.55
              color: cell.chosen ? Commons.Color.background : cell.day && cell.day.weekend && root.prefs.weekends !== false ? root.accent : root.ink
            }
            Label {
              anchors.top: parent.top
              anchors.right: parent.right
              visible: !!cell.day && !!root.holidays[cell.day.key]
              color: cell.chosen ? Commons.Color.background : root.accent
              text: "✦"
            }
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              anchors.bottom: parent.bottom
              anchors.bottomMargin: Style.space(5)
              spacing: Style.space(3)
              Repeater {
                model: cell.bucket.slice(0,3)
                delegate: Rectangle {
                  required property var modelData
                  width: Style.space(5)
                  height: width
                  radius: width/2
                  opacity: modelData.done ? 0.4 : 1
                  color: cell.chosen ? Commons.Color.background : Agenda.categoryColor(modelData.category,root.prefs,root.accent)
                }
              }
            }
            MouseArea {
              id: pointer
              anchors.fill: parent
              enabled: (!!cell.day || cell.index === 0) && root.editing < 0
              hoverEnabled: true
              onEntered: if (cell.day) root.hovered = cell.day.key
              onExited: if (cell.day && root.hovered === cell.day.key) root.hovered = ""
              cursorShape: Qt.PointingHandCursor
              onClicked: cell.day ? root.selectDay(cell.day.key) : root.changeStart()
            }
          }
        }
      }
      Rectangle {
        id: preview
        Layout.fillWidth: true
        implicitHeight: Style.space(74)
        color: root.wash
        radius: Style.cornerRadius
        readonly property string key: root.hovered || root.selected
        readonly property var agenda: root.marks[key] || []
        Column {
          anchors.centerIn: parent
          width: parent.width - Style.space(18)
          spacing: Style.space(3)
          Label {
            width: parent.width
            text: new Date(preview.key+"T12:00:00").toLocaleDateString(root.locale,"ddd d MMM") +
              (root.holidays[preview.key] ? "   ·   " + root.holidays[preview.key] : preview.agenda.length ? "   ·   " + tr.t("preview") : "")
            font.bold: true
            color: root.accent
          }
          Label {
            width: parent.width
            visible: !preview.agenda.length
            opacity: 0.7
            text: tr.t(preview.key === root.selected ? "hoverHint" : "empty")
          }
          Repeater {
            model: preview.agenda.slice(0,2)
            delegate: Label {
              required property var modelData
              width: parent.width
              text: (modelData.time || "•") + "   " + modelData.title
              font.strikeout: modelData.done
            }
          }
        }
      }
      RowLayout {
        visible: root.prefs.yearMeter !== false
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
    Preferences {
      id: settings
      visible: root.settingsOpen
      Layout.topMargin: root.stacked ? 0 : root.gap
      Layout.bottomMargin: root.stacked ? 0 : root.gap
      Layout.fillHeight: true
      Layout.fillWidth: true
      Layout.preferredWidth: Style.space(382)
      Layout.preferredHeight: Style.space(350)
      planner: root
      onDismiss: { root.settingsOpen = false; root.forceActiveFocus() }
    }

    Rectangle {
      Layout.fillHeight: true
      Layout.fillWidth: true
      Layout.preferredWidth: Style.space(446)
      Layout.preferredHeight: Style.space(300)
      color: Qt.alpha(root.ink, 0.04)
      radius: Style.cornerRadius
      ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.gap
        spacing: Style.space(6)
        RowLayout {
          spacing: 0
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
          Item { Layout.fillWidth: true }
          Chip { icon: root.filter ? "" : "󰈶"; label: root.filter ? "#" + root.filter.slice(0,8) : ""; description: tr.t("filter"); chosen: !!root.filter; onClicked: root.cycleFilter() }
          Chip { icon: "󰕌"; description: tr.t("undo"); enabled: !!root.repository.previous && !root.composing; onClicked: root.repository.undo() }
        }
        RowLayout {
          Layout.fillWidth: true
          Label {
            Layout.fillWidth: true
            Layout.leftMargin: Style.space(9)
            Layout.preferredHeight: Style.space(30)
            font.bold: true
            font.pixelSize: Style.font.heading
            text: root.mode === "search" ? tr.t("all") : root.mode === "late" ? tr.t("before")
              : root.date.toLocaleDateString(root.locale, "dddd d MMMM")
          }
          Chip {
            visible: root.mode === "day" && root.entries.length > 0
            label: (root.expanded ? "− " : "+ ") + I18n.formatNumber(root.completed) + " / " + I18n.formatNumber(root.entries.length)
            onClicked: root.expanded = !root.expanded
          }
        }
        Rectangle {
          Layout.fillWidth: true
          visible: root.mode === "day" && root.entries.length > 0
          height: Style.space(3)
          color: root.wash
          Rectangle {
            height: parent.height
            width: parent.width * root.completed / Math.max(1,root.entries.length)
            color: root.accent
          }
        }
        Label {
          visible: root.mode === "day" && root.selected === root.todayKey && !!root.upcoming && !root.composing
          Layout.fillWidth: true
          Layout.leftMargin: Style.space(9)
          color: root.accent
          text: root.upcoming ? tr.t("upNext").arg(I18n.formatNumber(Math.round((root.upcoming.at-root.minute)/60000))).arg(root.upcoming.event.title) : ""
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
            maximumLength: 320
            color: root.ink
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            selectByMouse: true
            selectionColor: root.accent
            selectedTextColor: Commons.Color.background
            readOnly: !!root.afterSave
            onTextChanged: {
              root.invalid = false
              root.deleting = ""
              if (root.parsed && root.parsed.remind !== undefined) root.alertMinutes = root.parsed.remind
            }
            onActiveFocusChanged: if (activeFocus && !text && !root.source) root.alertMinutes = root.prefs.reminder === undefined ? -1 : root.prefs.reminder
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
            icon: root.mode === "search" ? "󰅖" : root.editing >= 0 ? "" : "󰐕"
            label: root.editing >= 0 ? tr.t("save") : ""
            description: tr.t(root.mode === "search" ? "close" : root.editing >= 0 ? "save" : "add")
            onClicked: {
              if (root.mode === "search") root.switchMode("day")
              else if (input.text) root.commit()
              else input.forceActiveFocus()
            }
          }
        }
        ColumnLayout {
          visible: root.composing
          Layout.fillWidth: true
          Label {
            Layout.fillWidth: true
            color: root.accent
            text: root.parsed ? root.parsed.day + "   " + (root.parsed.repeat ? "↻ " : "") + Agenda.editText(root.parsed) : tr.t("invalid")
          }
          RowLayout {
            spacing: 0
            Chip {
              readonly property string rule: root.parsed && root.parsed.repeat || root.repeatRule
              label: tr.t(rule === "year" ? "yearRule" : rule || "once")
              chosen: !!root.repeatRule
              enabled: !(root.parsed && root.parsed.repeat) && (!root.source || !root.source.repeat || root.future)
              onClicked: {
                const rules = ["","day","weekday","week","month","year"]
                root.repeatRule = rules[(rules.indexOf(root.repeatRule)+1)%rules.length]
                root.period = 1
              }
            }
            Chip {
              visible: !!root.repeatRule && root.repeatRule !== "weekday"
              label: "×" + I18n.formatNumber(root.period)
              onClicked: root.period = root.period%12+1
            }
            Chip { label: tr.t("pin"); chosen: root.pinned; onClicked: root.pinned = !root.pinned }
            Chip {
              visible: !!root.source && !!root.source.repeat
              label: tr.t(root.future ? "future" : "single")
              chosen: root.future
              onClicked: root.future = !root.future
            }
            Chip {
              visible: !!root.source
              label: tr.t("copy")
              onClicked: { root.source = null; root.editing = -1; root.repeatRule = ""; input.forceActiveFocus() }
            }
            Chip { icon: "󰅖"; description: tr.t("close"); onClicked: root.cancel() }
          }
          RowLayout {
            Layout.fillWidth: true
            Chip {
              visible: !!root.parsed && !!root.parsed.time
              chosen: root.alertMinutes >= 0
              label: "◷ " + (root.alertMinutes < 0 ? tr.t("off") : I18n.formatNumber(root.alertMinutes)+"m")
              onClicked: {
                const times = [-1,0,5,10,15,30,60]
                root.alertMinutes = times[(times.indexOf(root.alertMinutes)+1)%times.length]
                input.text = input.text.replace(/\s~\d+m\b/ig,"")
              }
            }
            TextInput {
              id: notes
              Layout.fillWidth: true
              Layout.preferredHeight: Style.space(28)
              maximumLength: 500
              color: root.ink
              clip: true
              font.family: Style.font.family
              font.pixelSize: Style.font.body
              verticalAlignment: TextInput.AlignVCenter
              selectByMouse: true
              selectionColor: root.accent
              selectedTextColor: Commons.Color.background
              onAccepted: root.commit()
              Keys.onEscapePressed: root.cancel()
              Label { anchors.fill: parent; visible: !notes.text; opacity: 0.6; text: tr.t("notes") }
            }
            Chip {
              readonly property var link: notes.text.match(/https:\/\/[^\s<>"]+/i)
              visible: !!link
              label: tr.t("open")
              onClicked: if (link) Qt.openUrlExternally(link[0])
            }
          }
          Chip {
            visible: !!root.source && !!root.source.repeat && root.future
            label: tr.t(root.deleting === "series" ? "delete" : "stop")
            onClicked: {
              if (root.deleting !== "series") { root.deleting = "series"; return }
              if (JSON.stringify(root.repository.items.find(i=>i.id===root.source.id)) !== root.original) {
                root.repository.status = "conflict"
                return
              }
              if (root.repository.save(Agenda.change(root.repository.items,root.source,null,true))) root.afterSave = root.selected
            }
          }
        }
        Label {
          Layout.fillWidth: true
          visible: root.repository.failed || root.invalid || !!root.repository.status
          text: tr.t(root.repository.failed ? "failure" : root.invalid ? "invalid" : root.repository.status || "failure")
          color: ["synced","exported","backed"].includes(root.repository.status) ? root.accent : Commons.Color.urgent
          wrapMode: Text.Wrap
        }
        ListView {
          id: list
          Layout.fillWidth: true
          Layout.fillHeight: true
          clip: true
          model: root.visibleEntries
          highlight: Rectangle { color: root.keyboardList ? root.wash : "transparent" }
          highlightMoveDuration: 0
          boundsBehavior: Flickable.StopAtBounds
          Column {
            anchors.centerIn: parent
            visible: !list.count && root.repository.ready
            spacing: Style.space(10)
            OpticalGlyph {
              anchors.horizontalCenter: parent.horizontalCenter
              width: Style.space(30)
              height: width
              paintedSize: Style.space(25)
              fontSize: Style.font.display
              text: root.mode === "search" ? "󰍉" : root.completed ? "󰱄" : "󰭦"
              color: root.ink
              opacity: 0.45
            }
            Label {
              opacity: 0.75
              text: tr.t(root.mode === "search" ? "missing" : root.completed ? "finished" : "empty")
            }
          }
          delegate: RowLayout {
            id: line
            required property var modelData
            readonly property var entry: modelData.item
            width: list.width
            height: Style.space(root.mode === "day" ? root.prefs.compact ? 32 : 42 : 50)
            spacing: Style.space(3)
            Chip {
              icon: line.entry.external ? "󰏌" : line.entry.done ? "󰗡" : "󰝦"
              description: line.entry.title
              enabled: !line.entry.external
              chosen: line.entry.done
              onClicked: root.modify(line.modelData.index, false,line.entry)
            }
            Rectangle {
              width: Style.space(3)
              height: Style.space(19)
              color: Agenda.categoryColor(line.entry.category,root.prefs,root.accent)
              visible: !!line.entry.category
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
                  Label { visible: !!text; color: root.accent; text: line.entry.time + (line.entry.end ? "–"+line.entry.end : "") }
                  Label {
                    Layout.fillWidth: true
                    text: (line.entry.pin ? "★ " : "") + (line.entry.repeat ? "↻ " : "") + (line.entry.priority === "high" ? "! " : "") + line.entry.title
                    color: line.entry.priority === "high" ? Commons.Color.urgent : root.ink
                    font.bold: !!line.entry.pin
                    font.strikeout: line.entry.done
                    opacity: line.entry.done ? 0.55 : 1
                  }
                }
              }
              MouseArea {
                objectName: "drag-"+line.entry.title
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                drag.target: ghost
                onPressed: mouse => {
                  const pt = mapToItem(root,mouse.x,mouse.y)
                  ghost.x = pt.x; ghost.y = pt.y
                }
                onPositionChanged: mouse => {
                  if (!drag.active || root.composing || !calendar.visible || line.entry.external) return
                  root.dragging = line.entry
                  root.dropAt(ghost)
                }
                onReleased: if (root.dragging) root.finishDrag()
                onCanceled: { root.dragging = null; root.destination = "" }
                onClicked: if (!drag.active) root.edit(line.modelData.index,line.entry)
              }
            }
            Chip {
              visible: !line.entry.external
              chosen: root.deleting === line.entry.id + ":" + line.entry.day
              icon: chosen ? "" : "󰅖"
              label: chosen ? tr.t("delete") : ""
              description: tr.t("delete")
              onClicked: root.modify(line.modelData.index, true,line.entry)
            }
          }
        }
        Chip {
          visible: root.lateRows.length > 0 && !root.composing
          Layout.fillWidth: true
          label: tr.t("late") + "  " + I18n.formatNumber(root.lateRows.length) + "   ·   " +
            (root.lateRows.length ? root.lateRows[0].item.title.slice(0,22) : "")
          onClicked: root.switchMode("late")
        }
        Label {
          Layout.fillWidth: true
          horizontalAlignment: Text.AlignHCenter
          font.pixelSize: Style.font.bodySmall
          opacity: 0.7
          text: tr.t(root.composing ? "keysEdit" : "keys")
        }
      }
    }
  }
  Rectangle {
    id: ghost
    visible: !!root.dragging
    width: Style.space(150)
    height: Style.space(30)
    color: Commons.Color.background
    border.color: root.accent
    Label { anchors.fill: parent; anchors.margins: 4; text: root.destination || (root.dragging ? root.dragging.title : "") }
  }
}
