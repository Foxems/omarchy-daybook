pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Rectangle {
  id: chip
  property alias label: caption.text
  property string icon: ""
  property string description: label
  property bool chosen: false
  property bool primary: false
  property bool keyboard: false
  signal clicked()
  readonly property bool hot: hover.containsMouse || activeFocus
  readonly property var popupColors: Commons.Color.popups
  readonly property var fonts: Style.font
  readonly property color ink: popupColors.text
  readonly property color accent: Commons.Color.accent
  Accessible.role: Accessible.Button
  Accessible.name: description
  Accessible.onPressAction: if (enabled) clicked()
  activeFocusOnTab: keyboard
  Keys.onReturnPressed: clicked()
  Keys.onSpacePressed: clicked()
  implicitHeight: Style.space(30)
  implicitWidth: icon ? implicitHeight : caption.implicitWidth + Style.space(18)
  radius: Style.cornerRadius
  color: primary ? accent : chosen ? Qt.alpha(accent,0.18) : hot ? Qt.alpha(ink,0.09) : "transparent"
  border.color: primary ? ink : accent
  border.width: activeFocus || (primary && hot) ? 1 : 0
  opacity: enabled ? 1 : 0.45
  Behavior on color { ColorAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }
  Text {
    id: caption
    anchors.centerIn: parent
    textFormat: Text.PlainText
    visible: !chip.icon
    font.family: chip.fonts.family
    font.pixelSize: chip.fonts.body
    font.bold: chip.chosen || chip.primary
    color: chip.primary ? Commons.Color.background : chip.chosen || chip.hot ? chip.accent : chip.ink
  }
  Loader {
    anchors.fill: parent
    active: !!chip.icon
    sourceComponent: OpticalGlyph {
      text: chip.icon
      fontSize: chip.fonts.iconLarge
      paintedSize: Style.space(chip.icon === "󰅖" ? 11 : 15)
      opacity: chip.icon === "󰅖" && !chip.hot ? 0.65 : 1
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
  Loader {
    active: hover.containsMouse && !!chip.description && (!!chip.icon || chip.description !== chip.label)
    anchors.fill: parent
    sourceComponent: PanelToolTip { visible: true; text: chip.description; width: Math.min(implicitWidth,Style.space(310)) }
  }
}
