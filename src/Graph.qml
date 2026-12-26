import QtQuick
import QtQuick.Window

// The last minute of one metric, newest on the right, a column for each sample.
// Plain rectangles on purpose: a drawn curve is built anew at every step, while
// here only the columns whose height changes cost anything.
Item {
  id: root

  property var samples: []
  property int capacity: 31
  property color color: "white"
  property real gap: 0
  property real pixelRatio: Screen.devicePixelRatio

  // A column narrower than a pixel may not be drawn at all, so where there is no
  // room for every sample, neighbours share one and the highest of them shows.
  readonly property int columns: Math.max(1, Math.min(capacity, Math.floor((width + gap) / (gap + 1 / pixelRatio) + 0.001)))

  // The height of a column as a share, or -1 before the first sample.
  function level(column) {
    var before = samples.length - capacity, top = -1
    var end = Math.floor((column + 1) * capacity / columns)
    for (var i = Math.floor(column * capacity / columns); i < end; i++)
      if (before + i >= 0) top = Math.max(top, samples[before + i])
    return top
  }

  Repeater {
    model: root.columns
    Rectangle {
      required property int index
      readonly property real level: root.level(index)
      x: index * (root.width + root.gap) / root.columns
      width: (root.width + root.gap) / root.columns - root.gap
      height: level < 0 ? 0 : Math.max(1, Math.round(level * root.height * 2) / 2)
      y: root.height - height
      color: root.color
      antialiasing: false
    }
  }
}
