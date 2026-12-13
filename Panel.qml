import QtQuick
import qs.Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "foxems.daybook"
  manageIpc: false
  property var anchorItem: null
  property var hostWidget: null
  readonly property date today: hostWidget ? hostWidget.displayDate : new Date()
  readonly property int weekStart: Model.normalizedWeekStart(setting("weekStartDay", null),
    Qt.locale(I18n.formatLocale).firstDayOfWeek)

  function toggleWeekStart() {
    const entry = Object.assign({}, settings, {
      id: moduleName, weekStartDay: Model.weekStartSettingName(Model.toggledWeekStart(weekStart))
    })
    settings = entry
    if (hostWidget) hostWidget.settings = entry
    if (bar && bar.shell) bar.shell.updateEntryInline(moduleName, entry)
  }

  function open() {
    if (hostWidget) hostWidget.repository.start()
    if (panel.loadedContent && !panel.loadedContent.composing) panel.loadedContent.reset()
    controller.show()
  }
  function toggle() { opened ? close() : open() }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.hostWidget || root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(854))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)
    content: Planner {
      anchors.fill: parent
      repository: root.hostWidget.repository
      summary: root.hostWidget.summary
      minute: root.hostWidget.minute
      todayKey: Model.keyForDate(root.today)
      weekStart: root.weekStart
      onChangeStart: root.toggleWeekStart()
      onCloseRequested: root.close()
      onTabRequested: direction => {
        if (root.bar) root.bar.switchPanelFrom(root.hostWidget, direction)
      }
    }
  }
}
