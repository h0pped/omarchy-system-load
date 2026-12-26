import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// CPU, memory and power draw in the bar, with a card for the details.
//
// Made to cost next to nothing. Reading and drawing are what cost here, so
// sampler.c reads the kernel's files outside the shell and speaks up only when
// the bar should change. In between, the shell isn't woken at all. It
// stops while the bar is hidden, locked or under a fullscreen window. What only
// the card shows comes from collect.awk, which lives as long as the card.
Panel {
  id: root
  moduleName: "h0pped.system-load"
  ipcTarget: "h0pped.system-load"

  readonly property bool acceptsUnderFullscreen: true
  property bool underFullscreen: false

  readonly property Logic logic: Logic { fullWatts: root.limit("powerFull") }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
  readonly property real openPanelIndicatorWidth: vertical ? 0 : pieces.width - Style.space(6)

  readonly property bool vertical: bar ? bar.vertical : false
  readonly property string mode: logic.mode(setting("mode", "bars"))
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // CPU and memory as shares of the whole; watts are -1 without a sensor.
  property real cpu: 0
  property real mem: 0
  property real watts: -1
  property int hot: 0
  readonly property bool hasPower: watts >= 0

  // False until the first reading, and when the sampler can't run.
  property bool known: false

  readonly property string cpuText: known ? percent(cpu) : "–"
  readonly property string memText: known ? percent(mem) : "–"
  readonly property string powText: known ? Commons.I18n.formatNumber(Math.round(watts)) + "W" : "–"

  // Where a metric counts as high, for the sampler.
  readonly property string highs: [limit("cpuHigh"), limit("memoryHigh"), limit("powerHigh")].join(" ")
  function limit(name) { return logic.limit(name, setting(name, undefined)) }

  function percent(share) { return Commons.I18n.formatNumber(Math.round(share * 100)) + "%" }

  function setMode(next) {
    if (next === mode || logic.mode(next) !== next) return
    var entry = { id: root.moduleName }
    for (var key in root.settings) entry[key] = root.settings[key]
    entry.mode = next
    // At once here; the saved copy comes back through the bar as the same.
    root.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function openBtop() {
    close()
    if (bar) bar.run("omarchy-launch-or-focus-tui btop")
  }

  function file(name) { return Qt.resolvedUrl(name).toString().replace(/^file:\/\//, "") }

  // ---------- The load ----------

  // The card can be open while the bar can't be seen, but not on a locked screen.
  readonly property bool locked: !!(bar && bar.sessionLocked)
  readonly property bool awake: !locked && (opened || !(underFullscreen || (bar && bar.barHidden)))

  // One that is told to stop takes a moment, and only then can the next start.
  // Its end is expected; any other is a failure.
  readonly property bool wanted: awake && !failed
  property bool stopping: false
  function stopSampler() { if (sampler.running) stopping = true }
  onWantedChanged: if (!wanted) stopSampler()
  onHighsChanged: stopSampler()

  Process {
    id: sampler
    running: root.wanted && !root.stopping
    // Builds it first if there is no build yet, or one older than the source.
    command: ["sh", "-c", 'dir=${XDG_CACHE_HOME:-$HOME/.cache}/h0pped.system-load; '
      + '[ "$dir/sampler" -nt "$1" ] || { mkdir -p "$dir" && cc -O2 -o "$dir/new.$$" "$1" -lm && mv "$dir/new.$$" "$dir/sampler"; }; '
      + 'shift; exec "$dir/sampler" "$@"', "sh", root.file("sampler.c")].concat(root.highs.split(" "))
    // It counts its samples from zero again.
    onStarted: root.changes.length = 0
    onExited: {
      if (root.stopping) Qt.callLater(function() { root.stopping = false })
      else if (root.wanted) root.fail()
    }
    stdout: SplitParser {
      onRead: function(line) {
        var sample = logic.parseSample(line)
        if (sample) root.take(sample)
      }
    }
  }

  // It only ends by itself when it couldn't be built or was killed. Old numbers
  // would pass for current ones, so they go, and it is tried again: soon at
  // first, then ever less often.
  property bool failed: false
  property int failures: 0
  function fail() {
    failed = true
    known = false
    hot = 0
    changes.length = 0
    revision++
    retry.interval = Math.min(300000, 5000 * Math.pow(2, failures++))
    retry.restart()
  }
  Timer { id: retry; onTriggered: root.failed = false }

  // Changed in place; `revision` tells the graphs.
  readonly property var changes: []
  property int revision: 0
  property double heardAt: 0

  function take(sample) {
    heardAt = Date.now()
    failures = 0
    logic.remember(changes, sample)
    // The open card has exact numbers, which the bar then shows too.
    if (opened && known) hot = sample.hot
    else show(sample)
    revision++
    if (graphShown) scroll.restart()
  }

  function show(sample) {
    cpu = sample.cpu
    mem = sample.mem
    watts = sample.watts
    hot = sample.hot
    known = true
  }

  // The sampler's count now: it goes on while there is nothing to report.
  function tick() {
    var last = changes[changes.length - 1]
    return last ? last.tick + Math.max(0, Math.round((Date.now() - heardAt) / logic.step)) : 0
  }

  // `revision` is there for bindings to depend on.
  function samples(key, revision) { return logic.samples(changes, key, tick()) }

  // Moves the graphs along between changes, until they are level all the way.
  // In the bar two samples at a time, as drawing is what costs most. The bit on
  // top keeps a change and a step from both drawing.
  readonly property bool graphShown: awake && (opened || mode === "graphs")
  onGraphShownChanged: { if (graphShown) { revision++; scroll.restart() } else scroll.stop() }
  Timer {
    id: scroll
    interval: logic.step * (root.opened ? 1 : 2) + 60
    onTriggered: {
      root.revision++
      if (logic.moving(root.changes, root.tick())) restart()
    }
  }

  // ---------- Details, for the card ----------

  property var report: logic.parseReport("")
  property var disk: null

  // Resting the pointer on the widget gets the card ready, so that a click only
  // has to show it.
  property bool expected: false
  Timer { id: rest; interval: 80; onTriggered: { panelLoader.active = true; root.expected = true } }
  Connections {
    target: button
    function onTooltipHoveredChanged() {
      if (button.tooltipHovered) rest.restart()
      else { rest.stop(); root.expected = false }
    }
  }
  onOpenedChanged: {
    if (opened) panelLoader.active = true
    // Back from the card's numbers to what the sampler takes to be showing.
    else if (changes.length > 0) show(changes[changes.length - 1])
    else known = false
  }

  readonly property bool gathering: !locked && (opened || expected)
  Process {
    id: collector
    running: root.gathering
    command: ["gawk", "-b", "-f", root.file("collect.awk")]
    stdinEnabled: true
    stdout: SplitParser {
      splitMarker: "\n.\n"
      onRead: function(data) {
        var report = logic.parseReport(data)
        root.report = report
        // The bar beside the open card shows the same exact numbers.
        if (!root.opened || report.cpu < 0) return
        root.cpu = report.cpu
        root.mem = logic.clamp(report.used / report.total)
        if (report.watts >= 0) root.watts = report.watts
        root.known = true
      }
    }
    onStarted: { write("\n"); again.restart() }
  }
  // Use is the change between two reports, so the second follows quickly.
  Timer { id: again; interval: 250; onTriggered: if (collector.running) collector.write("\n") }
  Timer { interval: logic.step; repeat: true; running: collector.running; onTriggered: collector.write("\n") }

  Process {
    running: root.opened
    command: ["df", "-k", "--output=used,size", "/"]
    stdout: StdioCollector {
      onStreamFinished: {
        var match = text.match(/(\d+)\s+(\d+)\s*$/)
        if (match) root.disk = { used: Number(match[1]), total: Number(match[2]) }
      }
    }
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property var texts: strings

  // ---------- In the bar ----------

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    fixedWidth: root.vertical ? -1 : pieces.width + Style.space(6)
    fixedHeight: root.vertical ? pieces.height + Style.space(6) : -1
    dimmed: root.failed
    tooltipText: root.failed ? strings.t("tooltip.failed") : root.hasPower
      ? strings.t("tooltip.power").arg(root.cpuText).arg(root.memText).arg(root.powText)
      : strings.t("tooltip").arg(root.cpuText).arg(root.memText)
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) root.openBtop()
      else root.toggle()
    }

    Grid {
      id: pieces
      anchors.centerIn: parent
      columns: root.vertical ? 1 : 3
      spacing: Style.space(3)
      scale: button.pressScale
      horizontalItemAlignment: Grid.AlignHCenter

      Piece { bit: 1; key: "cpu"; glyph: "󰍛"; value: root.known ? root.cpu : 0; label: root.cpuText }
      Piece { bit: 2; key: "mem"; glyph: "\uEFC5"; value: root.known ? root.mem : 0; label: root.memText }
      Piece { bit: 4; key: "pow"; glyph: "󱐋"; value: root.known ? logic.clamp(root.watts / logic.fullWatts) : 0; label: root.powText; visible: root.hasPower }
    }
  }

  component Piece: Metric {
    property string key: ""
    property int bit: 0
    look: root.mode
    samples: root.mode === "graphs" ? root.samples(key, root.revision) : []
    hot: (root.hot & bit) !== 0
    vertical: root.vertical
    foreground: button.foreground
    // Whichever of the theme's two ends stands out on the chip.
    inverse: Util.luminance(button.foreground) > 0.4 ? darkEnd : lightEnd
    fontFamily: root.fontFamily
  }
  readonly property bool darkTheme: Util.luminance(Commons.Color.background) < Util.luminance(Commons.Color.foreground)
  readonly property color darkEnd: darkTheme ? Commons.Color.background : Commons.Color.foreground
  readonly property color lightEnd: darkTheme ? Commons.Color.foreground : Commons.Color.background

  // ---------- The card ----------

  // Built when the pointer rests on the widget, or else on the first opening.
  LazyLoader {
    id: panelLoader

    KeyboardPanel {
      id: panel
      property bool ready: false
      Component.onCompleted: { ensureContent(); ready = true }

      anchorItem: button
      owner: root
      bar: root.bar
      open: root.opened && ready
      focusTarget: panel.loadedContent
      contentWidth: panel.fittedContentWidth(Style.space(320))
      contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

      // Opens and closes at once, where the kit fades and grows its card. If
      // the card can't be found, it animates like the others.
      onHeightLiveChanged: if (heightLive) heightLive = false
      onLoadedContentChanged: {
        var frame = loadedContent
        while (frame && frame.shown === undefined) frame = frame.parent
        if (!frame) return
        frame.opacity = Qt.binding(function() { return root.opened ? 1 : 0 })
        frame.transform = []
      }

      content: PanelKeyCatcher {
        implicitHeight: card.implicitHeight
        onCloseRequested: root.close()
        onTabRequested: function(direction) { root.switchPanel(direction) }
        onMoveRequested: function(dx, dy) {
          if (dx !== 0) root.setMode(logic.modes[logic.modes.indexOf(root.mode) + dx])
        }
        onTextKey: function(key) {
          if (key === "b" || key === "B") root.openBtop()
          else if (key >= "1" && key <= "3") root.setMode(logic.modes[Number(key) - 1])
        }

        Details { id: card; width: parent.width; load: root; strings: root.texts }
      }
    }
  }
}
