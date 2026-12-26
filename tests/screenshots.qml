import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// Shows the widget with made-up numbers and takes its pictures. tests/screenshots
// starts this.
ShellRoot {
  id: shell

  property var w
  property int step: 0

  // Locked, so that the helpers don't run.
  StandInBar { id: bar; sessionLocked: true }

  PanelWindow {
    id: strip
    anchors { top: true; left: true; right: true }
    implicitHeight: Style.bar.sizeHorizontal
    color: Commons.Color.bar.background
    Rectangle {
      id: frame
      x: 700
      width: host.width + Style.space(16)
      height: parent.height
      color: Commons.Color.bar.background
      Item { id: host; x: Style.space(8); width: shell.w ? shell.w.implicitWidth : 0; height: parent.height }
    }
  }

  function look(mode, hot) {
    w.settings = { mode: mode }
    w.show({ cpu: hot ? 0.94 : 0.23, mem: hot ? 0.91 : 0.64, watts: hot ? 26 : 9, hot: hot ? 7 : 0 })
  }

  function shot(item, name) {
    item.grabToImage(function(image) { image.saveToFile(Quickshell.env("SHOTS") + "/" + name + ".png") },
      Qt.size(item.width * 3, item.height * 3))
  }

  // The card: the panel's frame around what the widget built.
  function card() {
    for (var i = 0; i < w.data.length; i++) {
      var item = String(w.data[i]).indexOf("LazyLoader") >= 0 && w.data[i].item ? w.data[i].item.loadedContent : null
      while (item && item.shown === undefined) item = item.parent
      if (item) return item
    }
    return null
  }

  readonly property var steps: [
    function() {
      var component = Qt.createComponent("file://" + Quickshell.env("PLUGIN") + "/src/BarWidget.qml")
      if (component.status !== Component.Ready) throw new Error(component.errorString())
      w = component.createObject(host, { bar: bar, height: host.height })
      var cpu = [8, 6, 9, 14, 31, 58, 72, 64, 40, 22, 15, 12, 10, 18, 27, 24, 12, 9, 8, 11, 34, 49, 45, 28, 16, 12, 10, 14, 21, 26, 23]
      for (var i = 0; i < cpu.length; i++)
        w.changes.push({ tick: i + 1, cpu: cpu[i] / 100, mem: 0.58 + i * 0.002, watts: 6 + cpu[i] / 5, hot: 0 })
      w.heardAt = Date.now() + 60000
      w.revision++
      look("bars")
    },
    function() { shot(frame, "bars") },
    function() { look("numbers") }, function() { shot(frame, "numbers") },
    function() { look("graphs") }, function() { shot(frame, "graphs") },
    function() { look("numbers", true) }, function() { shot(frame, "high") },
    function() {
      look("bars")
      w.disk = { used: 48 * 1048576, total: 228 * 1048576 }
      w.report = {
        cpu: 0.23, cores: [0.41, 0.35, 0.22, 0.3, 0.12, 0.2, 0.05, 0.19],
        used: 10.2 * 1048576, total: 16 * 1048576, swapUsed: 0.4 * 1048576, swapTotal: 8 * 1048576,
        watts: 9.4, load: 1.84, down: 3482, up: 214,
        temps: [{ key: "storage", value: 41 }, { key: "battery", value: 33 }, { key: "wifi", value: 44 }],
        apps: [{ name: "firefox", cpu: 9.6, kb: 1843200 }, { name: "cc1plus", cpu: 6.2, kb: 412000 },
               { name: "Hyprland", cpu: 1.4, kb: 121000 }, { name: "nvim", cpu: 0.5, kb: 88000 }, { name: "foot", cpu: 0.2, kb: 41000 }]
      }
      w.open()
    },
    function() { shot(card(), "card") },
    function() { console.log("DONE pictures") }
  ]

  Timer {
    interval: 500
    repeat: true
    running: true
    onTriggered: {
      if (shell.step >= shell.steps.length) { Qt.quit(); return }
      try { shell.steps[shell.step++]() } catch (e) { console.log("ERROR " + e); Qt.quit() }
    }
  }
}
