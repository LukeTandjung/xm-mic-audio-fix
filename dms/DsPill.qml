import QtQuick
import qs.Common
import qs.Widgets

StyledRect {
    id: root

    property string text: ""
    property string iconName: ""
    property color foreground: Theme.surfaceTextSecondary
    property color background: Theme.withAlpha(Theme.outline, 0.22)
    property color iconColor: foreground
    property int fontSize: Theme.fontSizeSmall - 1
    property int fontWeight: Theme.fontWeightMedium
    property int iconSize: 13
    property int verticalSize: 24

    implicitWidth: content.implicitWidth + (root.iconName.length > 0 ? 16 : 18)
    implicitHeight: root.verticalSize
    radius: height / 2
    color: root.background

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 4

        DankIcon {
            visible: root.iconName.length > 0
            name: root.iconName
            size: root.iconSize
            color: root.iconColor
        }

        StyledText {
            text: root.text
            color: root.foreground
            font.pixelSize: root.fontSize
            font.weight: root.fontWeight
            wrapMode: Text.NoWrap
        }
    }
}
