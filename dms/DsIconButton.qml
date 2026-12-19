import QtQuick
import qs.Common
import qs.Widgets

StyledRect {
    id: root

    property string iconName: ""
    property int iconSize: 20
    property int buttonSize: 40
    property real buttonRadius: 10
    property color foreground: Theme.surfaceTextSecondary
    property color background: Theme.background
    property color borderColor: Theme.withAlpha(Theme.outline, 0.24)
    property string tooltipText: ""

    signal clicked()

    implicitWidth: root.buttonSize
    implicitHeight: root.buttonSize
    radius: root.buttonRadius
    color: root.background
    border.width: root.borderColor.a > 0 ? 1 : 0
    border.color: root.borderColor
    opacity: enabled ? 1 : 0.45
    scale: mouseArea.pressed && enabled ? 0.97 : 1

    Behavior on scale {
        NumberAnimation {
            duration: 120
            easing.type: Easing.OutCubic
        }
    }

    StyledRect {
        anchors.fill: parent
        radius: root.radius
        color: Theme.withAlpha(Theme.surfaceText, 0.06)
        visible: mouseArea.containsMouse && root.enabled
    }

    DankIcon {
        anchors.centerIn: parent
        name: root.iconName
        size: root.iconSize
        color: root.foreground
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }

    Accessible.role: Accessible.Button
    Accessible.name: root.tooltipText.length > 0 ? root.tooltipText : root.iconName
    activeFocusOnTab: root.enabled
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            root.clicked();
            event.accepted = true;
        }
    }
}
