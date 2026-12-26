import QtQuick
import qs.Commons
import qs.Ui

// One metric in the bar: its icon, then a level, a number or a graph. Only the
// look in use exists. Under high load the whole piece turns into a filled
// chip, which shows in every theme, black and white ones included.
Rectangle {
  id: root

  property string look: "bars"
  property string glyph: ""
  property real value: 0
  property string label: ""
  property var samples: []
  property bool hot: false
  property bool vertical: false
  property color foreground: "white"
  property color inverse: "black"
  property string fontFamily: ""

  readonly property color ink: hot ? inverse : foreground
  readonly property int tall: Style.space(12)

  implicitWidth: row.width + Style.space(6)
  implicitHeight: vertical ? row.height + Style.space(6) : Style.space(17)
  radius: Style.space(4)
  color: hot ? foreground : "transparent"

  Grid {
    id: row
    anchors.centerIn: parent
    columns: root.vertical ? 1 : 2
    spacing: Style.space(root.vertical ? 2 : 4)
    horizontalItemAlignment: Grid.AlignHCenter
    verticalItemAlignment: Grid.AlignVCenter

    // As wide as the icon is drawn, so a narrow one leaves no gap beside it.
    Item {
      width: Math.ceil(icon.paintedWidth)
      height: root.tall
      OpticalGlyph {
        id: icon
        anchors.centerIn: parent
        width: Style.bar.iconCanvas - Style.space(2)
        height: root.tall
        text: root.glyph
        fontFamily: root.fontFamily
        fontSize: Style.bar.iconFont
        paintedSize: width
        color: root.ink
      }
    }

    Loader {
      sourceComponent: root.look === "numbers" ? number : root.look === "graphs" ? graph : level
    }
  }

  Component {
    id: level
    Rectangle {
      implicitWidth: Style.space(3)
      implicitHeight: root.tall
      radius: width / 2
      color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.26)

      Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        // In half pixels: a change too small to see doesn't redraw the bar.
        height: Math.max(1, Math.round(root.value * parent.height * 2) / 2)
        radius: Math.min(width, height) / 2
        color: root.ink
      }
    }
  }

  Component {
    id: number
    Text {
      textFormat: Text.PlainText
      text: root.label
      color: root.ink
      font.family: root.fontFamily
      font.pixelSize: root.vertical ? Style.font.caption : Style.font.bodySmall
      renderType: Text.NativeRendering
    }
  }

  Component {
    id: graph
    Graph {
      width: Style.space(root.vertical ? 20 : 26)
      height: root.tall
      samples: root.samples
      color: root.ink
    }
  }
}
