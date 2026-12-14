pragma ComponentBehavior: Bound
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
  readonly property var popupColors: Commons.Color.popups
  readonly property var fonts: Style.font
  readonly property color ink: popupColors.text
  readonly property color accent: Commons.Color.accent
  readonly property color softAccent: Qt.tint(accent, Qt.alpha(ink, 0.32))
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
  property var draft: null
  property bool keyboardList: false
  property bool expanded: false
  property string filter: ""
  property string hovered: ""
  property var source: null
  property var dragging: null
  property string destination: ""
  property string afterSave: ""
  readonly property var parsed: input.text && mode !== "search" ? Agenda.parse(input.text,selected,false,todayKey) : null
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
  property string original: ""
  property string deleting: ""
  property bool invalid: false
  readonly property bool composing: !!draft || input.text.length > 0 && mode !== "search"
  readonly property bool writable: repository.ready && !repository.pending
  readonly property var lookup: Agenda.buildIndex(repository.items)
  readonly property var entries: Agenda.rows(lookup.items, mode === "late" ? todayKey : selected, mode, mode === "search" ? input.text : "",filter,lookup)
  readonly property int completed: entries.filter(r => r.item.done).length
  readonly property var visibleEntries: mode === "day" && !expanded && prefs.collapse !== false && completed
    ? entries.filter(r => !r.item.done) : entries
  readonly property int timeWidth: Style.space(visibleEntries.some(row => row.item.end) ? 86 : 65)
  readonly property var currentRow: keyboardList ? visibleEntries[list.currentIndex] : null
  readonly property var overdue: prefs.showLate !== false && summary.late ? Agenda.rows(repository.items,todayKey,"late","",filter) : []
  readonly property var lateRows: mode === "day" && selected === todayKey ? overdue : []
  Connections {
    target: root.repository
    function onItemsChanged() {
      root.deleting = ""
      root.dragging = null
      root.destination = ""
    }
    function onCommitted() {
      if (!root.afterSave) return
      const day = root.afterSave
      root.cancel()
      root.selectDay(day)
    }
    function onStatusChanged() { if (root.repository.status) root.afterSave = "" }
  }
  blocked: input.activeFocus || !!draft || settingsOpen || filterPicker.popupOpen
  Commons.Translations { id: tr; directory: Qt.resolvedUrl("i18n") }

  function cancel() {
    draft = null
    deleting = afterSave = ""
    source = null
    future = false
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
    if (!Agenda.validDate(key)) return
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
    if (draft || !writable) return
    settingsOpen = false
    if (mode === "search") switchMode("day")
    if (input.text && !parsed) { invalid = true; return }
    const seed = parsed || {title:"",day:selected,time:"",category:filter}
    input.clear()
    selectDay(seed.day)
    draft = seed
  }
  Component.onCompleted: reset()
  function edit(index, occurrence) {
    if (!writable || composing) return
    settingsOpen = false
    const item = occurrence || repository.items[index]
    if (item.external) { selectDay(item.day); return }
    selectDay(item.day)
    source = item
    original = JSON.stringify(repository.items[index])
    draft = item
  }
  function endSeries() {
    if (deleting !== "series") { deleting = "series"; return }
    if (JSON.stringify(repository.items.find(i=>i.id===source.id)) !== original) {
      repository.status = "conflict"
      return
    }
    if (repository.save(Agenda.change(repository.items,source,null,true))) afterSave = selected
  }
  function commit(value) {
    if (mode === "search" || !writable) return
    let next = repository.items.slice()
    if (source && JSON.stringify(next.find(i => i.id === source.id)) !== original) {
      repository.status = "conflict"
      return
    }
    if (!value && (!parsed || draft)) { invalid = true; return }
    const item = Object.assign({},value || parsed)
    if (!value && item.time && item.remind === undefined && prefs.reminder >= 0) item.remind = prefs.reminder
    if (source && future && item.day < source.day && repository.items.find(i=>i.id===source.id).day !== source.day) {
      invalid = true
      return
    }
    if (!item.repeat) delete item.until
    if (source && item.repeat && source.skip) item.skip = source.skip
    if (item.repeat === "weekday") {
      while ([0,6].includes(new Date(item.day+"T12:00:00").getDay())) item.day = Agenda.shift(item.day,1)
    }
    if (item.until && item.until < item.day) { invalid = true; return }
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
    const cell = calendar.childAt(pos.x,pos.y) as CalendarCell
    destination = cell && cell.day ? cell.day.key : ""
  }
  function finishDrag() {
    if (destination && dragging && !dragging.external && destination !== dragging.day && writable && repository.items.some(i=>i.id===dragging.id))
      repository.save(Agenda.change(repository.items,dragging,Object.assign({},dragging,{day:destination}),false))
    dragging = null
    destination = ""
  }
  onTodayKeyChanged: if (prefs && !composing) reset()
  onActiveFocusChanged: if (activeFocus && draft && editor.item) (editor.item as Editor).resume()
  onMoveRequested: (dx, dy) => {
    if (keyboardList && dy) list.currentIndex = Math.max(0,Math.min(list.count-1,list.currentIndex+dy))
    else step(dx + 7 * dy, 0)
  }
  onActivateRequested: {
    if (currentRow) edit(currentRow.index,currentRow.item)
    else {
      if (mode === "late") switchMode("day")
      input.forceActiveFocus()
    }
  }
  onDeleteRequested: if (currentRow) modify(currentRow.index,true,currentRow.item)
  onTextKey: t => {
    if (t === "g") { keyboardList = !keyboardList; list.currentIndex = 0 }
    else if (t === "c" && currentRow) modify(currentRow.index,false,currentRow.item)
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
    font.family: root.fonts.family
    font.pixelSize: root.fonts.body
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
  }
  component Chip: DayButton {}
  component CalendarCell: Item {
    required property int index
    readonly property int rowNumber: Math.floor(index / 8)
    readonly property int col: index % 8
    readonly property var day: rowNumber && col ? root.weeks[rowNumber - 1].days[col - 1] : null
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
      Layout.preferredHeight: Style.space(root.stacked && root.draft ? 245 : 350)
      spacing: Style.space(5)
      RowLayout {
        spacing: Style.space(3)
        Chip {
          icon: "󰢻"
          description: tr.t("settings")
          enabled: !root.draft
          onClicked: { root.settingsOpen = true; settings.forceActiveFocus() }
        }
        Label {
          Layout.fillWidth: true
          Layout.preferredHeight: Style.space(30)
          font.bold: true
          font.pixelSize: root.fonts.heading
          text: root.locale.standaloneMonthName(root.date.getMonth(), Locale.LongFormat)
                + " " + root.date.toLocaleDateString(root.locale, "yyyy")
          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            id: monthPointer
            PanelToolTip { visible: monthPointer.containsMouse; text: tr.t("pickMonth") }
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
        Chip { label: "-10"; onClicked: { root.step(0,-120); root.picking = true } }
        Chip { label: "-1"; onClicked: { root.step(0,-12); root.picking = true } }
        Chip { label: "+1"; onClicked: { root.step(0,12); root.picking = true } }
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
        Chip { label: "+10"; onClicked: { root.step(0,120); root.picking = true } }
      }
      Loader {
        id: weekView
        Layout.fillHeight: true
        Layout.fillWidth: true
        active: root.timeline
        visible: active
        onLoaded: weekReveal.restart()
        NumberAnimation {
          id: weekReveal
          target: weekView
          property: "opacity"
          from: 0.75
          to: 1
          duration: Style.duration(140)
          easing.type: Easing.OutCubic
        }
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
          delegate: CalendarCell {
            id: cell
            objectName: day ? "day-"+day.key : ""
            readonly property bool chosen: !!day && day.key === root.selected
            readonly property bool holiday: !!day && !!root.holidays[day.key]
            readonly property var bucket: day ? root.marks[day.key] || [] : []
            readonly property bool compact: height < Style.space(36)
            width: calendar.width / 8
            height: calendar.height / 7
            Rectangle {
              anchors.fill: parent
              anchors.margins: Style.space(2)
              radius: Style.cornerRadius
              color: cell.chosen ? Qt.alpha(root.accent,0.24) : pointer.containsMouse ? root.wash : "transparent"
              Behavior on color { ColorAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
              border.width: cell.day && (cell.day.today || root.destination === cell.day.key) ? 1 : 0
              border.color: root.accent
            }
            Rectangle {
              visible: !cell.col && root.prefs.numbers !== false
              anchors.right: parent.right
              width: 1
              height: parent.height
              color: root.wash
            }
            Label {
              anchors.centerIn: parent
              anchors.verticalCenterOffset: cell.day ? -Style.space(3) : 0
              font.pixelSize: cell.day ? root.fonts.subtitle : cell.col ? root.fonts.bodySmall : root.fonts.caption
              font.bold: cell.chosen || !!cell.day && cell.day.today
              text: cell.day ? I18n.formatNumber(cell.day.day)
                : cell.rowNumber ? root.prefs.numbers === false ? "" : I18n.formatNumber(root.weeks[cell.rowNumber - 1].week)
                : cell.col ? root.locale.dayName((root.weekStart + cell.col - 1) % 7, Locale.ShortFormat) : "W"
              opacity: cell.day ? (cell.day.inMonth ? 1 : 0.4) : cell.col ? 0.8 : 0.55
              color: cell.chosen ? root.ink : cell.day && cell.day.today ? root.accent :
                cell.day && cell.day.weekend && root.prefs.weekends !== false ? root.softAccent : root.ink
            }
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              anchors.bottom: parent.bottom
              anchors.bottomMargin: Style.space(cell.compact ? 3 : 7)
              spacing: Style.space(3)
              Rectangle {
                visible: cell.holiday
                width: Style.space(cell.compact ? 3 : 5)
                height: width
                radius: width/2
                color: root.softAccent
              }
              Repeater {
                model: cell.bucket.slice(0,3)
                delegate: Rectangle {
                  required property var modelData
                  width: Style.space(cell.compact ? 3 : 5)
                  height: width
                  radius: width/2
                  opacity: modelData.done ? 0.4 : 1
                  color: Agenda.eventColor(modelData,root.prefs,root.accent)
                }
              }
            }
            MouseArea {
              id: pointer
              anchors.fill: parent
              enabled: !!cell.day || cell.index === 0
              hoverEnabled: true
              onEntered: if (cell.day) root.hovered = cell.day.key
              onExited: if (cell.day && root.hovered === cell.day.key) root.hovered = ""
              cursorShape: Qt.PointingHandCursor
              onClicked: cell.day ? root.selectDay(cell.day.key) : root.changeStart()
              Loader {
                anchors.fill: parent
                active: cell.index === 0 && pointer.containsMouse
                sourceComponent: PanelToolTip { visible: true; text: tr.t("weekStart") }
              }
            }
          }
        }
      }
      Rectangle {
        id: preview
        visible: !root.stacked || !root.draft
        Layout.fillWidth: true
        implicitHeight: Style.space(74)
        color: Qt.alpha(root.accent,0.065)
        radius: Style.cornerRadius
        readonly property string key: root.hovered || root.selected
        readonly property var agenda: root.marks[key] || []
        Column {
          anchors.centerIn: parent
          width: parent.width - Style.space(26)
          spacing: Style.space(5)
          Label {
            width: parent.width
            text: new Date(preview.key+"T12:00:00").toLocaleDateString(root.locale,"ddd d MMM") +
              (root.holidays[preview.key] ? "   ·   " + root.holidays[preview.key] : preview.agenda.length ? "   ·   " + tr.t("preview") : "")
            font.bold: true
            color: root.softAccent
          }
          Label {
            width: parent.width
            visible: !preview.agenda.length
            opacity: 0.7
            text: tr.t(preview.key === root.selected ? "hoverHint" : "empty")
          }
          Repeater {
            model: preview.agenda.slice(0,2)
            delegate: RowLayout {
              id: previewRow
              required property var modelData
              width: parent.width
              spacing: Style.space(9)
              Rectangle {
                implicitWidth: Style.space(5)
                implicitHeight: implicitWidth
                radius: width/2
                color: Agenda.eventColor(previewRow.modelData,root.prefs,root.accent)
              }
              Label {
                text: previewRow.modelData.time || tr.t("allDay")
                font.pixelSize: root.fonts.bodySmall
                opacity: 0.75
              }
              Label {
                Layout.fillWidth: true
                text: previewRow.modelData.title
                font.strikeout: previewRow.modelData.done
              }
            }
          }
        }
      }
      RowLayout {
        visible: root.prefs.yearMeter !== false && (!root.stacked || !root.draft)
        spacing: Style.space(10)
        Layout.topMargin: Style.space(4)
        Label {
          text: tr.t("year").arg(root.date.toLocaleDateString(root.locale, "yyyy"))
          opacity: 0.7
          font.pixelSize: root.fonts.bodySmall
        }
        Rectangle {
          Layout.fillWidth: true
          implicitHeight: Style.space(2)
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
      Layout.preferredHeight: Style.space(root.stacked && root.draft ? 470 : 300)
      color: Qt.alpha(root.ink, 0.04)
      radius: Style.cornerRadius
      Loader {
        id: editor
        anchors.fill: parent
        anchors.margins: root.gap
        active: !!root.draft
        focus: active
        sourceComponent: Editor { planner: root }
        onLoaded: (item as Editor).forceActiveFocus()
      }
      ColumnLayout {
        visible: !editor.active
        anchors.fill: parent
        anchors.margins: root.gap
        spacing: Style.space(root.prefs.compact ? 6 : 9)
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
          Picker {
            id: filterPicker
            Layout.preferredWidth: Style.space(106)
            Layout.minimumWidth: Style.space(50)
            label: tr.t("filter")
            selected: root.filter
            options: root.categories.map(c=>({value:c,label:c ? "#"+c : tr.t("allTags")}))
            onPicked: choice => { root.filter = choice; root.forceActiveFocus() }
          }
          Chip { icon: "󰕌"; description: tr.t("undo"); enabled: !!root.repository.previous && !root.composing; onClicked: root.repository.undo() }
        }
        RowLayout {
          Layout.fillWidth: true
          Label {
            Layout.fillWidth: true
            Layout.leftMargin: Style.space(9)
            Layout.preferredHeight: Style.space(30)
            font.bold: true
            font.pixelSize: root.fonts.heading
            text: root.mode === "search" ? tr.t("all") : root.mode === "late" ? tr.t("before")
              : root.date.toLocaleDateString(root.locale, "dddd d MMMM")
          }
          Chip {
            visible: root.mode === "day" && root.entries.length > 0
            label: "󰗡  " + I18n.formatNumber(root.completed) + " / " + I18n.formatNumber(root.entries.length) +
              (canExpand ? root.expanded ? "  󰅃" : "  󰅀" : "")
            readonly property bool canExpand: root.completed > 0 && root.prefs.collapse !== false
            chosen: root.completed === root.entries.length
            enabled: canExpand
            opacity: 1
            onClicked: root.expanded = !root.expanded
          }
        }
        Rectangle {
          Layout.fillWidth: true
          visible: root.mode === "day" && root.entries.length > 0
          implicitHeight: Style.space(3)
          color: root.wash
          Rectangle {
            height: parent.height
            width: parent.width * root.completed / Math.max(1,root.entries.length)
            color: root.accent
            Behavior on width { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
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
            font.family: root.fonts.family
            font.pixelSize: root.fonts.body
            selectByMouse: true
            selectionColor: root.accent
            selectedTextColor: Commons.Color.background
            readOnly: !!root.afterSave
            onTextChanged: {
              root.invalid = false
              root.deleting = ""
            }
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
            icon: root.mode === "search" ? "󰅖" : input.text ? "󰢧" : "󰐕"
            description: tr.t(root.mode === "search" ? "close" : "add")
            onClicked: {
              if (root.mode === "search") root.switchMode("day")
              else root.beginEntry()
            }
          }
        }
        ColumnLayout {
          visible: root.composing
          Layout.fillWidth: true
          Label {
            Layout.fillWidth: true
            color: root.accent
            text: root.parsed ? root.parsed.day + "   " + (root.parsed.repeat ? "󰑖 " : "") + Agenda.editText(root.parsed) : tr.t("invalid")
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
            spacing: Style.space(12)
            OpticalGlyph {
              anchors.horizontalCenter: parent.horizontalCenter
              width: Style.space(30)
              height: width
              paintedSize: Style.space(25)
              fontSize: root.fonts.display
              text: root.mode === "search" ? "󰍉" : root.completed ? "󰱄" : "󱨰"
              color: root.softAccent
              opacity: 0.76
            }
            Label {
              anchors.horizontalCenter: parent.horizontalCenter
              opacity: 0.75
              text: tr.t(root.mode === "search" ? "missing" : root.completed ? "finished" : "empty")
            }
          }
          delegate: Rectangle {
            id: line
            required property var modelData
            readonly property var entry: modelData.item
            readonly property color tint: Agenda.eventColor(entry,root.prefs,root.accent)
            readonly property bool highlighted: rowHover.hovered || (root.keyboardList && ListView.isCurrentItem)
            HoverHandler { id: rowHover }
            width: list.width
            height: Style.space(root.mode === "day" ? root.prefs.compact ? 32 : 42 : 50)
            radius: Style.cornerRadius
            color: rowHover.hovered ? Qt.alpha(root.ink,0.05) : "transparent"
            Behavior on color { ColorAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
            RowLayout {
              anchors.fill: parent
              spacing: Style.space(6)
              Chip {
                icon: line.entry.external ? "󰏌" : line.entry.done ? "󰗡" : "󰝦"
                description: tr.t(line.entry.external ? "readOnly" : line.entry.done ? "reopen" : "complete")
                enabled: !line.entry.external
                chosen: line.entry.done
                onClicked: root.modify(line.modelData.index, false,line.entry)
              }
              Rectangle {
                implicitWidth: Style.space(3)
                implicitHeight: Style.space(19)
                color: line.tint
              }
              Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: Style.space(4)
                Column {
                  width: parent.width
                  anchors.verticalCenter: parent.verticalCenter
                  Label {
                    visible: root.mode !== "day"
                    text: new Date(line.entry.day + "T12:00:00").toLocaleDateString(root.locale, "ddd d MMM yyyy")
                    font.pixelSize: root.fonts.bodySmall
                    opacity: 0.7
                  }
                  RowLayout {
                    width: parent.width
                    spacing: Style.space(10)
                    Item {
                      Layout.preferredWidth: root.timeWidth
                      implicitHeight: Style.space(19)
                      Rectangle {
                        visible: !line.entry.time
                        width: Math.min(parent.width,timeLabel.implicitWidth + Style.space(10))
                        height: parent.height
                        radius: Style.cornerRadius
                        color: Qt.alpha(line.tint,0.16)
                      }
                      Label {
                        id: timeLabel
                        anchors.verticalCenter: parent.verticalCenter
                        x: line.entry.time ? 0 : Style.space(5)
                        width: parent.width-x
                        font.pixelSize: root.fonts.bodySmall
                        color: line.entry.time ? root.softAccent : root.ink
                        text: line.entry.time ? line.entry.time + (line.entry.end ? "–"+line.entry.end : "") : tr.t("allDay")
                      }
                    }
                    Label {
                      Layout.fillWidth: true
                      text: (line.entry.pin ? "󰐃 " : "") + (line.entry.repeat ? "󰑖 " : "") + (line.entry.priority === "high" ? "! " : "") + line.entry.title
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
                  hoverEnabled: true
                  Loader {
                    anchors.fill: parent
                    active: parent.containsMouse && !parent.pressed
                    sourceComponent: PanelToolTip {
                      visible: true
                      width: Math.min(implicitWidth,Style.space(310))
                      text: Model.safeLabel([line.entry.title,line.entry.location,line.entry.notes].filter(Boolean).join("\n"))
                    }
                  }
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
                opacity: line.highlighted || chosen ? 1 : 0
                enabled: line.highlighted || chosen
                icon: chosen ? "" : "󰅖"
                label: chosen ? tr.t("delete") : ""
                description: tr.t("delete")
                onClicked: root.modify(line.modelData.index, true,line.entry)
              }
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
            font.pixelSize: root.fonts.bodySmall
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
