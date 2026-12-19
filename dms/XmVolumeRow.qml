import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets

ColumnLayout {
    id: root

    property string title: ""
    property string iconName: ""
    property string mutedIconName: ""
    property var value: null
    property bool muted: false
    property bool interactive: true
    property string unavailableText: I18n.trFor("deviceSettings", "Not available yet")
    property int localValue: 0

    signal volumeRequested(int value)
    signal muteRequested(bool muted)

    function syncValue() {
        if (value !== null && value !== undefined)
            localValue = Math.max(0, Math.min(100, Math.round(Number(value))));
    }

    onValueChanged: {
        if (!slider.isDragging)
            syncValue();
    }
    Component.onCompleted: syncValue()

    Layout.fillWidth: true
    spacing: 4

    RowLayout {
        Layout.fillWidth: true
        height: 32
        spacing: 10

        DsIconButton {
            buttonSize: 32
            iconSize: 18
            buttonRadius: 10
            iconName: root.muted && root.mutedIconName.length > 0 ? root.mutedIconName : root.iconName
            foreground: root.interactive ? (root.muted ? Theme.error : Theme.primary) : Theme.onSurface_38
            background: root.interactive ? Theme.withAlpha(Theme.primary, 0.16) : Theme.surface
            borderColor: "transparent"
            tooltipText: root.muted ? I18n.trFor("deviceSettings", "Unmute") : I18n.trFor("deviceSettings", "Mute")
            enabled: root.interactive && root.value !== null && root.value !== undefined
            onClicked: root.muteRequested(!root.muted)
        }

        StyledText {
            text: root.title
            color: root.interactive ? Theme.surfaceText : Theme.onSurface_38
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Theme.fontWeightMedium
            wrapMode: Text.NoWrap
        }

        Item {
            Layout.fillWidth: true
        }

        DsPill {
            visible: !root.interactive
            text: root.unavailableText
            foreground: Theme.warning
            background: Theme.withAlpha(Theme.warning, 0.16)
            verticalSize: 22
        }

        StyledText {
            visible: root.interactive
            text: root.value === null || root.value === undefined ? "—" : Math.round(Number(root.value)) + "%"
            color: Theme.surfaceTextMedium
            font.pixelSize: Theme.fontSizeSmall + 1
            font.weight: Theme.fontWeightMedium
            wrapMode: Text.NoWrap
        }
    }

    DsSlider {
        id: slider
        Layout.fillWidth: true
        controlHeight: 24
        minimum: 0
        maximum: 100
        step: 5
        interactive: root.interactive && root.value !== null && root.value !== undefined
        value: root.localValue
        fillColor: root.muted ? Theme.surfaceTextSecondary : Theme.primary
        accessibleName: root.title
        onSliderValueChanged: newValue => {
            root.localValue = newValue;
            root.volumeRequested(newValue);
        }
    }
}
