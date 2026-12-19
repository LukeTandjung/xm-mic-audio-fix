import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets

Item {
    id: root

    property string label: ""
    property string currentValue: ""
    property var options: []
    property bool interactive: true

    signal valueChanged(string value)

    implicitHeight: row.implicitHeight

    RowLayout {
        id: row
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Theme.spacingM

        StyledText {
            Layout.fillWidth: true
            text: root.label
            color: root.interactive ? Theme.surfaceText : Theme.onSurface_38
            font.pixelSize: Theme.fontSizeMedium
            elide: Text.ElideRight
        }

        DankDropdown {
            Layout.preferredWidth: 168
            compactMode: true
            enabled: root.interactive
            currentValue: root.currentValue
            options: root.options
            onValueChanged: value => root.valueChanged(value)
        }
    }
}
