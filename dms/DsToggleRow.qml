import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets

Item {
    id: root

    property string label: ""
    property bool checked: false

    signal toggled(bool checked)

    Layout.fillWidth: true
    implicitHeight: 28
    opacity: enabled ? 1 : 0.45

    MouseArea {
        anchors.left: parent.left
        anchors.right: switchControl.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        enabled: root.enabled
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.toggled(!root.checked)
    }

    StyledText {
        anchors.left: parent.left
        anchors.right: switchControl.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        color: Theme.surfaceTextMedium
        font.pixelSize: Theme.fontSizeSmall + 1
        font.weight: Theme.fontWeightMedium
        wrapMode: Text.NoWrap
        elide: Text.ElideRight
    }

    DsSwitch {
        id: switchControl
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        checked: root.checked
        enabled: root.enabled
        accessibleName: root.label
        onToggled: checked => root.toggled(checked)
    }
}
