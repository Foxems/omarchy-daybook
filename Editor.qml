pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Agenda.js" as Agenda

FocusScope {
  id: form
  required property var planner
  readonly property var seed: planner.draft || {}
  readonly property bool existing: !!planner.source
  readonly property bool series: existing && !!planner.source.repeat
  readonly property bool one: series && !planner.future
  readonly property var prefs: planner.prefs
  readonly property var swatches: ["#75aaff","#69c893","#bd9bf3","#e5bc5e","#ff6969","#f2995b"]
  readonly property var tags: [...new Set(["work","personal","health","finance","important","projects",
    ...Object.keys(prefs.colors || {}), ...planner.categories.filter(Boolean)])]
  property string kind: seed.end ? "range" : seed.time ? "at" : "allDay"
  property string category: seed.category || ""
  property string tint: seed.color || ""
  property string priority: seed.priority || "normal"
  property string rule: seed.repeat || ""
  property int alert: seed.remind !== undefined ? seed.remind : existing ? -1 : (prefs.reminder ?? -1)
  property bool pin: !!seed.pin
  property string errorKey: ""
  readonly property string start: Agenda.clock(startField.text)
  readonly property string end: Agenda.clock(endField.text)
  readonly property int duration: start && end ? Agenda.minutes(end)-Agenda.minutes(start) : 0
  readonly property var url: (location.text+" "+notes.text).match(/https:\/\/[^\s<>"]+/i)
  property string defaultStart
  readonly property color eventTint: tint || Agenda.categoryColor(category,prefs,planner.accent)
  readonly property int gap: Style.space(planner.stacked ? 6 : 7)
  function resume() { title.input.forceActiveFocus() }
  Commons.Translations { id: tr; directory: Qt.resolvedUrl("i18n") }
  Keys.onEscapePressed: planner.cancel()
  Connections {
    target: form.Window.window
    function onActiveFocusItemChanged() {
      const target = form.Window.window.activeFocusItem
      if (target && body.contentHeight > body.height) {
        let container = target.parent
        while (container && container !== fields) container = container.parent
        if (!container) return
        const y = target.mapToItem(fields,0,0).y
        body.contentY = Math.max(0,Math.min(y,Math.max(body.contentY,y+target.height-body.height)))
      }
    }
  }
  Component.onCompleted: {
    defaultStart = Agenda.timeAt(Math.min(22,new Date(planner.minute).getHours()+1)*60)
    title.forceActiveFocus()
    if (existing) title.selectAll()
  }
  function save() {
    if (!planner.writable) return
    const name = title.text.trim()
    if (!name) { errorKey = "needTitle"; title.forceActiveFocus(); return }
    if (kind !== "allDay" && !start) { errorKey = "badTime"; startField.forceActiveFocus(); return }
    if (kind === "range" && duration <= 0) { errorKey = "badEnd"; endField.forceActiveFocus(); return }
    const item = {title:name, day:planner.selected, time:kind === "allDay" ? "" : start,
      done:existing && !!seed.done, pin, priority, notes:notes.text.trim(), location:location.text.trim()}
    if (kind === "range") item.end = end
    if (item.time && alert >= 0) item.remind = alert
    if (tint) item.color = tint
    if (category) item.category = category
    if (rule && !one) {
      item.repeat = rule
      item.interval = rule === "weekday" ? 1 : Number(interval.text)
      if (!Number.isInteger(item.interval) || item.interval < 1 || item.interval > 365) {
        errorKey = "badInterval"
        return
      }
      if (until.text) {
        if (!Agenda.validDate(until.text) || until.text < item.day) { errorKey = "badUntil"; return }
        item.until = until.text
      }
    }
    errorKey = ""
    planner.commit(item)
  }
  function setDuration(length) {
    if (!start) { errorKey = "badTime"; return }
    const result = Agenda.timeAt(Agenda.minutes(start)+length)
    if (!result) { errorKey = "badEnd"; return }
    errorKey = ""
    endField.text = result
  }
  function setKind(value) {
    kind = value
    errorKey = ""
    if (kind === "range" && start && (!endField.text || duration <= 0)) {
      endField.text = Agenda.timeAt(Math.min(1439,Agenda.minutes(start)+60))
    }
  }
  component Caption: Text {
    color: form.planner.ink
    textFormat: Text.PlainText
    font.family: form.planner.fonts.family
    font.pixelSize: form.planner.fonts.body
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
  }
  component Field: Rectangle {
    id: box
    property alias text: field.text
    property alias input: field
    property string hint: ""
    property bool timeField: false
    function selectAll() { field.selectAll() }
    function step(delta) {
      const t = Agenda.clock(text)
      if (t) text = Agenda.timeAt(Math.max(0,Math.min(1439,Agenda.minutes(t)+delta)))
    }
    onActiveFocusChanged: if (activeFocus) field.forceActiveFocus()
    color: form.planner.wash
    radius: Style.cornerRadius
    border.color: form.planner.accent
    border.width: field.activeFocus ? 1 : 0
    implicitHeight: Style.space(32)
    TextInput {
      id: field
      anchors.fill: parent
      anchors.leftMargin: Style.space(8)
      anchors.rightMargin: Style.space(box.timeField ? 26 : 8)
      verticalAlignment: TextInput.AlignVCenter
      color: form.planner.ink
      selectionColor: form.planner.accent
      selectedTextColor: Commons.Color.background
      clip: true
      font.family: form.planner.fonts.family
      font.pixelSize: form.planner.fonts.body
      selectByMouse: true
      activeFocusOnTab: true
      Accessible.name: box.hint
      onAccepted: form.save()
      onTextEdited: form.errorKey = ""
      onActiveFocusChanged: {
        if (activeFocus && box.timeField) selectAll()
        if (!activeFocus && box.timeField && Agenda.clock(text)) text = Agenda.clock(text)
      }
      Keys.onUpPressed: event => { if (box.timeField) box.step(5); else event.accepted = false }
      Keys.onDownPressed: event => { if (box.timeField) box.step(-5); else event.accepted = false }
      Caption {
        anchors.fill: parent
        text: box.hint
        opacity: 0.6
        visible: !field.text && !field.preeditText
      }
    }
    Column {
      anchors.right: parent.right
      visible: box.timeField
      Repeater {
        model: box.timeField ? [5,-5] : []
        delegate: MouseArea {
          id: adjust
          required property int modelData
          width: Style.space(25)
          height: box.height/2
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: { box.step(modelData); form.errorKey = "" }
          OpticalGlyph {
            anchors.fill: parent
            text: adjust.modelData > 0 ? "󰅃" : "󰅀"
            paintedSize: Style.space(10)
            color: adjust.containsMouse ? form.planner.accent : form.planner.ink
          }
          PanelToolTip { visible: adjust.containsMouse; text: (adjust.modelData > 0 ? "+" : "−")+tr.t("minutes").arg(I18n.formatNumber(5)) }
        }
      }
    }
  }
  component Action: DayButton { keyboard: true }
  component Choice: Picker {
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    Layout.minimumWidth: 0
  }
  ColumnLayout {
    anchors.fill: parent
    spacing: form.gap
    RowLayout {
      Layout.fillWidth: true
      Caption {
        Layout.fillWidth: true
        font.pixelSize: form.planner.fonts.heading
        font.bold: true
        text: tr.t(form.existing ? "edit" : "add")
      }
      Action { icon: form.pin ? "󰐃" : "󰤱"; description: tr.t("pin"); chosen: form.pin; onClicked: form.pin = !form.pin }
      Action {
        visible: form.existing
        icon: "󰆏"
        description: tr.t("copy")
        onClicked: {
          form.planner.source = null
          form.planner.future = false
          form.rule = ""
          title.forceActiveFocus()
          title.selectAll()
        }
      }
      Action { icon: "󰅖"; description: tr.t("close"); onClicked: form.planner.cancel() }
    }
    Field {
      id: title
      Layout.fillWidth: true
      implicitHeight: Style.space(38)
      hint: tr.t("title")
      input.objectName: "eventTitle"
      input.font.pixelSize: form.planner.fonts.title
      input.maximumLength: 180
      text: form.seed.title || ""
    }
    Flickable {
      id: body
      objectName: "editorScroll"
      Layout.fillWidth: true
      Layout.fillHeight: true
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      contentHeight: fields.implicitHeight
      Rectangle {
        parent: body
        anchors.right: parent.right
        visible: body.contentHeight > body.height
        width: Style.space(3)
        y: body.visibleArea.yPosition*body.height
        height: body.visibleArea.heightRatio*body.height
        color: Qt.alpha(form.planner.ink,0.35)
      }
      ColumnLayout {
        id: fields
        width: body.width - (body.contentHeight > body.height ? Style.space(8) : 0)
        spacing: form.gap
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(3)
          OpticalGlyph { text: "󰸘"; color: form.planner.accent; implicitWidth: Style.space(22); implicitHeight: width; paintedSize: Style.space(15) }
          Caption {
            Layout.fillWidth: true
            text: form.planner.date.toLocaleDateString(form.planner.locale,"ddd d MMM yyyy")
            font.bold: true
            PanelToolTip { visible: dateHover.hovered; text: tr.t("pickDay") }
            HoverHandler { id: dateHover }
          }
          Action { icon: I18n.rightToLeft ? "󰅂" : "󰅁"; description: tr.t("previousDay"); onClicked: form.planner.step(-1,0) }
          Action { label: tr.t("today"); onClicked: form.planner.selectDay(form.planner.todayKey) }
          Action { icon: I18n.rightToLeft ? "󰅁" : "󰅂"; description: tr.t("nextDay"); onClicked: form.planner.step(1,0) }
        }
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(3)
          Repeater {
            model: ["allDay","at","range"]
            delegate: Action {
              required property string modelData
              objectName: "kind-"+modelData
              Layout.fillWidth: true
              Layout.preferredWidth: 1
              label: tr.t(modelData)
              chosen: form.kind === modelData
              border.color: chosen ? form.planner.accent : form.planner.wash
              border.width: 1
              onClicked: form.setKind(modelData)
            }
          }
        }
        RowLayout {
          visible: form.kind !== "allDay"
          Layout.fillWidth: true
          Caption { text: tr.t(form.kind === "range" ? "from" : "at") }
          Field {
            id: startField
            Layout.preferredWidth: Style.space(87)
            hint: "HH:mm"
            input.maximumLength: 5
            input.objectName: "startTime"
            timeField: true
            text: form.seed.time || form.defaultStart
          }
          Caption { visible: form.kind === "range"; text: tr.t("to") }
          Field {
            id: endField
            visible: form.kind === "range"
            Layout.preferredWidth: Style.space(87)
            hint: "HH:mm"
            input.maximumLength: 5
            input.objectName: "endTime"
            timeField: true
            text: form.seed.end || ""
          }
          Caption {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            opacity: 0.8
            text: form.kind === "range" && form.duration > 0 ? tr.t("minutes").arg(I18n.formatNumber(form.duration)) : tr.t("timeHint")
          }
        }
        RowLayout {
          visible: form.kind === "range"
          spacing: Style.space(2)
          Caption { Layout.fillWidth: true; text: tr.t("duration"); opacity: 0.8 }
          Repeater {
            model: [15,30,45,60,90]
            delegate: Action {
              required property int modelData
              objectName: "duration-"+modelData
              label: I18n.formatNumber(modelData)+"m"
              chosen: form.duration === modelData
              enabled: !!form.start && Agenda.minutes(form.start)+modelData < 1440
              onClicked: form.setDuration(modelData)
            }
          }
        }
        RowLayout {
          Layout.fillWidth: true
          Caption { text: tr.t("color"); Layout.fillWidth: true }
          Repeater {
            model: [""].concat(form.swatches)
            delegate: Item {
              id: swatch
              required property string modelData
              objectName: "tint-"+modelData
              implicitHeight: Style.space(28)
              implicitWidth: implicitHeight
              activeFocusOnTab: true
              Keys.onSpacePressed: form.tint = modelData
              Rectangle {
                anchors.centerIn: parent
                width: Style.space(24)
                height: width
                radius: width/2
                border.width: form.tint === parent.modelData || shade.containsMouse || parent.activeFocus ? 1 : 0
                border.color: form.planner.ink
                color: "transparent"
              }
              Rectangle {
                anchors.centerIn: parent
                width: Style.space(16)
                height: width
                radius: width/2
                color: parent.modelData || Agenda.categoryColor(form.category,form.prefs,form.planner.accent)
                OpticalGlyph { anchors.fill: parent; text: "󰓼"; visible: !swatch.modelData; paintedSize: Style.space(10); color: Commons.Color.background }
              }
              MouseArea { id: shade; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: form.tint = parent.modelData }
              PanelToolTip { visible: shade.containsMouse; text: swatch.modelData || tr.t("autoColor") }
            }
          }
        }
        RowLayout {
          Layout.fillWidth: true
          Choice {
            label: tr.t("category")
            selected: form.category
            options: [{value:"",label:tr.t("category")}].concat(form.tags.map(t=>({value:t,label:"#"+t})))
            onPicked: choice => form.category = choice
          }
          Choice {
            objectName: "eventPriority"
            label: tr.t("priority")
            selected: form.priority
            options: ["low","normal","high"].map(t=>({value:t,label:tr.t(t)}))
            onPicked: choice => form.priority = choice
          }
        }
        RowLayout {
          Layout.fillWidth: true
          visible: form.series
          Action { label: tr.t("single"); chosen: !form.planner.future; onClicked: form.planner.future = false }
          Action { label: tr.t("future"); chosen: form.planner.future; onClicked: form.planner.future = true }
          Action {
            visible: form.planner.future
            label: tr.t(form.planner.deleting === "series" ? "delete" : "stop")
            onClicked: form.planner.endSeries()
          }
        }
        RowLayout {
          Layout.fillWidth: true
          OpticalGlyph { text: "󰑖"; color: form.planner.ink; implicitWidth: Style.space(20); implicitHeight: width; paintedSize: Style.space(15) }
          Choice {
            label: tr.t("repeat")
            selected: form.one ? "" : form.rule
            enabled: !form.one
            options: ["","day","weekday","week","month","year"].map((v,i)=>({value:v,label:tr.t(["once","daily","weekday","weekly","monthly","yearly"][i])}))
            onPicked: choice => form.rule = choice
          }
          Action {
            objectName: "reminderBell"
            icon: "󰂜"
            description: tr.t("alarm")
            chosen: form.kind !== "allDay" && form.alert >= 0
            onClicked: reminder.toggle()
          }
          Choice {
            id: reminder
            objectName: "eventAlert"
            label: tr.t("alarm")
            selected: form.kind === "allDay" ? "-1" : String(form.alert)
            options: [...new Set([-1,0,5,10,15,30,60,1440,4320,form.alert])].map(v=>({
              value:String(v), label:v < 0 ? tr.t("noAlert") : v === 0 ? tr.t("atStart")
                : v === 1440 ? tr.t("oneDayBefore") : v === 4320 ? tr.t("threeDaysBefore")
                : tr.t("beforeTime").arg(I18n.formatNumber(v))
            }))
            onPicked: choice => {
              form.alert = Number(choice)
              if (form.kind === "allDay" && form.alert >= 0) {
                form.setKind("at")
                startField.text = ""
                form.errorKey = "reminderTime"
                Qt.callLater(() => startField.input.forceActiveFocus())
              }
            }
          }
        }
        RowLayout {
          Layout.fillWidth: true
          visible: !!form.rule && !form.one
          Caption { text: tr.t("every"); visible: interval.visible }
          Field { id: interval; visible: form.rule !== "weekday"; Layout.preferredWidth: Style.space(48); input.maximumLength: 3; text: String(form.seed.interval || 1) }
          Caption { text: tr.t("until") }
          Field { id: until; Layout.fillWidth: true; hint: "YYYY-MM-DD"; input.maximumLength: 10; text: form.seed.until || "" }
        }
        RowLayout {
          Layout.fillWidth: true
          Field { id: location; Layout.fillWidth: true; hint: tr.t("location"); input.maximumLength: 200; text: form.seed.location || "" }
          Action { visible: !!form.url; icon: "󰏌"; description: tr.t("open"); onClicked: if (form.url) Qt.openUrlExternally(form.url[0]) }
        }
        Field { id: notes; Layout.fillWidth: true; hint: tr.t("notes"); input.maximumLength: 500; text: form.seed.notes || "" }
      }
    }
    Caption {
      Layout.fillWidth: true
      visible: !!form.errorKey || form.planner.invalid || !!form.planner.repository.status
      color: Commons.Color.urgent
      wrapMode: Text.Wrap
      text: tr.t(form.errorKey || form.planner.repository.status || "invalid")
    }
    RowLayout {
      Layout.fillWidth: true
      Rectangle { implicitWidth: Style.space(9); implicitHeight: implicitWidth; radius: width/2; color: form.eventTint }
      Caption {
        Layout.fillWidth: true
        opacity: 0.85
        text: form.kind === "allDay" ? tr.t("allDay") : form.start + (form.kind === "range" ? " – "+form.end : "")
      }
      Action { label: tr.t("cancel"); onClicked: form.planner.cancel() }
      Action {
        objectName: "saveEvent"
        primary: true
        label: tr.t("save")
        Layout.preferredWidth: Style.space(90)
        enabled: form.planner.writable
        onClicked: form.save()
      }
    }
  }
}
