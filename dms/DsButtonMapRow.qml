import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets

RowLayout {
    id: root

    property string labelText: ""
    property string currentValue: ""
    property var options: []
    property bool interactive: true

    signal valueChanged(string value)

    Layout.fillWidth: true
    spacing: 6

    StyledText {
        Layout.preferredWidth: 48
        text: root.labelText
        color: Theme.surfaceTextSecondary
        font.pixelSize: Theme.fontSizeSmall
        font.weight: Theme.fontWeightMedium
        wrapMode: Text.NoWrap
        elide: Text.ElideRight
    }

    DsSelect {
        Layout.fillWidth: true
        interactive: root.interactive
        currentValue: root.currentValue
        options: root.options
        onValueChanged: value => root.valueChanged(value)
    }
}
