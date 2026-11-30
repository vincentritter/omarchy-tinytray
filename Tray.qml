import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell.Services.SystemTray
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "TrayModel.js" as TrayModel

BarWidget {
  id: root
  moduleName: "vincentritter.tinytray"

  property bool expanded: false
  property bool managePopupOpen: false
  property bool dropdownOpen: false
  property bool settingsOpen: false
  property bool pendingSettingsOpen: false
  property bool trayMenuOpen: false
  property bool trayMenuFromDropdown: false
  property var activeTrayItem: null
  property var activeTrayAnchor: null
  property Item chevronAnchor: null
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property var pinnedIds: settings.pinned instanceof Array ? settings.pinned : []
  readonly property var hiddenIds: settings.hidden instanceof Array ? settings.hidden : []
  readonly property string chevronId: TrayModel.chevronIdFromSettings(settings)
  readonly property string chevronGlyph: TrayModel.chevronGlyph(chevronId)
  readonly property string chevronShape: TrayModel.chevronShape(chevronId)
  readonly property Component chevronMark: chevronShape === "dot" ? dotMark : (chevronShape === "caret" ? caretMark : null)
  readonly property color chevronColor: drawerNeedsAttention
    ? (bar ? bar.urgent : Commons.Color.urgent)
    : (bar ? bar.barForeground : Commons.Color.foreground)
  readonly property var chevronChoices: TrayModel.chevronOptions()
  readonly property bool expandOnHover: TrayModel.expandOnHoverFromSettings(settings)
  readonly property bool monochromeIcons: TrayModel.monochromeIconsFromSettings(settings)
  readonly property bool dropdownDrawer: TrayModel.dropdownDrawerFromSettings(settings)
  readonly property bool showAttention: TrayModel.showAttentionFromSettings(settings)
  readonly property var defaultExtraWidgets: TrayModel.defaultExtraWidgetIds()
  property var extraWidgetOverride: null
  readonly property var extraWidgetIds: extraWidgetOverride !== null
    ? extraWidgetOverride
    : TrayModel.extraWidgetIdsFromSettings(settings, defaultExtraWidgets)
  readonly property string omarchyPath: Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy"
  readonly property string catalogScript: String(Qt.resolvedUrl("scan-catalog.py")).replace(/^file:\/\//, "")
  readonly property string restoreScript: String(Qt.resolvedUrl("restore-hosted.py")).replace(/^file:\/\//, "")
  readonly property string shellConfigPath: (Quickshell.env("HOME") || "") + "/.config/omarchy/shell.json"
  readonly property string restoreHelperPath: (Quickshell.env("HOME") || "") + "/.config/omarchy/tinytray-restore"
  property var widgetCatalog: []
  readonly property var widgetCatalogRows: {
    var _c = widgetCatalog
    var _e = extraWidgetIds
    var layout = root.bar && root.bar.layoutConfig ? root.bar.layoutConfig : null
    return TrayModel.catalogRows(_c, _e, layout, root.moduleName)
  }
  readonly property var hostedWidgetIds: TrayModel.hostedIds(extraWidgetIds, root.bar ? root.bar.layoutConfig : null)
  readonly property var hostedPinnedIds: TrayModel.hostedIdsIn(hostedWidgetIds, pinnedIds, hiddenIds, "pinned")
  readonly property var hostedDrawerIds: TrayModel.hostedIdsIn(hostedWidgetIds, pinnedIds, hiddenIds, "drawer")
  readonly property var hostedHiddenIds: TrayModel.hostedIdsIn(hostedWidgetIds, pinnedIds, hiddenIds, "hidden")
  readonly property var pinnedItems: bucket("pinned")
  readonly property var drawerItems: bucket("drawer")
  property int hostedAttentionRevision: 0
  readonly property var hostedAttentionNames: {
    var _rev = hostedAttentionRevision
    var _cat = widgetCatalog
    var repeater = dropdownDrawer
      ? dropdownHostedRepeater
      : (trayContent.item ? trayContent.item.drawerHostedRepeater : null)
    if (!repeater) return []
    var hosts = []
    var i, item
    for (i = 0; i < repeater.count; i++) {
      item = repeater.itemAt(i)
      if (item) hosts.push(item)
    }
    return TrayModel.hostedAttentionNames(hosts, function(id) { return root.widgetTitleFor(id) })
  }
  readonly property var attentionNames: TrayModel.combinedAttentionNames(
    TrayModel.attentionNames(drawerItems, Status.NeedsAttention),
    hostedAttentionNames
  )
  readonly property bool drawerNeedsAttention: showAttention && attentionNames.length > 0
  readonly property string chevronTooltipText: TrayModel.chevronTooltip(
    TrayModel.chevronBaseTooltip(expandOnHover, dropdownDrawer),
    showAttention ? attentionNames : [])
  readonly property var allItems: bucket("all")
  readonly property var manageItems: allItems
  readonly property bool hasDrawer: allItems.length > 0 || hostedWidgetIds.length > 0
  readonly property int drawerCount: drawerItems.length + hostedDrawerIds.length
  readonly property int pinnedCount: pinnedItems.length + hostedPinnedIds.length
  readonly property string heroStatusText: TrayModel.heroMeta(drawerCount, pinnedCount)
  readonly property int trayItemExtent: Style.bar.iconSlot
  readonly property int trayItemGap: 0
  readonly property int trayJoinGap: 0
  readonly property var measuredDrawerExtent: trayContent.item ? trayContent.item.measuredDrawerExtent : null
  readonly property int drawerExtent: TrayModel.drawerExtentFromContent(
    dropdownDrawer, measuredDrawerExtent, drawerCount, trayItemExtent, trayItemGap)
  readonly property bool hostedPanelOpen: TrayModel.hostedPanelIsOpen(root.bar, root, root.trayMenuOpen)
  readonly property bool drawerAcceptsInput: !dropdownDrawer && TrayModel.drawerAcceptsInput(expanded, hostedPanelOpen)
  property real revealProgress: (!dropdownDrawer && (expanded || hostedPanelOpen)) ? 1 : 0
  readonly property real revealExtent: drawerExtent * revealProgress
  property real chevronOpenProgress: (dropdownDrawer
    ? (dropdownOpen || (trayMenuOpen && trayMenuFromDropdown))
    : (expanded || hostedPanelOpen)) ? 1 : 0
  readonly property real chevronOpenDelta: TrayModel.chevronOpenRotationDelta(
    chevronId, root.vertical, root.bar ? root.bar.position : "top", dropdownDrawer)
  readonly property real chevronRotation: (root.vertical ? 90 : 0) + chevronOpenDelta * chevronOpenProgress

  // Submenu drill-down state. QsMenuEntry.display() renders a *platform* menu,
  // which Quickshell refuses unless the shell root sets `//@ pragma
  // UseQApplication` - omarchy's shell.qml does not, so every submenu click was
  // a silent no-op ("Cannot display PlatformMenuEntry as quickshell was not
  // started in QApplication mode" in the shell log) and apps whose whole UI is
  // submenus, e.g. radiotray-ng's station list, were unusable. QsMenuEntry
  // inherits QsMenuHandle, so a child entry can feed a nested QsMenuOpener and
  // render inside this popup instead of going through the platform. Each level
  // keeps its own live opener: a child entry is owned by its parent opener's
  // model, so collapsing the stack to a single opener would destroy the very
  // entry being displayed (submenu turns up empty).
  property var submenuStack: []
  readonly property int submenuDepth: submenuStack.length
  readonly property string currentTitle: submenuDepth > 0 ? submenuStack[submenuDepth - 1].title : ""
  readonly property var currentChildren: submenuDepth > 0
    ? submenuStack[submenuDepth - 1].opener.children
    : trayMenuOpener.children

  // Changing level rebuilds the row delegates synchronously, so the next
  // row lands under a cursor that hasn't moved. Submenu clicks used to be
  // silent no-ops, which trained users to click them twice, and that second
  // click would now fire whatever entry took the spot. Ignore row clicks for
  // a beat after each level change; a deliberate follow-up click is slower.
  property bool menuLevelSettling: false

  Component {
    id: submenuOpenerComponent
    QsMenuOpener {}
  }

  Timer {
    id: menuLevelSettleTimer
    interval: 250
    onTriggered: root.menuLevelSettling = false
  }

  function settleMenuLevel() {
    menuLevelSettling = true
    menuLevelSettleTimer.restart()
  }

  function resetTrayMenu() {
    menuLevelSettling = false
    menuLevelSettleTimer.stop()
    trayMenuFromDropdown = false
    // Flickable keeps its offset across a model swap whenever the new content
    // is still tall enough to hold it, so a menu dismissed while scrolled
    // would otherwise reopen part-way down with its first entries off screen.
    trayMenuFlick.contentY = 0
    // Clear the reactive stack before tearing anything down, so no binding can
    // read a partially-destroyed opener while this runs. Then destroy deepest
    // first: an inner opener's menu entry is owned by its parent's children
    // model, so destroying a parent first would invalidate an entry a still-
    // live child opener references.
    var openers = submenuStack
    submenuStack = []
    for (var i = openers.length - 1; i >= 0; i--) openers[i].opener.destroy()
  }

  function enterSubmenu(entry, title) {
    var opener = submenuOpenerComponent.createObject(root, { menu: entry })
    if (!opener) return
    var stack = submenuStack.slice()
    stack.push({ opener: opener, title: title })
    submenuStack = stack
    settleMenuLevel()
  }

  function leaveSubmenu() {
    if (submenuStack.length === 0) return
    var stack = submenuStack.slice()
    var top = stack.pop()
    submenuStack = stack
    top.opener.destroy()
    settleMenuLevel()
  }

  function close() {
    managePopupOpen = false
    dropdownOpen = false
    trayMenuOpen = false
  }

  function openTrayMenu(item, anchorItem, mouse, fromDropdown) {
    if (!item) return
    if (!item.menu) {
      if (anchorItem && anchorItem.QsWindow && anchorItem.QsWindow.contentItem && mouse) {
        var point = anchorItem.QsWindow.contentItem.mapFromItem(anchorItem, mouse.x, mouse.y)
        item.display(anchorItem.QsWindow.window, point.x, point.y)
      }
      return
    }

    managePopupOpen = false
    dropdownOpen = false
    // Reset before switching items: trayMenuOpener.menu binds to
    // activeTrayItem.menu, so assigning a new item invalidates the old root's
    // children immediately, before any nested opener referencing them would
    // otherwise get torn down.
    resetTrayMenu()
    trayMenuFromDropdown = !!fromDropdown
    activeTrayItem = item
    activeTrayAnchor = anchorItem
    trayMenuOpen = true
  }

  function openTrayMenuFromDropdown(item, rowAnchor, mouse) {
    if (!item) return
    var barAnchor = root.chevronAnchor || root
    if (!item.menu) {
      dropdownOpen = false
      openTrayMenu(item, barAnchor, { x: barAnchor.width / 2, y: barAnchor.height / 2 }, false)
      return
    }
    openTrayMenu(item, barAnchor, mouse, true)
  }

  function returnToDropdown() {
    trayMenuOpen = false
    dropdownOpen = true
  }

  function trayIconSource(icon) {
    // Quickshell already resolves the tray icon into a ready-to-use image://
    // URL, including a "?path=" fallback search dir for apps that ship their
    // tray icon outside a standard theme (e.g. Steam's flat public/ dir). Hand
    // it straight to IconImage; guessing a theme sub-directory here only broke
    // apps whose layout didn't match the guess.
    return String(icon || "")
  }

  // Symbolic icons ship a fixed fill (often near-white) that the host is meant
  // to recolor to its foreground; detect them by the freedesktop "-symbolic"
  // name suffix so they can be tinted instead of rendered as-is.
  function iconIsSymbolic(icon) {
    var name = String(icon || "").split("?")[0]
    return name.slice(-9) === "-symbolic"
  }

  function trayTooltip(item) {
    return item.tooltipTitle || item.title || item.id || ""
  }

  function classifyItem(item) {
    var iid = String(item.id || "")
    if (hiddenIds.indexOf(iid) !== -1) return "hidden"
    if (pinnedIds.indexOf(iid) !== -1) return "pinned"
    return "drawer"
  }

  function ownedByOmarchy(item) {
    var layout = root.bar && root.bar.layoutConfig ? root.bar.layoutConfig : null
    return TrayModel.ownedByOmarchy(item, layout, extraWidgetIds)
  }

  function bucket(category) {
    var values = SystemTray.items.values
    var result = []
    for (var i = 0; i < values.length; i++) {
      var item = values[i]
      if (item.status === Status.Passive) continue
      if (ownedByOmarchy(item)) continue
      if (category === "all") {
        result.push(item)
        continue
      }
      if (classifyItem(item) === category) result.push(item)
    }
    return result
  }

  function persistTrayState(pinned, hidden, extras, extraValues) {
    if (!root.bar || !root.bar.shell || typeof root.bar.shell.updateEntryInline !== "function") return
    var id = root.moduleName || "vincentritter.tinytray"
    var values = extraValues && typeof extraValues === "object" ? extraValues : {}
    var next = {}
    for (var key in values) next[key] = values[key]
    next.pinned = pinned
    next.hidden = hidden
    next.extraWidgets = extras !== undefined ? extras : extraWidgetIds
    var entry = TrayModel.mergeSettings(root.settings, id, next)
    root.settings = entry
    root.bar.shell.updateEntryInline(id, entry)
  }

  function persistChevron(id) {
    persistTrayState(pinnedIds.slice(), hiddenIds.slice(), extraWidgetIds, { chevron: TrayModel.chevronIdFromSettings({ chevron: id }) })
  }

  function persistExpandOnHover(on) {
    persistTrayState(pinnedIds.slice(), hiddenIds.slice(), extraWidgetIds, { expandOnHover: !!on })
  }

  function persistMonochromeIcons(on) {
    persistTrayState(pinnedIds.slice(), hiddenIds.slice(), extraWidgetIds, { monochromeIcons: !!on })
  }

  function persistShowAttention(on) {
    persistTrayState(pinnedIds.slice(), hiddenIds.slice(), extraWidgetIds, { showAttention: !!on })
  }

  function persistDropdownDrawer(on) {
    var next = !!on
    hoverTimer.stop()
    if (next) expanded = false
    else dropdownOpen = false
    persistTrayState(pinnedIds.slice(), hiddenIds.slice(), extraWidgetIds, { dropdownDrawer: next })
  }

  function chevronPressed(button) {
    var action = TrayModel.chevronClickAction(button, root.expandOnHover, root.dropdownDrawer)
    if (action === "manage") {
      root.dropdownOpen = false
      root.trayMenuOpen = false
      root.managePopupOpen = !root.managePopupOpen
    } else if (action === "dropdown") {
      root.managePopupOpen = false
      root.trayMenuOpen = false
      root.dropdownOpen = !root.dropdownOpen
    } else if (action === "drawer") {
      hoverTimer.stop()
      root.expanded = !root.expanded
    }
  }

  function drawerHoverChanged(hovered) {
    var change = TrayModel.hoverTransition(hovered, root.expandOnHover, root.expanded, root.dropdownDrawer)
    if (!change) {
      hoverTimer.stop()
      return
    }
    hoverTimer.target = change.expanded
    hoverTimer.interval = change.delay
    hoverTimer.restart()
  }

  Timer {
    id: hoverTimer
    property bool target: false
    onTriggered: root.expanded = target
  }

  property var barWidgetQueue: []

  function setBarWidgetEnabled(id, enabled, placeAfter) {
    if (!id) return
    var next = barWidgetQueue.slice()
    next.push({ id: String(id), enabled: !!enabled, placeAfter: placeAfter || "" })
    barWidgetQueue = next
    root.runBarWidgetQueue()
  }

  function runBarWidgetQueue() {
    if (barWidgetCtl.running) return
    if (!barWidgetQueue.length) return
    var next = barWidgetQueue.slice()
    var job = next.shift()
    barWidgetQueue = next
    barWidgetCtl.command = TrayModel.barWidgetCommand(job.id, job.enabled, job.placeAfter)
    barWidgetCtl.running = true
  }

  function reconcileHostedBarWidgets() {
    var layout = root.bar && root.bar.layoutConfig
    var ids = extraWidgetIds
    for (var i = 0; i < ids.length; i++) {
      var id = String(ids[i] || "")
      if (!id || id === root.moduleName) continue
      if (TrayModel.layoutHasWidget(layout, id)) root.setBarWidgetEnabled(id, false)
    }
  }

  function persistExtraWidgetsIfNeeded() {
    if (root.settings && root.settings.extraWidgets !== undefined) return
    persistTrayState(pinnedIds.slice(), hiddenIds.slice(), extraWidgetIds)
  }

  function restoreHostedAfterUnload() {
    var ids = extraWidgetIds
    var cmd = [
      "bash", "-c",
      "cp \"$1\" \"$2\" && chmod +x \"$2\"; sleep 0.25; exec python3 \"$2\" \"$3\" \"$4\" \"${@:5}\"",
      "tinytray-restore",
      root.restoreScript,
      root.restoreHelperPath,
      root.shellConfigPath,
      root.moduleName
    ]
    for (var i = 0; i < ids.length; i++) cmd.push(String(ids[i]))
    Quickshell.execDetached(cmd)
  }

  function toggleExtraWidget(iid) {
    var onBar = TrayModel.layoutHasWidget(root.bar && root.bar.layoutConfig, iid)
    var plan = TrayModel.extraWidgetTogglePlan(extraWidgetIds, iid, onBar, root.moduleName)
    var extras = plan.extras
    var p = pinnedIds.slice(), h = hiddenIds.slice()
    if (!plan.adding) {
      var pi = p.indexOf(iid)
      if (pi !== -1) p.splice(pi, 1)
      var hi = h.indexOf(iid)
      if (hi !== -1) h.splice(hi, 1)
    }
    extraWidgetOverride = extras
    if (plan.adding) {
      persistTrayState(p, h, extras)
      if (plan.setBarEnabled === false) root.setBarWidgetEnabled(iid, false)
    } else {
      if (plan.setBarEnabled === true) root.setBarWidgetEnabled(iid, true, plan.placeAfter)
      persistTrayState(p, h, extras)
    }
  }

  function applyCatalog(raw) {
    try {
      var parsed = JSON.parse(raw || "[]")
      root.widgetCatalog = Array.isArray(parsed) ? parsed : []
    } catch (e) {
      root.widgetCatalog = []
    }
  }

  function rescanCatalog() {
    catalogScan.running = false
    catalogScan.running = true
  }

  function togglePin(iid) {
    var p = pinnedIds.slice(), h = hiddenIds.slice()
    var idx = p.indexOf(iid)
    if (idx !== -1) p.splice(idx, 1)
    else {
      p.push(iid)
      var hi = h.indexOf(iid)
      if (hi !== -1) h.splice(hi, 1)
    }
    persistTrayState(p, h)
  }

  function toggleHide(iid) {
    var p = pinnedIds.slice(), h = hiddenIds.slice()
    var idx = h.indexOf(iid)
    if (idx !== -1) h.splice(idx, 1)
    else {
      h.push(iid)
      var pi = p.indexOf(iid)
      if (pi !== -1) p.splice(pi, 1)
    }
    persistTrayState(p, h)
  }

  visible: pinnedItems.length > 0 || hostedPinnedIds.length > 0 || drawerCount > 0 || hasDrawer
  clip: false
  implicitWidth: root.vertical ? root.barSize : trayContent.implicitWidth
  implicitHeight: root.vertical ? trayContent.implicitHeight : root.barSize

  Process {
    id: barWidgetCtl
    onExited: function(code) {
      if (code !== 0) console.warn("tinytray bar widget toggle failed", code, barWidgetCtl.command)
      Qt.callLater(root.runBarWidgetQueue)
    }
  }

  Process {
    id: catalogScan
    command: [
      "python3",
      root.catalogScript,
      root.omarchyPath + "/shell/plugins/panels",
      (Quickshell.env("HOME") || "") + "/.config/omarchy/plugins"
    ]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyCatalog(text)
    }
    onExited: function(code) {
      if (code !== 0) console.warn("tinytray catalog scan failed", code, root.catalogScript)
    }
  }

  Component.onCompleted: {
    Quickshell.execDetached(["python3", root.restoreScript, "--install-helper"])
    root.persistExtraWidgetsIfNeeded()
    root.rescanCatalog()
    Qt.callLater(root.reconcileHostedBarWidgets)
  }
  // Omarchy will not run plugin uninstall hooks.
  Component.onDestruction: root.restoreHostedAfterUnload()
  function showSettings(open) {
    var next = open === true
    if (settingsOpen === next || pageFlip.running) return
    pendingSettingsOpen = next
    pageFlip.restart()
  }

  onManagePopupOpenChanged: {
    if (!managePopupOpen) {
      pageFlip.stop()
      cardRotation.angle = 0
      pendingSettingsOpen = false
      settingsOpen = false
      return
    }
    root.rescanCatalog()
    if (manageFlick) manageFlick.contentY = 0
  }

  SequentialAnimation {
    id: pageFlip
    NumberAnimation {
      target: cardRotation
      property: "angle"
      from: 0
      to: 90
      duration: Style.duration(130)
      easing.type: Easing.InQuad
    }
    ScriptAction {
      script: {
        root.settingsOpen = root.pendingSettingsOpen
        cardRotation.angle = -90
        if (manageFlick) manageFlick.contentY = 0
      }
    }
    NumberAnimation {
      target: cardRotation
      property: "angle"
      from: -90
      to: 0
      duration: Style.duration(170)
      easing.type: Easing.OutQuad
    }
  }

  Behavior on revealProgress {
    id: revealBehavior
    NumberAnimation {
      duration: Style.duration(TrayModel.drawerAnimationDuration(revealBehavior.targetValue > 0))
      easing.type: Easing.Bezier
      easing.bezierCurve: Style.easeOut
    }
  }

  Behavior on chevronOpenProgress {
    id: chevronBehavior
    NumberAnimation {
      duration: Style.duration(TrayModel.drawerAnimationDuration(chevronBehavior.targetValue > 0))
      easing.type: Easing.Bezier
      easing.bezierCurve: Style.easeOut
    }
  }

  Component {
    id: dotMark

    Rectangle {
      width: Style.bar.iconSize
      height: Style.bar.iconSize
      color: "transparent"

      Shape {
        id: dot
        anchors.centerIn: parent
        width: Math.round(parent.width / 2)
        height: width
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
          fillColor: root.chevronColor
          strokeColor: "transparent"
          strokeWidth: 0
          PathAngleArc { centerX: dot.width / 2; centerY: dot.height / 2; radiusX: dot.width / 2; radiusY: dot.height / 2; sweepAngle: 360 }
        }
      }
    }
  }

  Component {
    id: caretMark

    Rectangle {
      width: Style.bar.iconSize
      height: Style.bar.iconSize
      color: "transparent"

      Shape {
        id: caret
        anchors.centerIn: parent
        width: Math.round(parent.width * 0.50)
        height: Math.round(parent.height * 0.82)
        rotation: root.chevronRotation
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
          fillColor: root.chevronColor
          strokeColor: "transparent"
          strokeWidth: 0
          startX: caret.width
          startY: 0
          PathLine { x: 0; y: caret.height / 2 }
          PathLine { x: caret.width; y: caret.height }
          PathLine { x: caret.width; y: 0 }
        }
      }
    }
  }

  Loader {
    id: trayContent
    anchors.fill: parent
    sourceComponent: root.vertical ? verticalTray : horizontalTray
  }

  Component {
    id: horizontalTray

    Item {
      id: horizontalTrayRoot

      readonly property real measuredDrawerExtent: trayIcons.implicitWidth
      readonly property var drawerHostedRepeater: horizontalDrawerHostedRepeater
      readonly property int pinnedWidth: pinnedRow.implicitWidth
      readonly property int drawerBlockWidth: root.hasDrawer ? expandIcon.implicitWidth + root.drawerExtent : 0

      implicitWidth: pinnedWidth + drawerBlockWidth
      implicitHeight: root.barSize

      // Mask out the empty area the collapsed drawer reserves for its slide-in,
      // so hovering it doesn't trigger expand and clicks pass through.
      containmentMask: QtObject {
        function contains(point: point): bool {
          if (point.y < 0 || point.y > horizontalTrayRoot.height) return false
          // Drawer reveals leftward; chevron sits at the right end when collapsed
          // and slides left as it opens. The visible region starts at the chevron.
          var chevronX = root.drawerExtent - root.revealExtent
          if (point.x >= chevronX && point.x <= horizontalTrayRoot.drawerBlockWidth) return true
          // Pinned items, placed to the right of the drawer block.
          var pinnedStart = horizontalTrayRoot.drawerBlockWidth
          return point.x >= pinnedStart && point.x <= horizontalTrayRoot.implicitWidth
        }
      }

      Item {
        id: drawerArea
        x: 0
        width: horizontalTrayRoot.drawerBlockWidth
        height: root.barSize
        visible: root.hasDrawer

        HoverHandler {
          onHoveredChanged: root.drawerHoverChanged(hovered)
        }

        BarIconButton {
          id: expandIcon
          bar: root.bar
          width: implicitWidth
          height: implicitHeight
          x: root.drawerExtent - root.revealExtent
          text: root.chevronGlyph
          iconComponent: root.chevronMark
          textRotation: root.chevronRotation
          active: root.drawerNeedsAttention
          tooltipText: root.chevronTooltipText
          onPressed: function(button) { root.chevronPressed(button) }
          Component.onCompleted: root.chevronAnchor = expandIcon
          Component.onDestruction: if (root.chevronAnchor === expandIcon) root.chevronAnchor = null
        }

        Item {
          id: trayClip
          x: expandIcon.width
          anchors.verticalCenter: parent.verticalCenter
          width: root.drawerExtent
          height: root.barSize
          clip: true

          Row {
            id: trayIcons
            x: root.drawerExtent - root.revealExtent
            anchors.verticalCenter: parent.verticalCenter
            spacing: root.trayItemGap
            opacity: root.revealProgress
            layer.enabled: true

            Repeater {
              model: root.dropdownDrawer ? [] : root.drawerItems
              TrayItem { acceptInput: root.drawerAcceptsInput }
            }

            Repeater {
              id: horizontalDrawerHostedRepeater
              model: root.dropdownDrawer ? [] : root.hostedDrawerIds
              onItemAdded: root.hostedAttentionRevision += 1
              onItemRemoved: root.hostedAttentionRevision += 1
              HostedWidget { acceptInput: root.drawerAcceptsInput; reportAttention: true }
            }
          }
        }
      }

      Row {
        id: pinnedRow
        x: drawerArea.x + horizontalTrayRoot.drawerBlockWidth
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.trayItemGap
        leftPadding: (root.pinnedItems.length > 0 || root.hostedPinnedIds.length > 0) && root.hasDrawer ? root.trayJoinGap : 0
        Repeater {
          model: root.pinnedItems
          TrayItem {}
        }
        Repeater {
          model: root.hostedPinnedIds
          HostedWidget {}
        }
      }
    }
  }

  Component {
    id: verticalTray

    Item {
      id: verticalTrayRoot

      readonly property real measuredDrawerExtent: trayIcons.implicitHeight
      readonly property var drawerHostedRepeater: verticalDrawerHostedRepeater
      readonly property int pinnedHeight: pinnedCol.implicitHeight
      readonly property int drawerBlockHeight: root.hasDrawer ? expandIcon.implicitHeight + root.drawerExtent : 0

      implicitWidth: root.barSize
      implicitHeight: pinnedHeight + drawerBlockHeight

      containmentMask: QtObject {
        function contains(point: point): bool {
          if (point.x < 0 || point.x > verticalTrayRoot.width) return false
          var chevronY = root.drawerExtent - root.revealExtent
          if (point.y >= chevronY && point.y <= verticalTrayRoot.drawerBlockHeight) return true
          var pinnedStart = verticalTrayRoot.drawerBlockHeight
          return point.y >= pinnedStart && point.y <= verticalTrayRoot.implicitHeight
        }
      }

      Item {
        id: drawerArea
        y: 0
        width: root.barSize
        height: verticalTrayRoot.drawerBlockHeight
        visible: root.hasDrawer

        HoverHandler {
          onHoveredChanged: root.drawerHoverChanged(hovered)
        }

        BarIconButton {
          id: expandIcon
          bar: root.bar
          width: implicitWidth
          height: implicitHeight
          y: root.drawerExtent - root.revealExtent
          text: root.chevronGlyph
          iconComponent: root.chevronMark
          textRotation: root.chevronRotation
          active: root.drawerNeedsAttention
          tooltipText: root.chevronTooltipText
          onPressed: function(button) { root.chevronPressed(button) }
          Component.onCompleted: root.chevronAnchor = expandIcon
          Component.onDestruction: if (root.chevronAnchor === expandIcon) root.chevronAnchor = null
        }

        Item {
          id: trayClip
          y: expandIcon.height
          anchors.horizontalCenter: parent.horizontalCenter
          width: root.barSize
          height: root.drawerExtent
          clip: true

          Column {
            id: trayIcons
            y: root.drawerExtent - root.revealExtent
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.trayItemGap
            opacity: root.revealProgress
            layer.enabled: true

            Repeater {
              model: root.dropdownDrawer ? [] : root.drawerItems
              TrayItem { acceptInput: root.drawerAcceptsInput }
            }

            Repeater {
              id: verticalDrawerHostedRepeater
              model: root.dropdownDrawer ? [] : root.hostedDrawerIds
              onItemAdded: root.hostedAttentionRevision += 1
              onItemRemoved: root.hostedAttentionRevision += 1
              HostedWidget { acceptInput: root.drawerAcceptsInput; reportAttention: true }
            }
          }
        }
      }

      Column {
        id: pinnedCol
        y: drawerArea.y + verticalTrayRoot.drawerBlockHeight
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: root.trayItemGap
        topPadding: (root.pinnedItems.length > 0 || root.hostedPinnedIds.length > 0) && root.hasDrawer ? root.trayJoinGap : 0
        Repeater {
          model: root.pinnedItems
          TrayItem {}
        }
        Repeater {
          model: root.hostedPinnedIds
          HostedWidget {}
        }
      }
    }
  }

  PopupCard {
    id: managePopup
    anchorItem: root
    owner: root
    bar: root.bar
    open: root.managePopupOpen
    contentWidth: managePopup.fittedContentWidth(Style.space(380))
    contentHeight: managePopup.fittedContentHeight(
      root.settingsOpen
        ? settingsHeader.implicitHeight + settingsBody.implicitHeight + Style.space(24)
        : manageHeader.implicitHeight + manageColumn.implicitHeight + Style.space(12),
      Style.space(600)
    )

    Item {
      id: pageCard
      anchors.fill: parent
      transform: Rotation {
        id: cardRotation
        origin.x: pageCard.width / 2
        origin.y: pageCard.height / 2
        axis.x: 0
        axis.y: 1
        axis.z: 0
      }

      Item {
        id: managePage
        visible: !root.settingsOpen
        anchors.fill: parent

        Column {
          id: manageHeader
          width: parent.width
          spacing: Style.space(12)

          Item {
            id: manageHero
            width: parent.width
            implicitHeight: manageHeroCard.implicitHeight
            function openSettings() { root.showSettings(true) }

            PanelHero {
              id: manageHeroCard
              width: parent.width
              title: "Tinytray"
              meta: root.heroStatusText
              foreground: root.foreground
              fontFamily: root.fontFamily
              iconComponent: Component {
                TinytrayIcon {
                  iconSize: Style.font.display
                  color: manageHeroCard.foreground
                }
              }
              trailingControl: Component {
                PanelActionButton {
                  iconText: "󰒓"
                  tooltipText: "Tinytray settings"
                  foreground: manageHeroCard.foreground
                  fontFamily: manageHeroCard.fontFamily
                  onClicked: manageHero.openSettings()
                }
              }
            }
          }

          PanelSeparator {
            foreground: root.foreground
          }
        }

        Flickable {
          id: manageFlick
          anchors.top: manageHeader.bottom
          anchors.topMargin: Style.space(12)
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          contentWidth: width
          contentHeight: manageColumn.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          interactive: contentHeight > height
          flickableDirection: Flickable.VerticalFlick
          ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

          Column {
            id: manageColumn
            width: manageFlick.width
            spacing: Style.space(12)

            Text {
              visible: root.manageItems.length === 0 && root.widgetCatalogRows.length === 0
              width: parent.width
              text: "Nothing to manage."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              horizontalAlignment: Text.AlignHCenter
              topPadding: Style.space(16)
              bottomPadding: Style.space(18)
            }

            Column {
              visible: root.manageItems.length > 0
              width: parent.width
              spacing: Style.space(8)

              PanelSectionHeader {
                text: "APP ICONS"
                foreground: root.foreground
                fontFamily: root.fontFamily
              }

              Repeater {
                model: root.manageItems
                ManageAppRow {
                  width: manageColumn.width
                }
              }
            }

            PanelSeparator {
              visible: root.widgetCatalogRows.length > 0 && root.manageItems.length > 0
              foreground: root.foreground
            }

            Column {
              visible: root.widgetCatalogRows.length > 0
              width: parent.width
              spacing: Style.space(8)

              PanelSectionHeader {
                text: "BAR WIDGETS"
                foreground: root.foreground
                fontFamily: root.fontFamily
              }

              Repeater {
                model: root.widgetCatalogRows
                ManageWidgetRow {
                  width: manageColumn.width
                }
              }
            }
          }
        }
      }

      Column {
        id: settingsPage
        visible: root.settingsOpen
        width: parent.width
        spacing: Style.space(12)

        Column {
          id: settingsHeader
          width: parent.width
          spacing: Style.space(12)

          Item {
            width: parent.width
            implicitHeight: Math.max(settingsBackButton.implicitHeight, settingsLabels.implicitHeight)

            PanelActionButton {
              id: settingsBackButton
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              iconText: "󰁍"
              tooltipText: "Back"
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.showSettings(false)
            }

            Column {
              id: settingsLabels
              anchors.left: settingsBackButton.right
              anchors.leftMargin: Style.space(10)
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(3)

              Text {
                textFormat: Text.PlainText
                text: "SETTINGS"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.title
                font.bold: true
              }
            }
          }

          PanelSeparator {
            foreground: root.foreground
          }
        }

        Column {
          id: settingsBody
          width: parent.width
          spacing: Style.space(16)

          Column {
            width: parent.width
            spacing: Style.space(8)

            Text {
              textFormat: Text.PlainText
              text: "CHEVRON"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            Row {
              spacing: Style.space(6)

              Repeater {
                model: root.chevronChoices

                Button {
                  id: chevronBtn
                  required property var modelData
                  readonly property string shapeKind: modelData.shape || ""
                  readonly property color markColor: selected
                    ? Style.selectedStateColor(root.foreground, Commons.Color.accent)
                    : root.foreground

                  iconText: shapeKind !== "" ? "\u00a0" : modelData.glyph
                  selected: root.chevronId === modelData.value
                  bordered: true
                  tooltipText: modelData.label
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                  iconSize: Style.font.icon
                  onClicked: root.persistChevron(modelData.value)

                  Shape {
                    id: pickerDot
                    visible: chevronBtn.shapeKind === "dot"
                    anchors.centerIn: parent
                    width: Math.max(4, Math.round(Style.font.icon * 0.45))
                    height: width
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                      fillColor: chevronBtn.markColor
                      strokeColor: "transparent"
                      strokeWidth: 0
                      PathAngleArc { centerX: pickerDot.width / 2; centerY: pickerDot.height / 2; radiusX: pickerDot.width / 2; radiusY: pickerDot.height / 2; sweepAngle: 360 }
                    }
                  }

                  Shape {
                    id: pickerCaret
                    visible: chevronBtn.shapeKind === "caret"
                    anchors.centerIn: parent
                    width: Math.max(4, Math.round(Style.font.icon * 0.5))
                    height: Math.max(6, Math.round(Style.font.icon * 0.85))
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                      fillColor: chevronBtn.markColor
                      strokeColor: "transparent"
                      strokeWidth: 0
                      startX: pickerCaret.width
                      startY: 0
                      PathLine { x: 0; y: pickerCaret.height / 2 }
                      PathLine { x: pickerCaret.width; y: pickerCaret.height }
                      PathLine { x: pickerCaret.width; y: 0 }
                    }
                  }
                }
              }
            }
          }

          Toggle {
            width: parent.width
            label: "Open as dropdown"
            description: root.dropdownDrawer
              ? "Click the chevron for a minimal dropdown. Right-click it to manage."
              : "Drawer slides open on the bar next to the chevron."
            checked: root.dropdownDrawer
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: root.persistDropdownDrawer(!root.dropdownDrawer)
          }

          Toggle {
            visible: !root.dropdownDrawer
            width: parent.width
            label: "Expand on hover"
            description: root.expandOnHover
              ? "The drawer opens when the pointer reaches the chevron."
              : "Click the chevron to open the drawer. Right-click it for this menu."
            checked: root.expandOnHover
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: root.persistExpandOnHover(!root.expandOnHover)
          }

          Toggle {
            width: parent.width
            label: "Monochrome app icons"
            description: root.monochromeIcons
              ? "App icons match the bar in monochrome."
              : "App icons keep their original colors."
            checked: root.monochromeIcons
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: root.persistMonochromeIcons(!root.monochromeIcons)
          }

          Toggle {
            width: parent.width
            label: "Highlight notifications"
            description: root.showAttention
              ? "The chevron turns urgent and dropdown widgets show badges when drawer items need attention."
              : "The chevron stays neutral and hides dropdown badges."
            checked: root.showAttention
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: root.persistShowAttention(!root.showAttention)
          }

          Text {
            width: parent.width
            text: "A widget in the tray leaves this side of the bar. Pin keeps an app icon visible. Hide takes it off until you bring it back."
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
          }

          Column {
            width: parent.width
            spacing: Style.space(8)

            SettingsCreditLine {
              prefix: "BUILT BY "
              linkText: "VINCENT RITTER"
              url: "https://vincentritter.com"
              tracking: 1.2
            }

            SettingsCreditLine {
              prefix: "View this plugin on "
              linkText: "GitHub"
              url: "https://github.com/vincentritter/omarchy-tinytray"
            }
          }
        }
      }
    }
  }

  QsMenuOpener {
    id: trayMenuOpener
    menu: root.activeTrayItem ? root.activeTrayItem.menu : null
  }

  PopupCard {
    id: trayMenuPopup
    anchorItem: root.activeTrayAnchor || root
    owner: root
    bar: root.bar
    open: root.trayMenuOpen
    // The card fades out over 140ms (visible stays true for that whole time --
    // see PopupCard's own visible: open || card.opacity > 0), so resetting on
    // "open" would swap a live submenu for the root menu mid-fade: a visible
    // flash, and a resize/reposition if the two have different geometry. Wait
    // for the fade to actually finish. Switching to a different tray item
    // still resets immediately, from openTrayMenu() itself.
    onVisibleChanged: if (!visible) root.resetTrayMenu()
    padding: Style.space(8)
    borderColor: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.45)
    contentWidth: trayMenuPopup.fittedContentWidth(Style.space(232))
    contentHeight: trayMenuPopup.fittedContentHeight(menuHeaderHeight + trayMenuColumn.implicitHeight, Style.space(420))

    // Column skips invisible children but keeps reporting their height, so
    // read the header's extent through its own visibility.
    readonly property int menuHeaderHeight: menuHeader.visible ? menuHeader.implicitHeight : 0

    Column {
      id: trayMenuLayout
      anchors.fill: parent
      spacing: 0

      // Header for a drilled-into submenu or a menu opened from the dropdown:
      // names where we are and walks back out. Pinned above the Flickable so
      // the way back stays reachable in a menu taller than the card.
      Column {
        id: menuHeader
        visible: root.submenuDepth > 0 || root.trayMenuFromDropdown
        width: trayMenuLayout.width
        spacing: 0

        Item {
          id: menuBackRow
          width: menuHeader.width
          implicitHeight: Style.space(30)

          Rectangle {
            anchors.fill: parent
            radius: Math.max(2, Style.cornerRadius)
            color: backMouse.containsMouse ? Style.hoverFillFor(root.foreground, root.foreground) : "transparent"
          }

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            width: Style.space(22)
            horizontalAlignment: Text.AlignHCenter
            text: "\u2039"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: Style.space(28)
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            textFormat: Text.PlainText
            text: root.submenuDepth > 0
              ? root.currentTitle
              : (root.activeTrayItem ? TrayModel.itemDisplayName(root.activeTrayItem) : "Back")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            elide: Text.ElideRight
          }

          MouseArea {
            id: backMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              if (root.menuLevelSettling) return
              trayMenuFlick.contentY = 0
              if (root.submenuDepth > 0) root.leaveSubmenu()
              else root.returnToDropdown()
            }
          }
        }

        Item {
          width: menuHeader.width
          implicitHeight: Style.space(11)

          Rectangle {
            anchors.left: parent.left
            anchors.leftMargin: Style.space(10)
            anchors.right: parent.right
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            height: 1
            color: Commons.Color.popups.border
            opacity: 0.45
          }
        }
      }

      Flickable {
        id: trayMenuFlick
        width: trayMenuLayout.width
        height: trayMenuLayout.height - trayMenuPopup.menuHeaderHeight
        contentWidth: width
        contentHeight: trayMenuColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: trayMenuColumn
          width: trayMenuFlick.width
          spacing: 0

          Repeater {
            model: root.currentChildren

            delegate: Item {
              id: menuRow
              required property var modelData
              required property int index

              readonly property string rowText: String(modelData.text || "")
              readonly property string activeTitle: root.activeTrayItem ? String(root.activeTrayItem.title || root.activeTrayItem.id || "") : ""
              // Both only ever describe the root menu; inside a submenu the first
              // rows are real entries and must not be swallowed.
              readonly property bool atRoot: root.submenuDepth === 0
              readonly property bool rootTitleEntry: atRoot && index === 0 && modelData.hasChildren && rowText.toLowerCase() === activeTitle.toLowerCase()
              readonly property bool leadingSeparator: atRoot && modelData.isSeparator && index <= 1
              readonly property bool hiddenRow: rootTitleEntry || leadingSeparator

              visible: !hiddenRow
              width: trayMenuColumn.width
              implicitHeight: hiddenRow ? 0 : (modelData.isSeparator ? Style.space(11) : Style.space(30))
              opacity: modelData.enabled ? 1.0 : 0.45

              Rectangle {
                visible: menuRow.modelData.isSeparator
                anchors.left: parent.left
                anchors.leftMargin: Style.space(10)
                anchors.right: parent.right
                anchors.rightMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                height: 1
                color: Commons.Color.popups.border
                opacity: 0.45
              }

              Rectangle {
                visible: !menuRow.modelData.isSeparator
                anchors.fill: parent
                radius: Math.max(2, Style.cornerRadius)
                color: rowMouse.containsMouse && menuRow.modelData.enabled ? Style.hoverFillFor(root.foreground, root.foreground) : "transparent"
              }

              Text {
                visible: !menuRow.modelData.isSeparator && menuRow.modelData.buttonType !== QsMenuButtonType.None
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                width: Style.space(22)
                horizontalAlignment: Text.AlignHCenter
                text: menuRow.modelData.checkState === Qt.Checked ? "\uf00c" : ""
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
              }

              Image {
                id: menuIcon
                visible: !menuRow.modelData.isSeparator && String(menuRow.modelData.icon || "") !== ""
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: Style.space(24)
                width: Style.space(16)
                height: Style.space(16)
                fillMode: Image.PreserveAspectFit
                // Decode at physical pixels: IconImage uses the logical size,
                // which leaves PNG icons upscaled and blurry on HiDPI displays.
                sourceSize.width: width * Screen.devicePixelRatio
                sourceSize.height: height * Screen.devicePixelRatio
                source: menuRow.modelData.icon
              }

              Text {
                visible: !menuRow.modelData.isSeparator
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: menuIcon.visible ? Style.space(46) : Style.space(28)
                anchors.right: submenuGlyph.left
                anchors.rightMargin: Style.space(8)
                textFormat: Text.PlainText
                text: menuRow.rowText
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                elide: Text.ElideRight
              }

              Text {
                id: submenuGlyph
                visible: !menuRow.modelData.isSeparator && menuRow.modelData.hasChildren
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: Style.space(10)
                text: "\u203a"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !menuRow.modelData.isSeparator && menuRow.modelData.enabled
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: {
                  if (root.menuLevelSettling) return
                  if (menuRow.modelData.hasChildren) {
                    // Reset scroll BEFORE swapping the model: the swap destroys
                    // this delegate synchronously and ids stop resolving after.
                    trayMenuFlick.contentY = 0
                    root.enterSubmenu(menuRow.modelData, menuRow.rowText)
                  } else {
                    menuRow.modelData.triggered()
                    root.close()
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  function widgetTitleFor(id) {
    var key = String(id || "")
    for (var i = 0; i < widgetCatalog.length; i++) {
      if (widgetCatalog[i] && widgetCatalog[i].id === key && widgetCatalog[i].title) {
        return String(widgetCatalog[i].title)
      }
    }
    return key
  }

  function dropdownHostFor(id, _gen) {
    var key = String(id || "")
    if (!key) return null
    for (var i = 0; i < dropdownHostedRepeater.count; i++) {
      var item = dropdownHostedRepeater.itemAt(i)
      if (item && item.widgetId === key) return item
    }
    return null
  }

  // Hosted widgets in dropdown mode stay mounted in the bar window at 0x0 with
  // input disabled so their panels anchor cleanly to Tinytray's bar coordinates
  // and IPC keeps working without intercepting clicks on the chevron.
  Item {
    id: dropdownHostedHost
    width: 0
    height: 0
    opacity: 0
    enabled: false
    clip: true
    Repeater {
      id: dropdownHostedRepeater
      property int generation: 0
      model: root.dropdownDrawer ? root.hostedDrawerIds : []
      onItemAdded: {
        generation += 1
        root.hostedAttentionRevision += 1
      }
      onItemRemoved: {
        generation += 1
        root.hostedAttentionRevision += 1
      }
      HostedWidget { acceptInput: false; reportAttention: true }
    }
  }

  property Item dropdownTooltipTarget: null
  property string dropdownTooltipText: ""
  property bool dropdownTooltipShown: false
  property int dropdownTooltipRequest: 0

  function clearDropdownTooltip() {
    dropdownTooltipTimer.stop()
    dropdownTooltipShown = false
    dropdownTooltipTarget = null
    dropdownTooltipText = ""
  }

  function showDropdownTooltip(target, text) {
    var warm = dropdownTooltipShown || dropdownTooltipWarmTimer.running
    clearDropdownTooltip()
    if (!dropdownOpen || !target || !text) {
      dropdownTooltipRequest += 1
      return
    }
    var req = dropdownTooltipRequest + 1
    dropdownTooltipRequest = req
    Qt.callLater(function() {
      if (req !== root.dropdownTooltipRequest || !root.dropdownOpen) return
      root.dropdownTooltipTarget = target
      root.dropdownTooltipText = String(text)
      if (warm) root.dropdownTooltipShown = true
      else dropdownTooltipTimer.restart()
    })
  }

  function hideDropdownTooltip(target) {
    if (target && dropdownTooltipTarget && dropdownTooltipTarget !== target) return
    dropdownTooltipRequest += 1
    if (dropdownTooltipShown) dropdownTooltipWarmTimer.restart()
    clearDropdownTooltip()
  }

  Timer {
    id: dropdownTooltipTimer
    interval: 400
    onTriggered: {
      if (root.dropdownOpen && root.dropdownTooltipTarget && root.dropdownTooltipText !== "") {
        root.dropdownTooltipShown = true
      } else {
        root.clearDropdownTooltip()
      }
    }
  }

  Timer {
    id: dropdownTooltipWarmTimer
    interval: 400
  }

  PopupCard {
    id: dropdownPopup
    anchorItem: root.chevronAnchor || root
    owner: root
    bar: root.bar
    open: root.dropdownOpen
    onOpenChanged: {
      if (!open) root.clearDropdownTooltip()
      else if (dropdownFlick) dropdownFlick.contentY = 0
    }
    padding: Style.space(8)
    borderColor: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.45)
    readonly property real horizontalContentInset: padding * 2 + Border.left(borderSpec) + Border.right(borderSpec)
    contentWidth: dropdownPopup.fittedContentWidth(
      Math.max(Style.space(220), dropdownHostedRow.implicitWidth + horizontalContentInset)
    )
    contentHeight: dropdownPopup.fittedContentHeight(
      dropdownHostedHeight + dropdownSepHeight + dropdownAppsHeight + dropdownEmptyHeight,
      Style.space(420)
    )

    readonly property bool hasVisibleHosted: root.dropdownDrawer && dropdownHostedRow.implicitWidth > 0
    readonly property int dropdownHostedHeight: hasVisibleHosted ? dropdownHostedWrap.implicitHeight : 0
    readonly property int dropdownSepHeight: (hasVisibleHosted && root.drawerItems.length > 0) ? dropdownSep.implicitHeight : 0
    readonly property int dropdownAppsHeight: root.drawerItems.length > 0 ? dropdownAppsColumn.implicitHeight : 0
    readonly property int dropdownEmptyHeight: (!hasVisibleHosted && root.drawerItems.length === 0) ? dropdownEmptyText.implicitHeight : 0

    Column {
      id: dropdownLayout
      anchors.fill: parent
      spacing: 0

      Item {
        id: dropdownHostedWrap
        visible: dropdownPopup.hasVisibleHosted
        width: dropdownLayout.width
        implicitHeight: dropdownPopup.hasVisibleHosted ? dropdownHostedRow.implicitHeight + Style.space(4) : 0

        Row {
          id: dropdownHostedRow
          anchors.centerIn: parent
          spacing: Style.space(4)

          Repeater {
            model: root.dropdownDrawer ? root.hostedDrawerIds : []
            DropdownHostedButton {}
          }
        }
      }

      Item {
        id: dropdownSep
        visible: dropdownPopup.hasVisibleHosted && root.drawerItems.length > 0
        width: dropdownLayout.width
        implicitHeight: Style.space(11)

        Rectangle {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(10)
          anchors.right: parent.right
          anchors.rightMargin: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          height: 1
          color: Commons.Color.popups.border
          opacity: 0.45
        }
      }

      Text {
        id: dropdownEmptyText
        visible: !dropdownPopup.hasVisibleHosted && root.drawerItems.length === 0
        width: dropdownLayout.width
        text: "Nothing in the drawer."
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        horizontalAlignment: Text.AlignHCenter
        topPadding: Style.space(10)
        bottomPadding: Style.space(10)
      }

      Flickable {
        id: dropdownFlick
        visible: root.drawerItems.length > 0
        width: dropdownLayout.width
        height: Math.max(0, dropdownLayout.height - dropdownPopup.dropdownHostedHeight - dropdownPopup.dropdownSepHeight)
        contentWidth: width
        contentHeight: dropdownAppsColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: dropdownAppsColumn
          width: dropdownFlick.width
          spacing: 0

          Repeater {
            model: root.dropdownDrawer ? root.drawerItems : []
            DropdownAppRow {
              width: dropdownAppsColumn.width
            }
          }
        }
      }
    }
  }

  PopupWindow {
    id: dropdownTooltipWindow

    visible: root.dropdownOpen
      && dropdownPopup.visible
      && root.dropdownTooltipShown
      && root.dropdownTooltipTarget !== null
      && root.dropdownTooltipText !== ""
    color: "transparent"
    mask: Region {}
    implicitWidth: Math.ceil(dropdownTooltipBubble.implicitWidth)
    implicitHeight: Math.ceil(dropdownTooltipBubble.implicitHeight)

    readonly property bool scaleReady: visible
      && (dropdownPopup.devicePixelRatio > 0
        ? Math.round(devicePixelRatio * 120) === Math.round(dropdownPopup.devicePixelRatio * 120)
        : true)
    property bool revealed: false

    onVisibleChanged: if (!visible) revealed = false
    onScaleReadyChanged: if (scaleReady) Qt.callLater(function() {
      if (dropdownTooltipWindow.scaleReady) dropdownTooltipWindow.revealed = true
    })

    anchor {
      id: dropdownTooltipAnchor
      window: dropdownPopup
      adjustment: PopupAdjustment.Slide
      edges: Edges.Top | Edges.Left
      gravity: Edges.Bottom | Edges.Right
      rect.width: 1
      rect.height: 1

      onAnchoring: {
        var target = root.dropdownTooltipTarget
        if (!target) return
        var popupWidth = dropdownTooltipWindow.implicitWidth
        var localX = target.width / 2 - popupWidth / 2
        var localY = target.height + Style.space(6)
        var point = target.mapToItem(null, localX, localY)
        var y = point.y
        if (root.drawerItems.length === 0) {
          y = Math.max(y, dropdownPopup.height + Style.space(6))
        }
        dropdownTooltipAnchor.rect.x = Math.round(point.x)
        dropdownTooltipAnchor.rect.y = Math.round(y)
      }
    }

    BorderSurface {
      id: dropdownTooltipBubble
      opacity: dropdownTooltipWindow.revealed ? 1 : 0
      implicitWidth: dropdownTooltipLabel.implicitWidth + Style.spacing.controlPaddingX * 2
        + Border.left(borderSpec) + Border.right(borderSpec)
      implicitHeight: dropdownTooltipLabel.implicitHeight + Style.spacing.controlPaddingY * 2
        + Border.top(borderSpec) + Border.bottom(borderSpec)
      color: Commons.Color.tooltip.background
      borderSpec: Border.surfaceSpec("tooltip", "border", Commons.Color.tooltip.border, Math.max(1, Style.normalBorderWidth))
      radius: Style.cornerRadius

      Text {
        id: dropdownTooltipLabel
        textFormat: Text.PlainText
        anchors.centerIn: parent
        text: root.dropdownTooltipText
        color: Commons.Color.tooltip.text
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
      }
    }
  }

  component DropdownHostedButton: Item {
    id: hostedBtnRoot

    required property var modelData
    required property int index

    readonly property var host: root.dropdownHostFor(modelData, dropdownHostedRepeater.generation)
    readonly property var btn: host ? host.primaryButton : null
    readonly property string widgetTitle: root.widgetTitleFor(modelData)
    readonly property bool hostHidden: (host && host.loadedItem && host.loadedItem.visible === false)
      || (btn && btn.visible === false)
    readonly property bool hasCustomIcon: !!(btn && btn.iconComponent)
    readonly property bool isGlyphButton: !!(btn && btn.text !== "" && (("iconComponent" in btn) || btn.iconLabel))
    readonly property string btnLabelText: btn && "labelText" in btn ? String(btn.labelText || "") : ""
    readonly property color iconColor: btn && btn.active && btn.useActiveColor ? btn.activeColor : root.foreground
    readonly property string tipText: btn && btn.tooltipText ? String(btn.tooltipText) : widgetTitle
    readonly property int attentionCount: host ? host.attentionCount : 0
    readonly property bool needsAttention: !!(host && host.needsAttention)
    readonly property string badgeText: TrayModel.attentionBadgeText(attentionCount)
    readonly property color urgentColor: root.bar ? root.bar.urgent : Commons.Color.urgent
    readonly property color badgeTextColor: (root.bar && "background" in root.bar && root.bar.background)
      ? root.bar.background
      : ("background" in Commons.Color && Commons.Color.background ? Commons.Color.background : Commons.Color.tooltip.background)

    visible: !hostHidden
    implicitWidth: !hostHidden ? Math.max(Style.space(30), contentRow.implicitWidth + Style.space(12)) : 0
    implicitHeight: !hostHidden ? Style.space(30) : 0
    width: implicitWidth
    height: implicitHeight
    opacity: btn && btn.dimmed ? 0.45 : 1

    property real pressScale: btnMouse.pressed ? 0.92 : 1
    Behavior on pressScale {
      NumberAnimation {
        duration: Style.duration(160)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }

    Rectangle {
      anchors.fill: parent
      radius: Math.max(2, Style.cornerRadius)
      color: btnMouse.pressed
        ? Style.pressedFillFor(root.foreground, root.foreground)
        : (btnMouse.containsMouse ? Style.hoverFillFor(root.foreground, root.foreground) : "transparent")
    }

    Row {
      id: contentRow
      anchors.centerIn: parent
      spacing: Style.space(4)
      scale: hostedBtnRoot.pressScale

      Text {
        visible: hostedBtnRoot.btnLabelText !== ""
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: hostedBtnRoot.btnLabelText
        color: hostedBtnRoot.iconColor
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }

      Item {
        visible: hostedBtnRoot.hasCustomIcon || hostedBtnRoot.isGlyphButton
        width: Style.bar.iconCanvas
        height: Style.bar.iconCanvas
        anchors.verticalCenter: parent.verticalCenter

        BarIconContent {
          anchors.fill: parent
          visible: hostedBtnRoot.hasCustomIcon
          sourceComponent: hostedBtnRoot.btn ? hostedBtnRoot.btn.iconComponent : null
          sourceSize: Style.bar.iconCanvas
        }

        OpticalGlyph {
          anchors.fill: parent
          visible: !hostedBtnRoot.hasCustomIcon && hostedBtnRoot.isGlyphButton
          text: hostedBtnRoot.btn ? String(hostedBtnRoot.btn.text || "") : ""
          fontFamily: root.fontFamily
          fontSize: Style.bar.iconFont
          paintedSize: Style.bar.iconSize
          color: hostedBtnRoot.iconColor
        }
      }

      Text {
        visible: !hostedBtnRoot.hasCustomIcon && !hostedBtnRoot.isGlyphButton
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: hostedBtnRoot.btn && hostedBtnRoot.btn.text ? String(hostedBtnRoot.btn.text) : hostedBtnRoot.widgetTitle
        color: hostedBtnRoot.iconColor
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
    }

    Rectangle {
      id: countBadge
      visible: root.showAttention && hostedBtnRoot.badgeText !== ""
      anchors.top: parent.top
      anchors.right: parent.right
      anchors.topMargin: Style.space(1)
      anchors.rightMargin: Style.space(1)
      implicitHeight: Math.max(Style.space(12), badgeLabel.implicitHeight + Style.space(2))
      implicitWidth: Math.max(implicitHeight, badgeLabel.implicitWidth + Style.space(6))
      width: implicitWidth
      height: implicitHeight
      radius: height / 2
      color: hostedBtnRoot.urgentColor

      Text {
        id: badgeLabel
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: hostedBtnRoot.badgeText
        color: hostedBtnRoot.badgeTextColor
        font.family: root.fontFamily
        font.pixelSize: Math.max(8, Math.round(Style.font.caption * 0.85))
        font.weight: Font.Bold
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
      }
    }

    Rectangle {
      visible: root.showAttention && hostedBtnRoot.needsAttention && hostedBtnRoot.badgeText === ""
      width: Style.space(4)
      height: width
      radius: width / 2
      color: hostedBtnRoot.urgentColor
      anchors.top: parent.top
      anchors.right: parent.right
      anchors.topMargin: Style.space(3)
      anchors.rightMargin: Style.space(3)
    }

    MouseArea {
      id: btnMouse
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      cursorShape: Qt.PointingHandCursor
      onEntered: root.showDropdownTooltip(hostedBtnRoot, hostedBtnRoot.tipText)
      onExited: root.hideDropdownTooltip(hostedBtnRoot)
      onClicked: function(mouse) {
        root.clearDropdownTooltip()
        if (hostedBtnRoot.host) hostedBtnRoot.host.activateProxy(mouse.button)
      }
      onWheel: function(wheel) {
        if (hostedBtnRoot.btn && hostedBtnRoot.btn.wheelMoved) {
          hostedBtnRoot.btn.wheelMoved(wheel.angleDelta.y)
        }
      }
    }

    onTipTextChanged: {
      if (btnMouse.containsMouse && root.dropdownTooltipTarget === hostedBtnRoot) {
        root.dropdownTooltipText = hostedBtnRoot.tipText
      }
    }
  }

  component DropdownAppRow: Item {
    id: dropAppRow

    required property var modelData
    required property int index

    readonly property bool hasIcon: String(modelData.icon || "") !== ""
    readonly property bool hasMenu: !!modelData.menu
    readonly property bool needsAttention: modelData.status === Status.NeedsAttention

    implicitHeight: Style.space(30)

    Rectangle {
      anchors.fill: parent
      radius: Math.max(2, Style.cornerRadius)
      color: (rowHit.containsMouse || menuHit.containsMouse)
        ? Style.hoverFillFor(root.foreground, root.foreground)
        : "transparent"
    }

    Item {
      id: dropAppIconWrap
      visible: dropAppRow.hasIcon
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.leftMargin: Style.space(8)
      width: Style.space(16)
      height: Style.space(16)

      TrayIcon {
        anchors.fill: parent
        icon: dropAppRow.modelData.icon
      }

      Rectangle {
        visible: dropAppRow.needsAttention
        width: Style.space(4)
        height: width
        radius: width / 2
        color: root.bar ? root.bar.urgent : Commons.Color.urgent
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: -Style.space(1)
        anchors.topMargin: -Style.space(1)
      }
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.leftMargin: dropAppRow.hasIcon ? Style.space(32) : Style.space(10)
      anchors.right: dropMenuGlyph.visible ? dropMenuGlyph.left : parent.right
      anchors.rightMargin: Style.space(8)
      textFormat: Text.PlainText
      text: TrayModel.itemDisplayName(dropAppRow.modelData)
      color: dropAppRow.needsAttention ? (root.bar ? root.bar.urgent : Commons.Color.urgent) : root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }

    MouseArea {
      id: rowHit
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.left: parent.left
      anchors.right: dropMenuGlyph.visible ? dropMenuGlyph.left : parent.right
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      cursorShape: Qt.PointingHandCursor
      onClicked: function(mouse) {
        var action = TrayModel.dropdownAppClickAction(mouse.button, !!dropAppRow.modelData.onlyMenu)
        if (action === "menu") {
          root.openTrayMenuFromDropdown(dropAppRow.modelData, dropAppRow, mouse)
        } else if (action === "secondary") {
          dropAppRow.modelData.secondaryActivate()
          root.close()
        } else if (action === "activate") {
          dropAppRow.modelData.activate()
          root.close()
        }
      }
    }

    Item {
      id: dropMenuGlyph
      visible: dropAppRow.hasMenu
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.right: parent.right
      width: Style.space(26)

      Text {
        anchors.centerIn: parent
        text: "\u203a"
        color: menuHit.containsMouse ? root.foreground : root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }

      MouseArea {
        id: menuHit
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: function(mouse) {
          root.openTrayMenuFromDropdown(dropAppRow.modelData, dropAppRow, mouse)
        }
      }
    }
  }

  component SettingsCreditLine: Row {
    id: creditLine

    property string prefix: ""
    property string linkText: ""
    property string url: ""
    property real tracking: 0

    spacing: 0

    Text {
      textFormat: Text.PlainText
      text: creditLine.prefix
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
      font.letterSpacing: creditLine.tracking
    }

    SettingsLink {
      text: creditLine.linkText
      url: creditLine.url
      tracking: creditLine.tracking
    }
  }

  component SettingsLink: Text {
    id: settingsLink

    property string url: ""
    property real tracking: 0

    color: settingsLinkMouse.containsMouse ? root.foreground : root.dim
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
    font.bold: true
    font.underline: true
    font.letterSpacing: tracking
    textFormat: Text.PlainText

    MouseArea {
      id: settingsLinkMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: if (settingsLink.url !== "") Util.execArgv(["xdg-open", settingsLink.url])
    }
  }

  component ManageWidgetRow: CursorSurface {
    id: widgetRow

    required property var modelData
    required property int index

    readonly property string itemId: String(modelData.id || "")
    readonly property bool inTray: modelData.inTray === true
    readonly property bool onBar: modelData.onBar === true

    implicitHeight: widgetRowContent.implicitHeight + Style.spacing.rowPaddingX
    foreground: root.foreground
    hasCursor: widgetMouse.containsMouse

    MouseArea {
      id: widgetMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: root.toggleExtraWidget(widgetRow.itemId)
    }

    PanelToolTip {
      visible: widgetMouse.containsMouse
      text: widgetRow.inTray ? "Return to the bar" : "Move to the tray"
      fontFamily: root.fontFamily
    }

    Item {
      id: widgetRowContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      implicitHeight: Math.max(widgetInfo.implicitHeight, widgetSwitch.implicitHeight)

      Column {
        id: widgetInfo
        anchors.left: parent.left
        anchors.right: widgetSwitch.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(1)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: String(widgetRow.modelData.title || widgetRow.itemId)
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: TrayModel.widgetStatusText(widgetRow.inTray, widgetRow.onBar)
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }

      ToggleSwitch {
        id: widgetSwitch
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        checked: widgetRow.inTray
        interactive: false
        foreground: root.foreground
      }
    }
  }

  component ManageAppRow: CursorSurface {
    id: appRow

    required property var modelData
    required property int index

    readonly property string itemId: String(modelData.id || "")
    readonly property string displayName: TrayModel.itemDisplayName(modelData)
    readonly property bool isPinned: root.pinnedIds.indexOf(itemId) !== -1
    readonly property bool isHidden: root.hiddenIds.indexOf(itemId) !== -1
    readonly property bool hasIcon: String(modelData.icon || "") !== ""

    implicitHeight: appRowContent.implicitHeight + Style.spacing.rowPaddingX
    foreground: root.foreground
    property bool actionHot: false
    hasCursor: appMouse.containsMouse || actionHot
    current: isPinned && !isHidden
    opacity: isHidden ? 0.55 : 1

    MouseArea {
      id: appMouse
      anchors.fill: parent
      hoverEnabled: true
    }

    Item {
      id: appRowContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      implicitHeight: Math.max(appIcon.height, appInfo.implicitHeight, appPinBtn.implicitHeight)

      TrayIcon {
        id: appIcon
        visible: appRow.hasIcon
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(16)
        height: Style.space(16)
        icon: appRow.modelData.icon
      }

      Column {
        id: appInfo
        anchors.left: parent.left
        anchors.leftMargin: appRow.hasIcon ? Style.space(26) : 0
        anchors.right: appHideBtn.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(1)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: appRow.displayName
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: TrayModel.appStatusText(appRow.isPinned, appRow.isHidden)
          color: appRow.isPinned && !appRow.isHidden ? Commons.Color.accent : root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }

      PanelActionButton {
        id: appHideBtn
        anchors.right: appPinBtn.left
        anchors.rightMargin: Style.space(2)
        anchors.verticalCenter: parent.verticalCenter
        iconText: appRow.isHidden ? "󰈈" : "󰈉"
        tooltipText: appRow.isHidden ? "Show" : "Hide"
        foreground: root.foreground
        fontFamily: root.fontFamily
        onHovered: function(on) { appRow.actionHot = on }
        onClicked: root.toggleHide(appRow.itemId)
      }

      PanelActionButton {
        id: appPinBtn
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        iconText: appRow.isPinned ? "󰐃" : "󰤱"
        tooltipText: appRow.isPinned ? "Unpin" : "Pin"
        foreground: root.foreground
        fontFamily: root.fontFamily
        onHovered: function(on) { appRow.actionHot = on }
        onClicked: root.togglePin(appRow.itemId)
      }
    }
  }

  // Renders a tray icon, recoloring symbolic icons to the bar foreground and
  // optionally desaturating full-color icons when monochrome mode is on.
  component TrayIcon: Item {
    id: trayIconRoot
    required property var icon
    readonly property bool symbolic: root.iconIsSymbolic(icon)
    readonly property string effectMode: TrayModel.iconEffectMode(symbolic, root.monochromeIcons)

    Image {
      id: trayIconImage
      anchors.fill: parent
      fillMode: Image.PreserveAspectFit
      // Decode at physical pixels: IconImage uses the logical size,
      // which leaves PNG icons upscaled and blurry on HiDPI displays.
      sourceSize.width: Math.round(Math.min(width, height) * Screen.devicePixelRatio)
      sourceSize.height: Math.round(Math.min(width, height) * Screen.devicePixelRatio)
      source: root.trayIconSource(trayIconRoot.icon)
      // Kept as a hidden layer so the effect can sample it as a texture.
      visible: trayIconRoot.effectMode === "none"
      layer.enabled: trayIconRoot.effectMode !== "none"
    }

    MultiEffect {
      anchors.fill: trayIconImage
      source: trayIconImage
      visible: trayIconRoot.effectMode !== "none"
      colorization: trayIconRoot.effectMode === "tint" ? 1.0 : 0.0
      colorizationColor: root.foreground
      saturation: trayIconRoot.effectMode === "desaturate" ? -1.0 : 0.0
    }
  }

  // Hosts an Omarchy bar widget inside the tray drawer so it can sit next to
  // app tray icons (1Password) instead of taking a permanent slot on the bar.
  // 4.0.3 gives plugins PluginBarApi, which has no widget registry, so these
  // load first-party Panel.qml by path and take the plugin bar facade.
  component HostedWidget: Item {
    id: hostedRoot

    required property var modelData
    required property int index
    property bool acceptInput: true
    property bool reportAttention: false
    property int clickableSyncTries: 0
    property var primaryButton: null

    readonly property Item loadedItem: extraLoader.item
    readonly property string widgetId: String(modelData || "")
    readonly property var barInstance: root.bar
    readonly property string widgetUrl: TrayModel.hostedWidgetUrl(root.omarchyPath, widgetId, root.widgetCatalog)
    readonly property int attentionCount: {
      var item = loadedItem
      var btn = primaryButton
      if (!item || item.visible === false || (btn && btn.visible === false)) return 0
      var rawSvc = "service" in item ? item.service : null
      var svc = rawSvc && typeof rawSvc === "object" ? rawSvc : null
      var _sb = svc && "badgeCount" in svc ? svc.badgeCount : 0
      var _su = svc && "unreadCount" in svc ? svc.unreadCount : 0
      var _sn = svc && "notificationCount" in svc ? svc.notificationCount : 0
      var _ib = "badgeCount" in item ? item.badgeCount : 0
      var _iu = "unreadCount" in item ? item.unreadCount : 0
      var _in = "notificationCount" in item ? item.notificationCount : 0
      return TrayModel.hostedWidgetAttentionCount(item, btn)
    }
    readonly property bool needsAttention: {
      var item = loadedItem
      var btn = primaryButton
      if (!item || item.visible === false || (btn && btn.visible === false)) return false
      var count = attentionCount
      var rawSvc = "service" in item ? item.service : null
      var svc = rawSvc && typeof rawSvc === "object" ? rawSvc : null
      var _act = btn && "active" in btn ? btn.active : false
      var _uac = btn && "useActiveColor" in btn ? btn.useActiveColor : true
      var _ina = "needsAttention" in item ? item.needsAttention : false
      var _iae = "authError" in item ? item.authError : false
      var _sna = svc && "needsAttention" in svc ? svc.needsAttention : false
      var _sae = svc && "authError" in svc ? svc.authError : false
      return count > 0 || TrayModel.hostedWidgetNeedsAttention(item, btn)
    }

    onAttentionCountChanged: if (reportAttention) root.hostedAttentionRevision += 1
    onNeedsAttentionChanged: if (reportAttention) root.hostedAttentionRevision += 1
    Component.onCompleted: if (reportAttention && needsAttention) root.hostedAttentionRevision += 1
    Component.onDestruction: if (reportAttention) root.hostedAttentionRevision += 1

    implicitWidth: TrayModel.hostedWidgetExtent(extraLoader.item, widgetUrl !== "", root.trayItemExtent, "width")
    implicitHeight: TrayModel.hostedWidgetExtent(extraLoader.item, widgetUrl !== "", root.trayItemExtent, "height")
    width: implicitWidth
    height: implicitHeight

    Loader {
      id: extraLoader
      active: hostedRoot.widgetUrl !== ""
      source: hostedRoot.widgetUrl
      onLoaded: hostedRoot.injectProps()
      onStatusChanged: if (status === Loader.Error)
        console.warn("tinytray failed to load", hostedRoot.widgetId, hostedRoot.widgetUrl)
    }

    function injectProps() {
      var item = extraLoader.item
      if (!item) return
      if ("bar" in item) item.bar = hostedRoot.barInstance
      if ("moduleName" in item) item.moduleName = hostedRoot.widgetId
      if ("settings" in item) item.settings = ({})
      hostedRoot.syncClickable()
    }

    function syncClickable() {
      hostedRoot.primaryButton = TrayModel.firstDescendantClickable(extraLoader.item)
      var n = TrayModel.setDescendantClickable(extraLoader.item, hostedRoot.acceptInput)
      if (n > 0) {
        hostedRoot.clickableSyncTries = 0
        return
      }
      if (!extraLoader.item || hostedRoot.clickableSyncTries >= 8) {
        hostedRoot.clickableSyncTries = 0
        return
      }
      hostedRoot.clickableSyncTries += 1
      Qt.callLater(hostedRoot.syncClickable)
    }

    function activateProxy(button) {
      var target = primaryButton || TrayModel.firstDescendantClickable(extraLoader.item)
      if (target && typeof target.triggerPress === "function") {
        target.triggerPress(button)
        return
      }
      var item = extraLoader.item
      if (!item) return
      if (typeof item.toggle === "function") item.toggle()
      else if (typeof item.open === "function") item.open()
    }

    onBarInstanceChanged: injectProps()
    onAcceptInputChanged: syncClickable()
  }

  // Hidden hosted widgets stay loaded so their panels can still open from IPC.
  Item {
    width: 0
    height: 0
    visible: false
    Repeater {
      model: root.hostedHiddenIds
      HostedWidget { acceptInput: false }
    }
  }

  component TrayItem: Item {
    id: trayItemRoot

    required property var modelData
    property bool acceptInput: true

    readonly property bool needsAttention: modelData && modelData.status === Status.NeedsAttention

    visible: modelData.status !== Status.Passive
    implicitWidth: visible ? root.trayItemExtent : 0
    implicitHeight: visible ? root.trayItemExtent : 0

    property real pressScale: mouseArea.pressed ? 0.9 : 1
    Behavior on pressScale {
      NumberAnimation {
        duration: Style.duration(160)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }

    function displayMenu(mouse) {
      root.openTrayMenu(trayItemRoot.modelData, trayItemRoot, mouse)
    }

    TrayIcon {
      id: trayItemIcon
      anchors.centerIn: parent
      width: Style.space(12)
      height: Style.space(12)
      scale: trayItemRoot.pressScale
      icon: trayItemRoot.modelData.icon
    }

    Rectangle {
      visible: trayItemRoot.needsAttention
      width: Style.space(4)
      height: width
      radius: width / 2
      color: root.bar ? root.bar.urgent : Commons.Color.urgent
      anchors.right: trayItemIcon.right
      anchors.top: trayItemIcon.top
      anchors.rightMargin: -Style.space(2)
      anchors.topMargin: -Style.space(2)
    }

    MouseArea {
      id: mouseArea
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      enabled: trayItemRoot.acceptInput
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: if (root.bar) root.bar.showTooltip(trayItemRoot, root.trayTooltip(modelData))
      onExited: if (root.bar) root.bar.hideTooltip(trayItemRoot)
      onPressed: function(mouse) {
        if (mouse.button === Qt.RightButton) {
          trayItemRoot.displayMenu(mouse)
          mouse.accepted = true
        }
      }
      onClicked: function(mouse) {
        if (mouse.button === Qt.RightButton) {
          mouse.accepted = true
        } else if (mouse.button === Qt.MiddleButton) {
          trayItemRoot.modelData.secondaryActivate()
        } else if (trayItemRoot.modelData.onlyMenu) {
          trayItemRoot.displayMenu(mouse)
        } else {
          trayItemRoot.modelData.activate()
        }
      }
      onWheel: function(wheel) {
        trayItemRoot.modelData.scroll(wheel.angleDelta.y, false)
      }
    }

    readonly property bool tooltipHovered: visible && opacity > 0 && mouseArea.containsMouse
  }
}
