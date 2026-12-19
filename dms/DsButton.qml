import QtQuick
import qs.Common
import qs.Widgets

StyledRect {
    id: root

    property string text: ""
    property string iconName: ""
    property int iconSize: 16
    property int buttonHeight: 40
    property real buttonRadius: 10
    property color backgroundColor: Theme.background
    property color textColor: Theme.surfaceText
    property color borderColor: "transparent"
    property int fontSize: Theme.fontSizeSmall + 1
    property int fontWeight: Theme.fontWeightMedium
    property real horizontalPadding: 12
    property bool busy: false
    property string accessibleName: text

    signal clicked()

    implicitWidth: content.implicitWidth + root.horizontalPadding * 2
    implicitHeight: root.buttonHeight
    radius: root.buttonRadius
    color: root.backgroundColor
    border.width: root.borderColor.a > 0 ? 1 : 0
    border.color: root.borderColor
    opacity: enabled ? 1 : 0.45
    scale: mouseArea.pressed && enabled && !root.busy ? 0.97 : 1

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
        visible: mouseArea.containsMouse && root.enabled && !root.busy
    }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 7

        DankSpinner {
            visible: root.busy
            running: root.busy
            size: root.iconSize
            color: root.textColor
        }

        DankIcon {
            visible: !root.busy && root.iconName.length > 0
            name: root.iconName
            size: root.iconSize
            color: root.textColor
        }

        StyledText {
            visible: root.text.length > 0
            text: root.text
            color: root.textColor
            font.pixelSize: root.fontSize
            font.weight: root.fontWeight
            wrapMode: Text.NoWrap
            verticalAlignment: Text.AlignVCenter
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled && !root.busy
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }

    Accessible.role: Accessible.Button
    Accessible.name: root.accessibleName.length > 0 ? root.accessibleName : root.iconName
    activeFocusOnTab: root.enabled
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            root.clicked();
            event.accepted = true;
        }
    }
}
