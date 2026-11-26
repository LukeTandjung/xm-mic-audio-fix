import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

PluginSettings {
    id: root
    pluginId: "xmHeadset"

    StyledText {
        width: parent.width
        text: I18n.trFor("xmHeadset", "XM Headset")
        color: Theme.surfaceText
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
    }

    StyledText {
        width: parent.width
        text: I18n.trFor("xmHeadset", "Manual Classic Bluetooth A2DP/HFP switching through the xm command. Music disables the XM microphone; Call enables the microphone with lower-quality playback.")
        color: Theme.surfaceVariantText
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.WordWrap
    }

    StringSetting {
        settingKey: "xmPath"
        label: I18n.trFor("xmHeadset", "xm executable path")
        description: I18n.trFor("xmHeadset", "Leave empty to use xm from PATH. Absolute paths are recommended for custom installations.")
        placeholder: "xm"
        defaultValue: ""
    }

    SliderSetting {
        settingKey: "pollInterval"
        label: I18n.trFor("xmHeadset", "Status polling interval")
        description: I18n.trFor("xmHeadset", "How often the bar requests lightweight profile state.")
        defaultValue: 2
        minimum: 1
        maximum: 30
        unit: " s"
        startIcon: "schedule"
    }

    ToggleSetting {
        settingKey: "showText"
        label: I18n.trFor("xmHeadset", "Show descriptive text")
        description: I18n.trFor("xmHeadset", "Show profile text in bar pills and transient action results in the popup.")
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "confirmReset"
        label: I18n.trFor("xmHeadset", "Confirm restore defaults")
        description: I18n.trFor("xmHeadset", "Ask before removing the WirePlumber drop-in and restarting the service.")
        defaultValue: true
    }

    ToggleSetting {
        settingKey: "notifications"
        label: I18n.trFor("xmHeadset", "Action notifications")
        description: I18n.trFor("xmHeadset", "Show DMS toasts when actions and microphone tests complete or fail.")
        defaultValue: true
    }
}
