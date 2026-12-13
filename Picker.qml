import QtQuick
import qs.Ui
import qs.Commons

Dropdown {
  id: picker
  property string selected: ""
  signal picked(string choice)
  showLabel: false
  rowHeight: Style.space(30)
  popupRowHeight: Style.space(30)
  value: selected
  Accessible.name: label
  onChanged: choice => {
    picked(choice)
    // The shell dropdown assigns value internally. Keep the owner's binding
    // even if an asynchronous preference write fails or gets rolled back.
    value = Qt.binding(() => picker.selected)
  }
}
