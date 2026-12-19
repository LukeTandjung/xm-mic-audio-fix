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
    implicitHeight: 58
    radius: 14
    color: root.active
        ? Theme.withAlpha(root.accentColor, 0.16)
        : mouseArea.containsMouse && root.interactive
            ? Theme.withAlpha(Theme.surfaceText, 0.05)
            : Theme.background
    border.width: 1
    border.color: root.active ? root.accentColor : Theme.withAlpha(Theme.outline, 0.24)
    opacity: root.interactive ? 1 : 0.55

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 10

        DankIcon {
            name: root.iconName
            size: 20
            color: root.active ? root.accentColor : Theme.surfaceTextSecondary
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            StyledText {
                Layout.fillWidth: true
                text: root.title
                color: root.active ? Theme.surfaceText : Theme.surfaceTextMedium
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Theme.fontWeightMedium
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                text: root.subtitle
                color: root.active ? Theme.surfaceTextSecondary : Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall - 1
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
            }
        }

        DankSpinner {
            visible: root.busy
            running: root.busy
            size: 16
            color: root.accentColor
        }

        StyledRect {
            visible: !root.busy
            width: 16
            height: 16
            radius: 8
            color: root.active ? root.accentColor : "transparent"
            border.width: root.active ? 0 : 1
            border.color: Theme.outline

            DankIcon {
                visible: root.active
                anchors.centerIn: parent
                name: "check"
                size: 11
                color: Theme.primaryText
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.interactive
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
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
