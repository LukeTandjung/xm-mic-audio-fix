import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets

StyledRect {
    id: root

    default property alias content: body.data
    property real padding: 12
    property real contentSpacing: 8
    property color cardColor: Theme.background
    property color cardBorderColor: Theme.withAlpha(Theme.outline, 0.24)

    Layout.fillWidth: true
    implicitHeight: body.implicitHeight + root.padding * 2
    radius: 14
    color: root.cardColor
    border.width: 1
    border.color: root.cardBorderColor

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.padding
        spacing: root.contentSpacing
    }
}
