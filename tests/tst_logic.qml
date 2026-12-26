import QtQuick
import QtTest
import "../src"

// Reading the helpers' reports and the history behind the graphs, without any
// interface.
TestCase {
  id: test
  name: "logic"

  Logic { id: logic }

  function same(actual, expected) { compare(JSON.stringify(actual), JSON.stringify(expected)) }
  function change(tick, cpu) { return { tick: tick, cpu: cpu, mem: 0.5, watts: 15, hot: 0 } }

  function test_falls_back_to_bars() {
    same(["bars", "numbers", "graphs", "x", undefined, null, 3].map(logic.mode),
      ["bars", "numbers", "graphs", "bars", "bars", "bars", "bars"])
  }

  function test_reads_a_sample() {
    same(logic.parseSample("7 23 70 9 5"), { tick: 7, cpu: 0.23, mem: 0.7, watts: 9, hot: 5 })
    same(logic.parseSample("1 0 0 -1 0").watts, -1)
    var bad = ["", "7 23 70 9", "7 23 70 9 5 1", "a b c d e", "sh: cc: not found"]
    bad.forEach(function(line) { verify(logic.parseSample(line) === null, line) })
  }

  function test_a_change_holds_until_the_next() {
    var changes = []
    logic.remember(changes, change(1, 0.1))
    logic.remember(changes, change(4, 0.6))
    same(logic.samples(changes, "cpu", 6), [0.1, 0.1, 0.1, 0.6, 0.6, 0.6])
    same(logic.samples(changes, "pow", 2), [0.5, 0.5])
    same(logic.samples([], "cpu", 6), [])
  }

  function test_keeps_a_minute() {
    var changes = []
    for (var t = 1; t <= 500; t++) logic.remember(changes, change(t, t / 1000))
    verify(changes.length <= logic.capacity + 1)
    var minute = logic.samples(changes, "cpu", 500)
    same([minute.length, minute[0], minute[30]], [31, 0.47, 0.5])
    // The one that began long ago still counts while nothing replaced it.
    same(logic.samples([change(1, 0.3)], "cpu", 900), Array(31).fill(0.3))
  }

  function test_a_repeated_tick_replaces() {
    var changes = []
    logic.remember(changes, change(3, 0.1))
    logic.remember(changes, change(3, 0.2))
    same(changes.length, 1)
    same(changes[0].cpu, 0.2)
  }

  function test_graphs_rest_once_level() {
    verify(!logic.moving([], 5))
    verify(logic.moving([change(10, 0.1)], 40))
    verify(!logic.moving([change(10, 0.1)], 41))
  }

  function test_reads_a_report() {
    var report = logic.parseReport("cpu\t12.5\t25\t0\nmem\t5\t10\t1\t2\npow\t8.5\nload\t1.5\nnet\t3\t4\ntemp\tstorage\t45\n"
      + "app\t<img src=x>\t5\t100\napp\tbroken\n" + "app\ta\t1\t1\n".repeat(9) + "junk\n")
    same([report.cpu, report.cores, report.used, report.total, report.swapUsed, report.swapTotal],
      [0.125, [0.25, 0], 5, 10, 1, 2])
    same([report.watts, report.load, report.down, report.up, report.temps.length], [8.5, 1.5, 3, 4, 1])
    same([report.apps.length, report.apps[0].name], [5, "<img src=x>"])
    same(logic.parseReport("").load, -1)
  }

  function test_sizes() {
    same(logic.size(512), { value: 512, decimals: 0, unit: "KB" })
    same(logic.size(5120), { value: 5, decimals: 1, unit: "MB" })
    same(logic.size(2097152), { value: 2, decimals: 1, unit: "GB" })
  }
}
