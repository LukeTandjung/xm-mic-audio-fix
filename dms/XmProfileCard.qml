import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets

StyledRect {
    id: root

    property string title: ""
    property string subtitle: ""
    property string iconName: ""
    property bool active: false
    property bool busy: false
    property bool interactive: true
    property color accentColor: Theme.primary

    signal clicked()

    Layout.fillWidth: true
    implicitHeight: 74
    radius: Theme.cornerRadius
    color: mouseArea.containsMouse ? Theme.surfaceHover : active ? Theme.primaryBackground : Theme.surfaceContainerHigh
    border.width: active ? 2 : 0
    border.color: root.accentColor
    opacity: interactive ? 1 : 0.55

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Theme.spacingM
        anchors.rightMargin: Theme.spacingM
        spacing: Theme.spacingM

        DankIcon {
            name: root.iconName
            size: Theme.iconSizeLarge
            color: root.active ? root.accentColor : Theme.surfaceVariantText
        }

        Column {
            Layout.fillWidth: true
            spacing: Theme.spacingXS

            StyledText {
                text: root.title
                color: root.active ? root.accentColor : Theme.surfaceText
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightMedium
            }
            StyledText {
                text: root.subtitle
                color: root.active ? root.accentColor : Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        DankSpinner {
            visible: root.busy
            running: root.busy
            size: Theme.iconSize
            color: root.accentColor
        }
        StyledRect {
            visible: root.active && !root.busy
            width: 24
            height: 24
            radius: 12
            color: root.accentColor

            DankIcon {
                anchors.centerIn: parent
                name: "check"
                size: 16
                color: Theme.primaryText
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        enabled: root.interactive
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    Accessible.role: Accessible.Button
    Accessible.name: root.title + ", " + root.subtitle
    activeFocusOnTab: root.interactive
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            root.clicked();
            event.accepted = true;
        }
    }
}
