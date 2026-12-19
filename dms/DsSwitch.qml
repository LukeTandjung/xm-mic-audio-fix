import QtQuick
import qs.Common
import qs.Widgets

Item {
    id: root

    property bool checked: false
    property string accessibleName: ""

    signal toggled(bool checked)

    implicitWidth: 36
    implicitHeight: 20
    opacity: enabled ? 1 : 0.45
    activeFocusOnTab: enabled

    StyledRect {
        anchors.fill: parent
        radius: 10
        color: root.checked ? Theme.primary : Theme.withAlpha(Theme.outline, 0.55)

        Behavior on color {
            ColorAnimation {
                duration: 140
                easing.type: Easing.OutCubic
            }
        }
    }

    StyledRect {
        width: 16
        height: 16
        radius: 8
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? 18 : 2
        color: root.checked ? Theme.primaryText : Theme.withAlpha(Theme.surfaceText, 0.65)

        Behavior on x {
            NumberAnimation {
                duration: 140
                easing.type: Easing.OutCubic
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.enabled
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.toggled(!root.checked)
    }

    Accessible.role: Accessible.CheckBox
    Accessible.name: root.accessibleName
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            root.toggled(!root.checked);
            event.accepted = true;
        }
    }
}
