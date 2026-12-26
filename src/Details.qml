import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// What the card shows. Its numbers come from collect.awk, so it is still while
// closed.
Column {
  id: root

  required property var load
  required property var strings

  readonly property color foreground: Commons.Color.popups.text
  readonly property string fontFamily: load.fontFamily
  readonly property var report: load.report

  spacing: Style.space(12)

  function number(value, decimals) { return Commons.I18n.formatNumber(value, decimals) }
  function ofGb(used, total) {
    return strings.t("ofGb").arg(number(used / 1048576, 1)).arg(number(total / 1048576, total >= 104857600 ? 0 : 1))
  }
  function amount(kb) {
    if (kb < 0) return "–"
    var size = root.load.logic.size(kb)
    return number(size.value, size.decimals) + " " + size.unit
  }

  // ---------- CPU ----------
  Column {
    width: parent.width
    spacing: Style.space(6)

    Heading { label: root.strings.t("cpu"); value: root.load.cpuText }

    Graph {
      width: parent.width
      height: Style.space(36)
      samples: root.load.opened ? root.load.samples("cpu", root.load.revision) : []
      color: root.foreground
      gap: Style.space(2)
    }

    // One level for each core, in even rows of at most sixteen.
    Grid {
      id: coreGrid
      width: parent.width
      spacing: Style.space(4)
      columns: root.load.logic.perRow(root.report.cores.length, 16)

      Repeater {
        model: root.report.cores.length
        Track {
          required property int index
          width: (coreGrid.width - coreGrid.spacing * (coreGrid.columns - 1)) / coreGrid.columns
          value: root.report.cores[index] || 0
        }
      }
      // Keeps the height until the first reading.
      Track { visible: root.report.cores.length === 0; width: coreGrid.width; value: 0 }
    }
  }

  // ---------- Memory ----------
  Column {
    width: parent.width
    spacing: Style.space(6)

    Heading { label: root.strings.t("memory"); value: root.report.total > 0 ? root.ofGb(root.report.used, root.report.total) : "–" }
    Track { width: parent.width; value: root.load.mem }
  }

  // ---------- Power ----------
  Column {
    visible: root.load.hasPower
    width: parent.width
    spacing: Style.space(6)

    Heading { label: root.strings.t("power"); value: root.number(root.load.watts, 1) + " W" }
    Track { width: parent.width; value: root.load.logic.clamp(root.load.watts / root.load.logic.fullWatts) }
  }

  PanelSeparator { foreground: root.foreground }

  // ---------- The rest ----------
  Column {
    width: parent.width
    spacing: Style.spacing.labelGap

    Pair { label: root.strings.t("load"); value: root.report.load < 0 ? "–" : root.number(root.report.load, 2) }
    Pair {
      visible: root.report.swapTotal > 0
      label: root.strings.t("swap")
      value: root.ofGb(root.report.swapUsed, root.report.swapTotal)
    }
    Pair { label: root.strings.t("disk"); value: root.load.disk ? root.ofGb(root.load.disk.used, root.load.disk.total) : "–" }
    Pair { label: root.strings.t("download"); value: root.report.down < 0 ? "–" : root.amount(root.report.down) + "/s" }
    Pair { label: root.strings.t("upload"); value: root.report.up < 0 ? "–" : root.amount(root.report.up) + "/s" }
    Repeater {
      model: root.report.temps.length
      Pair {
        required property int index
        readonly property var temp: root.report.temps[index]
        label: temp ? root.strings.t("temp." + temp.key) : ""
        value: temp ? root.number(Math.round(temp.value)) + " °C" : ""
      }
    }
  }

  PanelSeparator { foreground: root.foreground }

  // ---------- Busiest apps ----------
  Column {
    width: parent.width
    spacing: Style.spacing.labelGap

    PanelSectionHeader { text: root.strings.t("busiest"); foreground: root.foreground; fontFamily: root.fontFamily }

    // Always five rows, so the card opens at its full height.
    Repeater {
      model: 5
      Item {
        id: appRow
        required property int index
        readonly property var app: root.report.apps[index] || null
        width: root.width
        implicitHeight: appName.implicitHeight

        Line {
          id: appName
          anchors.left: parent.left
          anchors.right: appCpu.left
          elide: Text.ElideRight
          horizontalAlignment: Text.AlignLeft
          text: appRow.app ? appRow.app.name : ""
        }
        Line {
          id: appCpu
          anchors.right: appMemory.left
          width: Style.space(56)
          horizontalAlignment: Text.AlignRight
          text: !appRow.app ? "" : appRow.app.cpu < 0 ? "–" : root.number(appRow.app.cpu, 1) + "%"
        }
        Line {
          id: appMemory
          anchors.right: parent.right
          width: Style.space(72)
          horizontalAlignment: Text.AlignRight
          opacity: 0.6
          // Kernel threads have no memory of their own.
          text: !appRow.app ? "" : appRow.app.kb > 0 ? root.amount(appRow.app.kb) : "–"
        }
      }
    }
  }

  PanelSeparator { foreground: root.foreground }

  // ---------- The look in the bar ----------
  Column {
    width: parent.width
    spacing: Style.space(8)

    PanelSectionHeader { text: root.strings.t("show"); foreground: root.foreground; fontFamily: root.fontFamily }

    Row {
      id: picker
      width: parent.width
      spacing: Style.space(6)

      Repeater {
        model: root.load.logic.modes
        Button {
          required property string modelData
          width: (picker.width - picker.spacing * 2) / 3
          text: root.strings.t("mode." + modelData)
          fontSize: Style.font.bodySmall
          foreground: root.foreground
          fontFamily: root.fontFamily
          bordered: true
          active: root.load.mode === modelData
          onClicked: root.load.setMode(modelData)
        }
      }
    }

    Line {
      width: parent.width
      horizontalAlignment: Text.AlignLeft
      wrapMode: Text.Wrap
      opacity: 0.6
      font.pixelSize: Style.font.caption
      text: root.strings.t("hints")
    }
  }

  component Line: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
  }

  component Pair: Item {
    property string label: ""
    property string value: ""
    width: root.width
    implicitHeight: pairLabel.implicitHeight
    Line { id: pairLabel; anchors.left: parent.left; opacity: 0.6; text: parent.label }
    Line { anchors.right: parent.right; text: parent.value }
  }

  component Heading: Item {
    property string label: ""
    property string value: ""
    width: root.width
    implicitHeight: headValue.implicitHeight
    Line { anchors.left: parent.left; anchors.baseline: headValue.baseline; text: parent.label }
    Line { id: headValue; anchors.right: parent.right; font.pixelSize: Style.font.subtitle; font.bold: true; text: parent.value }
  }

  component Track: Rectangle {
    property real value: 0
    height: Style.space(5)
    radius: height / 2
    color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.16)
    Rectangle {
      anchors.left: parent.left
      height: parent.height
      width: Math.round(parent.width * parent.value)
      radius: height / 2
      color: root.foreground
    }
  }
}
