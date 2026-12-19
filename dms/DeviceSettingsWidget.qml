pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins

PluginComponent {
    id: root

    layerNamespacePlugin: "device-settings"
    popoutWidth: 440
    popoutHeight: 0

    readonly property string configuredXmPath: String(pluginData.xmPath || "").trim()
    readonly property string xmPath: {
        if (configuredXmPath.length === 0)
            return "xm";
        if (configuredXmPath.indexOf("file://") === 0)
            return configuredXmPath.substring(7);
        if (configuredXmPath.indexOf("~/") === 0)
            return Quickshell.env("HOME") + configuredXmPath.substring(1);
        return configuredXmPath;
    }
    readonly property string configuredGwolvesPath: String(pluginData.gwolvesPath || "").trim()
    readonly property string gwolvesPath: {
        if (configuredGwolvesPath.length === 0)
            return "gwolves";
        if (configuredGwolvesPath.indexOf("file://") === 0)
            return configuredGwolvesPath.substring(7);
        if (configuredGwolvesPath.indexOf("~/") === 0)
            return Quickshell.env("HOME") + configuredGwolvesPath.substring(1);
        return configuredGwolvesPath;
    }
    readonly property int pollInterval: {
        const configured = parseInt(pluginData.pollInterval === undefined ? 2 : pluginData.pollInterval);
        return isNaN(configured) ? 2 : Math.max(1, Math.min(30, configured));
    }
    readonly property int mousePollInterval: {
        const configured = parseInt(pluginData.mousePollInterval === undefined ? 5 : pluginData.mousePollInterval);
        return isNaN(configured) ? 5 : Math.max(2, Math.min(60, configured));
    }
    readonly property bool showText: pluginData.showText === undefined ? true : pluginData.showText === true || pluginData.showText === "true"
    readonly property bool confirmReset: pluginData.confirmReset === undefined ? true : pluginData.confirmReset === true || pluginData.confirmReset === "true"
    readonly property bool notifications: pluginData.notifications === undefined ? true : pluginData.notifications === true || pluginData.notifications === "true"

    readonly property color stateColor: {
        switch (controller.visualState) {
        case "a2dp": return Theme.primary;
        case "hfp": return Theme.success;
        case "off": return Theme.warning;
        case "error": return Theme.error;
        case "busy": return Theme.info;
        case "loading": return Theme.surfaceVariantText;
        default: return Theme.surfaceVariantText;
        }
    }
    readonly property string verticalLabel: {
        if (controller.busy || controller.testing)
            return "…";
        switch (controller.headsetState) {
        case "a2dp": return "A2DP";
        case "hfp": return "HFP";
        case "off": return "OFF";
        case "error": return "ERR";
        case "loading": return "…";
        default: return "—";
        }
    }

    XmController {
        id: controller
        xmPath: root.xmPath
        pollInterval: root.pollInterval
        popupOpen: root.interactionActive
        notificationsEnabled: root.notifications
    }

    MouseController {
        id: mouseController
        gwolvesPath: root.gwolvesPath
        pollInterval: root.mousePollInterval
        popupOpen: root.interactionActive
        notificationsEnabled: root.notifications
    }

    Connections {
        target: controller
        function onNotificationRequested(title, body, isError) {
            if (isError)
                ToastService.showError(title, body);
            else
                ToastService.showInfo(title, body);
        }
    }

    Connections {
        target: mouseController
        function onNotificationRequested(title, body, isError) {
            if (isError)
                ToastService.showError(title, body);
            else
                ToastService.showInfo(title, body);
        }
    }

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingXS

            DankIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: controller.iconName
                size: root.iconSize
                color: root.stateColor
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.showText
                text: controller.compactLabel
                color: root.stateColor
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Theme.fontWeightMedium
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.showText && controller.info.battery !== null && controller.info.battery !== undefined
                text: Number(controller.info.battery) + "%"
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: Theme.spacingXS

            DankIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: controller.iconName
                size: root.iconSize
                color: root.stateColor
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.showText
                text: root.verticalLabel
                color: root.stateColor
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Theme.fontWeightMedium
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: root.showText && controller.info.battery !== null && controller.info.battery !== undefined
                text: Number(controller.info.battery) + "%"
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
            }
        }
    }

    popoutContent: Component {
        DeviceSettingsPopup {
            headsetController: controller
            mouseController: mouseController
            pluginRoot: root
        }
    }
}
