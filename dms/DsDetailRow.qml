import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets

RowLayout {
    id: root

    property string labelText: ""
    property string valueText: ""

    Layout.fillWidth: true
    implicitHeight: 32
    spacing: 8

    StyledText {
        Layout.fillWidth: true
        text: root.labelText
        color: Theme.surfaceTextSecondary
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.NoWrap
        elide: Text.ElideRight
    }

    StyledText {
        text: root.valueText
        color: Theme.surfaceText
        font.pixelSize: Theme.fontSizeSmall
        font.weight: Theme.fontWeightMedium
        wrapMode: Text.NoWrap
        elide: Text.ElideRight
    }
}
