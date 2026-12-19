import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets

RowLayout {
    id: root

    property string keyText: ""
    property string label: ""

    Layout.fillWidth: true
    spacing: 6

    StyledRect {
        Layout.preferredWidth: 22
        Layout.preferredHeight: 22
        radius: 6
        color: Theme.surface
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.35)

        StyledText {
            anchors.centerIn: parent
            text: root.keyText
            color: Theme.surfaceText
            font.pixelSize: Theme.fontSizeSmall - 1
            font.weight: Theme.fontWeightBold
            wrapMode: Text.NoWrap
        }
    }

    StyledText {
        Layout.fillWidth: true
        text: root.label
        color: Theme.surfaceTextSecondary
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.NoWrap
        elide: Text.ElideRight
    }
}
