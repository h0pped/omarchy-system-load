import QtQuick
import qs.Commons
import qs.Commons as Commons

// As much of Omarchy's bar as the widget asks for.
QtObject {
  property color foreground: Commons.Color.foreground
  property color barForeground: Commons.Color.bar.text
  property color background: Commons.Color.background
  property color urgent: Commons.Color.urgent
  property string fontFamily: Style.font.family
  property string position: "top"
  property bool vertical: false
  property bool barHidden: false
  property bool sessionLocked: false
  property int barSize: Style.bar.sizeHorizontal
  property var activePopout: null
  property var clickTargets: []
  function showTooltip(target, text) {}
  function hideTooltip(target) {}
  function requestPopout(owner) { activePopout = owner }
  function releasePopout(owner) { activePopout = null }
}
