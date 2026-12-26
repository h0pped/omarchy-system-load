import QtQuick

// The last minute of one metric, newest on the right, a column for each sample.
// Plain rectangles on purpose: a drawn curve is built anew at every step, while
// here only the columns whose height changes cost anything.
Item {
  id: root

  property var samples: []
  property int capacity: 31
  property color color: "white"
  property real gap: 0

  Repeater {
    model: root.capacity
    Rectangle {
      required property int index
      readonly property int at: root.samples.length - root.capacity + index
      x: index * (root.width + root.gap) / root.capacity
      width: (root.width + root.gap) / root.capacity - root.gap
      height: at < 0 ? 0 : Math.max(1, Math.round(root.samples[at] * root.height * 2) / 2)
      y: root.height - height
      color: root.color
      antialiasing: false
    }
  }
}
