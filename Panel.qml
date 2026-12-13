pragma ComponentBehavior: Bound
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
    if (hostWidget) hostWidget.settings = entry
    if (hostWidget && hostWidget.barApi && hostWidget.barApi.shell)
      hostWidget.barApi.shell.updateEntryInline(moduleName, entry)
  }

  function open() {
    if (hostWidget) hostWidget.repository.start()
    const planner = panel.loadedContent as Planner
    if (planner && !planner.composing) planner.reset()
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
        if (root.hostWidget.barApi) root.hostWidget.barApi.switchPanelFrom(root.hostWidget, direction)
      }
    }
  }
}
