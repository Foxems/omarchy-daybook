pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Agenda.js" as Agenda
import "Model.js" as Model

Column {
  id: root
  required property var planner
  readonly property int gutter: Style.space(39)
  readonly property real unit: (width-gutter)/7
  readonly property int hour: Style.space(42)
  readonly property int tagHeight: Style.space(20)
  readonly property string firstDay: Agenda.shift(planner.selected,-((planner.date.getDay()-planner.weekStart+7)%7))
  readonly property var days: Array.from({length:7},(_,i)=>{
    const key = Agenda.shift(firstDay,i)
    const events = planner.marks[key] || []
    return {key, all:events.filter(e=>!e.time), slots:Agenda.lanes(events,Math.ceil(60*tagHeight/hour))}
  })
  readonly property int rows: Math.min(2,Math.max(...days.map(day=>day.all.length)))
  Commons.Translations { id: tr; directory: Qt.resolvedUrl("i18n") }
  component Caption: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    color: root.planner.ink
    elide: Text.ElideRight
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
  }
  component Hit: MouseArea {
    id: hit
    required property string dayKey
    property string detail: ""
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.planner.selectDay(dayKey)
    onEntered: root.planner.hovered = dayKey
    onExited: if (root.planner.hovered === dayKey) root.planner.hovered = ""
    Loader {
      active: hit.containsMouse && !!hit.detail
      anchors.fill: parent
      sourceComponent: PanelToolTip {
        visible: true
        text: Model.safeLabel(hit.detail)
        width: Math.min(implicitWidth,Style.space(290))
      }
    }
  }
  Row {
    id: heading
    Item {
      width: root.gutter
      height: Style.space(42) + root.rows*root.tagHeight
      OpticalGlyph {
        visible: !!root.rows
        anchors.bottom: parent.bottom
        width: root.gutter
        height: root.rows*root.tagHeight
        text: "󱨰"
        paintedSize: Style.space(14)
        color: root.planner.ink
        opacity: 0.75
        HoverHandler { id: hover }
        PanelToolTip { visible: hover.hovered; text: tr.t("allDay") }
      }
    }
    Repeater {
      model: root.days
      delegate: Column {
        id: header
        required property var modelData
        width: root.unit
        Caption {
          width: parent.width
          height: Style.space(42)
          color: header.modelData.key === root.planner.selected ? root.planner.accent : root.planner.ink
          font.bold: header.modelData.key === root.planner.selected
          text: new Date(header.modelData.key+"T12:00:00").toLocaleDateString(root.planner.locale,"ddd\nd")
          Hit { dayKey: header.modelData.key }
        }
        Repeater {
          model: header.modelData.all.slice(0,2)
          delegate: Item {
            id: banner
            required property var modelData
            required property int index
            readonly property color tint: Agenda.eventColor(modelData,root.planner.prefs,root.planner.accent)
            readonly property bool more: index === 1 && header.modelData.all.length > 2
            objectName: "allDay-"+modelData.id
            width: root.unit
            height: root.tagHeight
            Rectangle {
              anchors.fill: parent
              anchors.margins: 1
              color: Qt.alpha(banner.tint, dayHit.containsMouse ? 0.46 : 0.23)
              Rectangle { width: Style.space(3); height: parent.height; color: banner.tint }
              Caption {
                anchors.fill: parent
                anchors.leftMargin: Style.space(4)
                font.bold: true
                text: banner.more ? "+"+I18n.formatNumber(header.modelData.all.length-1) : banner.modelData.title
                font.strikeout: !banner.more && banner.modelData.done
              }
              Hit {
                id: dayHit
                dayKey: header.modelData.key
                detail: banner.more ? header.modelData.all.slice(1,6).map(v=>v.title).join("\n") : banner.modelData.title
              }
            }
          }
        }
      }
    }
  }
  Flickable {
    width: parent.width
    height: parent.height-heading.height
    clip: true
    contentHeight: root.hour*24 + root.tagHeight
    Component.onCompleted: {
      const first = root.days.filter(day=>day.slots.length).map(day=>day.slots[0].start)
      contentY = root.hour * (first.length ? Math.max(0,Math.min(24-height/root.hour,Math.floor(Math.min(...first)/60)-1)) : 8)
    }
    boundsBehavior: Flickable.StopAtBounds
    Repeater {
      model: 24
      delegate: Rectangle {
        required property int index
        width: root.width
        height: 1
        y: root.hour*index
        color: root.planner.wash
        Caption { width: root.gutter; opacity: 0.7; text: Agenda.timeAt(parent.index*60) }
      }
    }
    Row {
      Item { width: root.gutter; height: 1 }
      Repeater {
        model: root.days
        delegate: Rectangle {
          id: column
          required property var modelData
          readonly property string key: modelData.key
          width: root.unit
          height: 24*root.hour+root.tagHeight
          color: root.planner.selected === key ? Qt.alpha(root.planner.accent,0.07) : "transparent"
          Rectangle { width: 1; height: parent.height; color: root.planner.wash }
          Hit { dayKey: column.key }
          Repeater {
            model: column.modelData.slots
            delegate: Rectangle {
              id: block
              required property var modelData
              readonly property var event: modelData.item
              readonly property color tint: Agenda.eventColor(event,root.planner.prefs,root.planner.accent)
              readonly property real laneWidth: column.width/modelData.count
              x: laneWidth*(I18n.rightToLeft ? modelData.count-1-modelData.lane : modelData.lane)
              y: modelData.start*root.hour/60
              height: (modelData.end-modelData.start)*root.hour/60-1
              width: Math.max(1,laneWidth-1)
              color: Qt.alpha(tint, eventHit.containsMouse ? 0.45 : event.end ? 0.26 : 0.13)
              opacity: event.done ? 0.6 : 1
              clip: true
              Rectangle {
                width: block.event.end ? Style.space(3) : parent.width
                height: block.event.end ? parent.height : Style.space(2)
                color: block.tint
              }
              Column {
                anchors.centerIn: parent
                width: Math.max(0,parent.width-Style.space(5))
                Caption { width: parent.width; text: block.event.time; visible: block.width >= Style.space(38) && block.height >= Style.space(34) }
                Caption {
                  width: parent.width
                  text: block.width < Style.space(38) ? Array.from(block.event.title)[0].toUpperCase() : block.event.title
                  font.bold: block.width < Style.space(38)
                  font.strikeout: block.event.done
                }
              }
              Hit {
                id: eventHit
                dayKey: column.key
                detail: block.event.time + (block.event.end ? " – "+block.event.end : "") + "   " + block.event.title
              }
            }
          }
        }
      }
    }
  }
}
