import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons

// The real widget, through what the bar can put it through. tests/run starts it.
ShellRoot {
  id: shell

  property var w
  property int step: 0
  property int seen: 0

  function check(name, actual, expected) {
    var a = JSON.stringify(actual), e = JSON.stringify(expected)
    console.log(a === e ? "PASS " + name : "FAIL " + name + ": got " + a + ", expected " + e)
  }
  function sample(tick, percent, hot) { return { tick: tick, cpu: percent / 100, mem: 0.01, watts: 1, hot: hot } }

  StandInBar { id: bar }
  PanelWindow {
    anchors { top: true; left: true; right: true }
    implicitHeight: Style.bar.sizeHorizontal
    Item { id: host; anchors.fill: parent }
  }

  readonly property var suites: ({
    states: [
      function() {}, function() {},
      function() {
        check("the sampler was built and speaks", [w.known, w.failed, w.changes.length > 0], [true, false, true])
        check("nothing is gathered for a closed card", w.gathering, false)
        w.take(sample(100000, 1, 1))
        w.settings = { mode: "numbers", cpuHigh: "95", powerFull: 60 }
        check("settings reach the sampler and the levels", [w.highs, w.logic.fullWatts], ["95 88 24", 60])
      },
      function() {},
      function() {
        check("the sampler starts over with new limits", [w.known, w.failures, w.changes[0].tick < 100], [true, 0, true])
        w.take(sample(100000, 1, 1))
        bar.sessionLocked = true
        bar.sessionLocked = false
      },
      function() {},
      function() {
        check("a quick lock and unlock is no failure", [w.known, w.failures, w.changes[0].tick < 100], [true, 0, true])
        w.open()
      },
      function() {}, function() {},
      function() {
        check("the open card has its report", [w.report.apps.length, w.report.total > 0], [5, true])
        w.cpu = 0.5
        w.take(sample(100000, 1, 1))
        check("the sampler leaves the open card's numbers alone", [w.cpu, w.hot], [0.5, 1])
        bar.sessionLocked = true
        check("nothing runs on a locked screen, card open or not", [w.opened, w.awake, w.gathering], [true, false, false])
        bar.sessionLocked = false
        check("it goes on after unlocking", [w.awake, w.gathering], [true, true])
        w.close()
        check("closing goes back to the sampler's numbers", w.cpu, 0.01)
        bar.sessionLocked = true
      },
      function() { bar.sessionLocked = false; w.underFullscreen = true; check("it rests under a fullscreen window", w.awake, false) },
      function() { w.open(); check("an open card wakes it there", [w.awake, w.graphShown], [true, true]) },
      function() {}, function() {},
      function() {
        check("its graph gets samples", w.changes.length > 0 && w.changes[0].tick < 100, true)
        w.close()
        check("and it rests again", [w.awake, w.graphShown], [false, false])
        w.show({ cpu: 0.2, mem: 0.6, watts: -1, hot: 0 })
        check("without watts there is no power", w.hasPower, false)
        w.settings = { mode: "bars" }
        bar.vertical = true
        check("it stands up in a vertical bar", [w.vertical, w.implicitHeight > 1.5 * w.implicitWidth], [true, true])
      }
    ],
    broken: [
      function() {}, function() {},
      function() {
        check("a sampler that can't start is no 0%", [w.failed, w.known, w.cpuText, w.memText], [true, false, "–", "–"])
        seen = w.failures
      },
      function() {}, function() {}, function() {}, function() {}, function() {}, function() {}, function() {}, function() {}, function() {}, function() {},
      function() { check("it is tried again", w.failures, seen + 1) }
    ]
  })

  Component.onCompleted: {
    var component = Qt.createComponent("file://" + Quickshell.env("PLUGIN") + "/src/BarWidget.qml")
    if (component.status !== Component.Ready) { console.log("ERROR " + component.errorString()); return }
    w = component.createObject(host, { bar: bar, height: host.height })
  }

  Timer {
    interval: 500
    repeat: true
    running: true
    onTriggered: {
      var steps = shell.suites[Quickshell.env("SUITE")]
      if (shell.step >= steps.length) { console.log("DONE all steps"); Qt.quit(); return }
      try { steps[shell.step++]() } catch (e) { console.log("ERROR " + e); Qt.quit() }
    }
  }
}
