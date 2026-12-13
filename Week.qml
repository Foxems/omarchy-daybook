import QtQuick
import qs.Commons
import "Agenda.js" as Agenda

Column {
  id: root
  required property var planner
  readonly property int gutter: Style.space(28)
  readonly property real unit: (width-gutter)/7
  readonly property int hour: Style.space(36)
  readonly property string monday: Agenda.shift(planner.selected,-((planner.date.getDay()-planner.weekStart+7)%7))
  component Caption: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    color: root.planner.ink
    elide: Text.ElideRight
    horizontalAlignment: Text.AlignHCenter
  }
  Row {
    id: heading
    Item { width: root.gutter; height: Style.space(42) }
    Repeater {
      model: 7
      delegate: Caption {
        required property int index
        readonly property string key: Agenda.shift(root.monday,index)
        width: root.unit
        height: Style.space(42)
        color: key === root.planner.selected ? root.planner.accent : root.planner.ink
        font.bold: key === root.planner.selected
        text: new Date(key+"T12:00:00").toLocaleDateString(root.planner.locale,"ddd\nd") +
          ((root.planner.marks[key] || []).some(i=>!i.time) ? " •" : "")
        MouseArea { anchors.fill: parent; onClicked: root.planner.selectDay(parent.key) }
      }
    }
  }
  Flickable {
    width: parent.width
    height: parent.height-heading.height
    clip: true
    contentHeight: root.hour*24
    Component.onCompleted: contentY = root.hour*8
    boundsBehavior: Flickable.StopAtBounds
    Repeater {
      model: 24
      delegate: Rectangle {
        required property int index
        width: root.width
        height: 1
        y: root.hour*index
        color: root.planner.wash
        Caption { width: root.gutter; text: I18n.formatNumber(parent.index) }
      }
    }
    Row {
      Item { width: root.gutter; height: 1 }
      Repeater {
        model: 7
        delegate: Rectangle {
          id: column
          required property int index
          readonly property string key: Agenda.shift(root.monday,index)
          width: root.unit
          height: 24*root.hour
          color: root.planner.selected === key ? root.planner.wash : "transparent"
          MouseArea { anchors.fill: parent; onClicked: root.planner.selectDay(column.key) }
          Repeater {
            model: (root.planner.marks[column.key] || []).filter(i => !!i.time)
            delegate: Rectangle {
              required property var modelData
              function minutes(t) { return Number(t.slice(0,2))*60 + Number(t.slice(3)) }
              y: minutes(modelData.time)*root.hour/60
              height: Math.max(Style.space(18),modelData.end ? (minutes(modelData.end)-minutes(modelData.time))*root.hour/60 : root.hour)
              width: column.width-1
              color: Qt.alpha(Agenda.categoryColor(modelData.category,root.planner.prefs,root.planner.accent),0.35)
              clip: true
              Column {
                width: parent.width
                Caption { width: parent.width; text: modelData.time }
                Caption { width: parent.width; text: modelData.title; font.strikeout: modelData.done }
              }
              MouseArea {
                anchors.fill: parent
                onClicked: root.planner.selectDay(column.key)
                hoverEnabled: true
                onEntered: root.planner.hovered = column.key
                onExited: root.planner.hovered = ""
              }
            }
          }
        }
      }
    }
  }
}
