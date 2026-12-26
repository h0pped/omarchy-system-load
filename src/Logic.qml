import QtQuick

// Everything that needs no interface: reading what the helpers report, and the
// history behind the graphs.
QtObject {
  readonly property var modes: ["bars", "numbers", "graphs"]
  readonly property int step: 2000        // ms between two samples, as in sampler.c
  readonly property int capacity: 31      // a minute of history
  property real fullWatts: 30             // what a full power level stands for

  function mode(value) {
    return modes.indexOf(value) < 0 ? modes[0] : value
  }

  // The numbers that can be set, as listed in manifest.json too: what each is
  // without a setting, and how far it can go.
  readonly property var limits: ({
    cpuHigh: [85, 10, 100],
    memoryHigh: [88, 10, 100],
    powerHigh: [24, 2, 1000],
    powerFull: [30, 5, 1000]
  })

  // A setting may be a number or, from `omarchy bar set`, the text of one.
  function limit(name, value) {
    var range = limits[name], n = parseFloat(value)
    return isFinite(n) ? Math.min(range[2], Math.max(range[1], n)) : range[0]
  }

  function clamp(value) {
    return value > 0 ? (value < 1 ? value : 1) : 0
  }

  function number(text) {
    var n = parseFloat(text)
    return isFinite(n) ? n : -1
  }

  // One line of sampler.c, or null if it isn't one.
  function parseSample(line) {
    var f = line.split(" ")
    if (f.length !== 5) return null
    var out = { tick: Number(f[0]), cpu: Number(f[1]) / 100, mem: Number(f[2]) / 100, watts: Number(f[3]), hot: Number(f[4]) }
    return isFinite(out.tick + out.cpu + out.mem + out.watts + out.hot) ? out : null
  }

  // The history is a list of changes, as that is all the sampler reports: each
  // one holds until the next. Drops those that no longer reach into the minute.
  function remember(changes, change) {
    var last = changes[changes.length - 1]
    if (last && last.tick >= change.tick) changes.pop()
    changes.push(change)
    while (changes.length > 1 && changes[1].tick <= change.tick - capacity) changes.shift()
  }

  // The minute up to `tick` as shares of the whole, oldest first.
  function samples(changes, key, tick) {
    var out = [], at = 0
    if (changes.length === 0) return out
    for (var t = Math.max(changes[0].tick, tick - capacity + 1); t <= tick; t++) {
      while (at + 1 < changes.length && changes[at + 1].tick <= t) at++
      out.push(key === "pow" ? clamp(changes[at].watts / fullWatts) : clamp(changes[at][key]))
    }
    return out
  }

  // Whether a graph still has something to move: once it is a flat line all the
  // way, it would look the same after every step.
  function moving(changes, tick) {
    return changes.length > 0 && changes[changes.length - 1].tick > tick - capacity
  }

  // One report of collect.awk: tab separated lines, the first field its kind.
  function parseReport(text) {
    var out = { cpu: -1, cores: [], used: 0, total: 0, swapUsed: 0, swapTotal: 0, watts: -1,
                load: -1, down: -1, up: -1, temps: [], apps: [] }
    var lines = text.split("\n")
    for (var i = 0; i < lines.length; i++) {
      var f = lines[i].split("\t")
      switch (f[0]) {
      case "cpu":
        out.cpu = clamp(number(f[1]) / 100)
        for (var c = 2; c < f.length && c < 130; c++) out.cores.push(clamp(number(f[c]) / 100))
        break
      case "mem":
        if (f.length === 5) { out.used = number(f[1]); out.total = number(f[2]); out.swapUsed = number(f[3]); out.swapTotal = number(f[4]) }
        break
      case "pow": out.watts = number(f[1]); break
      case "load": out.load = number(f[1]); break
      case "net": out.down = number(f[1]); out.up = number(f[2]); break
      case "temp":
        if (f.length === 3 && out.temps.length < 4) out.temps.push({ key: f[1], value: number(f[2]) })
        break
      case "app":
        if (f.length === 4 && out.apps.length < 5) out.apps.push({ name: f[1].substring(0, 40), cpu: number(f[2]), kb: number(f[3]) })
        break
      }
    }
    return out
  }

  // How many to put in a row for even rows of at most `most`.
  function perRow(count, most) {
    return count <= most ? Math.max(1, count) : Math.ceil(count / Math.ceil(count / most))
  }

  // "12.3 MB" from kB, as a number and its unit.
  function size(kb) {
    if (kb >= 1048576) return { value: kb / 1048576, decimals: 1, unit: "GB" }
    if (kb >= 1024) return { value: kb / 1024, decimals: kb < 10240 ? 1 : 0, unit: "MB" }
    return { value: kb, decimals: 0, unit: "KB" }
  }
}
