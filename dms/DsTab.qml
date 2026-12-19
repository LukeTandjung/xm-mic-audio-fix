import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets

StyledRect {
    id: root

    property string label: ""
    property string iconName: ""
    property bool active: false

    signal clicked()

    Layout.fillWidth: true
    implicitHeight: 34
    radius: 9
    color: root.active
        ? Theme.primary
        : mouseArea.containsMouse
            ? Theme.withAlpha(Theme.surfaceText, 0.06)
            : "transparent"
    scale: mouseArea.pressed && root.enabled ? 0.985 : 1

    Behavior on scale {
        NumberAnimation {
            duration: 120
            easing.type: Easing.OutCubic
        }
    }

    Row {
        anchors.centerIn: parent
        spacing: 8

        DankIcon {
            name: root.iconName
            size: 18
            color: root.active ? Theme.primaryText : Theme.surfaceTextSecondary
        }

        StyledText {
            text: root.label
            color: root.active ? Theme.primaryText : Theme.surfaceTextMedium
            font.pixelSize: Theme.fontSizeMedium
            font.weight: root.active ? Theme.fontWeightBold : Theme.fontWeightMedium
            wrapMode: Text.NoWrap
        }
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
    Accessible.name: root.label
    activeFocusOnTab: root.enabled
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            root.clicked();
            event.accepted = true;
        }
    }
}
