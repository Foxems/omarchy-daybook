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
  readonly property int bannerHeight: Style.space(34)
  readonly property int headerHeight: Style.space(46)
  readonly property date now: new Date(planner.minute)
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
      height: root.headerHeight + root.rows*root.bannerHeight
      OpticalGlyph {
        visible: !!root.rows
        anchors.bottom: parent.bottom
        width: root.gutter
        height: root.rows*root.bannerHeight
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
        readonly property bool selected: modelData.key === root.planner.selected
        Rectangle {
          width: parent.width
          height: root.headerHeight
          color: header.selected ? Qt.alpha(root.planner.accent,0.16) : "transparent"
          Behavior on color { ColorAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
          Rectangle {
            visible: header.modelData.key === root.planner.todayKey
            anchors.bottom: parent.bottom
            width: parent.width
            height: Style.space(2)
            color: root.planner.accent
          }
          Column {
            anchors.centerIn: parent
            spacing: Style.space(2)
            width: parent.width
            Caption {
              width: parent.width
              opacity: 0.75
              text: new Date(header.modelData.key+"T12:00:00").toLocaleDateString(root.planner.locale,"ddd")
            }
            Caption {
              width: parent.width
              font.pixelSize: Style.font.subtitle
              font.bold: header.selected || header.modelData.key === root.planner.todayKey
              color: font.bold ? root.planner.softAccent : root.planner.ink
              text: new Date(header.modelData.key+"T12:00:00").toLocaleDateString(root.planner.locale,"d")
            }
          }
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
            height: root.bannerHeight
            Rectangle {
              anchors.fill: parent
              anchors.topMargin: 1
              color: Qt.alpha(banner.tint, dayHit.containsMouse ? 0.46 : 0.23)
              Rectangle { width: Style.space(2); height: parent.height; color: banner.tint }
              Caption {
                anchors.fill: parent
                anchors.leftMargin: Style.space(5)
                anchors.rightMargin: Style.space(3)
                wrapMode: Text.WordWrap
                maximumLineCount: 2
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
        color: Qt.alpha(root.planner.ink,0.095)
        Caption { y: Style.space(4); width: root.gutter; opacity: 0.65; text: Agenda.timeAt(parent.index*60) }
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
          readonly property bool today: root.planner.todayKey === key
          color: Qt.alpha(root.planner.accent,(today ? 0.05 : 0) + (root.planner.selected === key ? 0.055 : 0))
          Rectangle { width: 1; height: parent.height; color: Qt.alpha(root.planner.ink,0.05) }
          // Keep the banners pinned; share the day behind timed appointments.
          Row {
            anchors.fill: parent
            Repeater {
              model: column.modelData.all.slice(0,2)
              delegate: Rectangle {
                required property var modelData
                readonly property color tint: Agenda.eventColor(modelData,root.planner.prefs,root.planner.accent)
                objectName: "dayBand-"+modelData.id
                width: column.width/Math.min(2,column.modelData.all.length)
                height: root.hour*24
                color: Qt.alpha(tint,0.15)
                opacity: modelData.done ? 0.45 : 1
                Rectangle {
                  width: Style.space(2)
                  height: parent.height
                  color: parent.tint
                  opacity: 0.72
                }
              }
            }
          }
          Hit { dayKey: column.key }
          Repeater {
            model: column.modelData.slots
            delegate: Rectangle {
              id: block
              required property var modelData
              readonly property var event: modelData.item
              readonly property color tint: Agenda.eventColor(event,root.planner.prefs,root.planner.accent)
              readonly property real laneWidth: column.width/modelData.count
              readonly property bool verticalTitle: width < Style.space(38) && height >= Style.space(35)
              x: laneWidth*(I18n.rightToLeft ? modelData.count-1-modelData.lane : modelData.lane) + 1
              y: modelData.start*root.hour/60
              height: (modelData.end-modelData.start)*root.hour/60-1
              width: Math.max(1,laneWidth-2)
              color: Qt.tint(Commons.Color.background,Qt.alpha(tint, eventHit.containsMouse ? 0.42 : event.end ? 0.27 : 0.18))
              opacity: event.done ? 0.6 : 1
              clip: true
              Rectangle {
                width: block.event.end ? Style.space(2) : parent.width
                height: block.event.end ? parent.height : Style.space(2)
                color: block.tint
              }
              Column {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: block.event.end ? Style.space(1) : 0
                rotation: block.verticalTitle ? -90 : 0
                width: Math.max(0,(block.verticalTitle ? block.height : block.width)-Style.space(6))
                spacing: Style.space(2)
                Caption {
                  id: slotTime
                  width: parent.width
                  text: block.event.time
                  opacity: 0.72
                  visible: block.width >= Style.space(40) && block.height >= Style.space(36)
                }
                Caption {
                  width: parent.width
                  text: block.event.title
                  wrapMode: Text.WordWrap
                  maximumLineCount: block.verticalTitle ? 1 : Math.max(1,Math.floor((block.height-Style.space(3)-(slotTime.visible ? slotTime.height+parent.spacing : 0))/slotTime.implicitHeight))
                  font.bold: true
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
          Rectangle {
            visible: column.today
            z: 1
            objectName: "now-"+column.key
            y: Math.round((root.now.getHours()+root.now.getMinutes()/60)*root.hour)
            width: parent.width
            height: Style.space(1)
            color: root.planner.accent
            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(5)
              height: width
              radius: width/2
              color: root.planner.accent
            }
          }
        }
      }
    }
  }
}
