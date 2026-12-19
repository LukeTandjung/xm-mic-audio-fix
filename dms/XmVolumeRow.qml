import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets

Column {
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
    width: parent.width
    height: headerRow.height + slider.height + spacing
    spacing: Theme.spacingXS

    RowLayout {
        id: headerRow
        width: parent.width
        height: Theme.buttonHeightM
        spacing: Theme.spacingS

        DankActionButton {
            buttonSize: Theme.buttonHeightM
            backgroundColor: root.interactive ? Theme.primaryBackground : Theme.surfaceSelected
            iconName: root.muted && root.mutedIconName.length > 0 ? root.mutedIconName : root.iconName
            iconColor: root.muted ? Theme.error : root.interactive ? Theme.primary : Theme.onSurface_38
            tooltipText: root.muted ? I18n.trFor("deviceSettings", "Unmute") : I18n.trFor("deviceSettings", "Mute")
            enabled: root.interactive && root.value !== null && root.value !== undefined
            onClicked: root.muteRequested(!root.muted)
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.title
            color: root.interactive ? Theme.surfaceText : Theme.onSurface_38
            font.pixelSize: Theme.fontSizeMedium
        }

        Item { Layout.fillWidth: true }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: !root.interactive ? root.unavailableText : root.value === null || root.value === undefined ? "—" : Math.round(Number(root.value)) + "%"
            color: root.interactive ? Theme.surfaceVariantText : Theme.onSurface_38
            font.pixelSize: Theme.fontSizeMedium
        }
    }

    DankSlider {
        id: slider
        width: parent.width
        enabled: root.interactive && root.value !== null && root.value !== undefined
        minimum: 0
        maximum: 100
        step: 5
        showValue: false
        opacity: root.interactive ? 1 : 0.35
        fillColor: root.muted ? Theme.surfaceVariantText : Theme.primary
        Binding on value {
            when: !slider.isDragging
            value: root.localValue
            restoreMode: Binding.RestoreNone
        }
        onSliderValueChanged: newValue => {
            root.localValue = newValue;
            root.volumeRequested(newValue);
        }
    }
}
