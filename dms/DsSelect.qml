import QtQuick
import qs.Common
import qs.Widgets

FocusScope {
    id: root

    property string currentValue: ""
    property var options: []
    property bool interactive: true

    signal valueChanged(string value)

    implicitWidth: 120
    implicitHeight: 34
    opacity: root.interactive ? 1 : 0.45
    activeFocusOnTab: root.interactive

    StyledRect {
        anchors.fill: parent
        radius: 10
        color: Theme.surface
        border.width: 1
        border.color: dropdown.menuOpen || root.activeFocus
            ? Theme.primary
            : triggerMouse.containsMouse
                ? Theme.withAlpha(Theme.outline, 0.55)
                : Theme.withAlpha(Theme.outline, 0.35)

        Behavior on border.color {
            ColorAnimation {
                duration: 140
                easing.type: Easing.OutCubic
            }
        }
    }

    StyledText {
        anchors.left: parent.left
        anchors.leftMargin: 9
        anchors.right: chevron.left
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        text: root.currentValue
        color: root.interactive ? Theme.surfaceText : Theme.onSurface_38
        font.pixelSize: Theme.fontSizeSmall
        font.weight: Theme.fontWeightMedium
        wrapMode: Text.NoWrap
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }

    DankIcon {
        id: chevron
        anchors.right: parent.right
        anchors.rightMargin: 9
        anchors.verticalCenter: parent.verticalCenter
        name: "expand_more"
        size: 18
        color: root.interactive ? Theme.surfaceTextSecondary : Theme.onSurface_38
        rotation: dropdown.menuOpen ? 180 : 0

        Behavior on rotation {
            NumberAnimation {
                duration: 150
                easing.type: Easing.OutCubic
            }
        }
    }

    MouseArea {
        id: triggerMouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.interactive
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            root.forceActiveFocus();
            dropdown.openDropdownMenu();
        }
    }

    DankDropdown {
        id: dropdown
        width: 0
        height: 0
        showTrigger: false
        compactMode: true
        enabled: root.interactive
        currentValue: root.currentValue
        options: root.options
        popupAnchorItem: root
        popupWidth: root.width
        focusReturnTarget: root
        onValueChanged: value => root.valueChanged(value)
    }

    Accessible.role: Accessible.ComboBox
    Accessible.name: root.currentValue
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Down || event.key === Qt.Key_Up || event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            dropdown.showDropdownMenu();
            event.accepted = true;
        }
    }
}
