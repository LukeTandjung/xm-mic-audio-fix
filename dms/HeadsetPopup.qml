import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

PopoutComponent {
    id: root

    property var controller: null
    property var pluginRoot: null
    property bool aboutVisible: false

    headerText: ""
    detailsText: ""
    focus: true

    readonly property bool linkActive: controller !== null && (controller.headsetState === "a2dp" || controller.headsetState === "hfp")
    readonly property string codecText: controller && controller.info && controller.info.codec ? String(controller.info.codec) : ""
    readonly property string codecChipText: {
        if (!root.linkActive)
            return "";
        if (controller.headsetState === "hfp")
            return "HFP";
        return root.codecText.length > 0 ? root.codecText : "A2DP";
    }
    readonly property string batteryText: controller && controller.info && controller.info.battery !== null && controller.info.battery !== undefined
        ? Number(controller.info.battery) + "%"
        : ""
    readonly property string profileText: {
        if (!controller)
            return "";
        switch (controller.headsetState) {
        case "a2dp": return tr("Music");
        case "hfp": return tr("Call");
        case "off": return tr("Standby");
        case "none": return tr("Offline");
        case "error": return tr("Error");
        default: return tr("Loading");
        }
    }
    readonly property string hintText: controller && controller.headsetState === "hfp"
        ? tr("Call uses HFP for the headset microphone. Playback quality is lower than Music.")
        : tr("Music uses A2DP for high-quality playback. Switch to Call to use the headset microphone.")

    function tr(text) {
        return I18n.trFor("deviceSettings", text);
    }

    function toggleAbout() {
        if (controller && controller.confirmVisible)
            controller.cancelConfirm();
        aboutVisible = !aboutVisible;
    }

    Shortcut {
        sequence: "C"
        context: Qt.WindowShortcut
        enabled: root.visible
        onActivated: controller.doCall()
    }
    Shortcut {
        sequence: "M"
        context: Qt.WindowShortcut
        enabled: root.visible
        onActivated: controller.doMusic()
    }
    Shortcut {
        sequence: "T"
        context: Qt.WindowShortcut
        enabled: root.visible
        onActivated: controller.doTest()
    }
    Shortcut {
        sequence: "D"
        context: Qt.WindowShortcut
        enabled: root.visible
        onActivated: controller.doConnection()
    }
    Shortcut {
        sequence: "R"
        context: Qt.WindowShortcut
        enabled: root.visible
        onActivated: controller.doReset()
    }
    Shortcut {
        sequence: "F"
        context: Qt.WindowShortcut
        enabled: root.visible
        onActivated: controller.doFix()
    }
    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.visible && (controller.confirmVisible || aboutVisible)
        onActivated: {
            if (controller.confirmVisible)
                controller.cancelConfirm();
            else
                aboutVisible = false;
        }
    }

    Component.onCompleted: forceActiveFocus()
    onVisibleChanged: {
        if (visible)
            forceActiveFocus();
    }

    ColumnLayout {
        id: mainView
        width: root.width
        visible: !root.aboutVisible && !controller.confirmVisible
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            implicitHeight: 48
            spacing: 12

            StyledRect {
                Layout.preferredWidth: 48
                Layout.preferredHeight: 48
                radius: 12
                color: Theme.withAlpha(Theme.primary, 0.16)

                DankIcon {
                    anchors.centerIn: parent
                    name: controller.iconName
                    size: 24
                    color: pluginRoot ? pluginRoot.stateColor : Theme.primary
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    height: 22
                    spacing: 8

                    StyledText {
                        Layout.fillWidth: true
                        text: controller.deviceName
                        color: Theme.surfaceText
                        font.pixelSize: Theme.fontSizeLarge + 1
                        font.weight: Theme.fontWeightBold
                        wrapMode: Text.NoWrap
                        elide: Text.ElideRight
                    }

                    DsPill {
                        visible: root.batteryText.length > 0
                        text: root.batteryText
                        iconName: "battery_full"
                        iconColor: Theme.success
                        foreground: Theme.success
                        background: Theme.withAlpha(Theme.success, 0.16)
                        fontWeight: Theme.fontWeightBold
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    height: 24
                    spacing: 6

                    DsPill {
                        visible: root.linkActive
                        text: root.tr("Bluetooth")
                        iconName: "bluetooth"
                        iconColor: Theme.surfaceTextSecondary
                        foreground: Theme.surfaceTextSecondary
                        background: Theme.withAlpha(Theme.outline, 0.22)
                    }

                    DsPill {
                        visible: root.linkActive && root.codecChipText.length > 0
                        text: root.codecChipText
                        foreground: Theme.primary
                        background: Theme.withAlpha(Theme.primary, 0.16)
                        fontWeight: Theme.fontWeightBold
                    }

                    DsPill {
                        visible: !root.linkActive
                        text: root.profileText
                        foreground: pluginRoot ? pluginRoot.stateColor : Theme.surfaceTextSecondary
                        background: Theme.withAlpha(Theme.outline, 0.22)
                    }
                }
            }

            DsButton {
                Layout.preferredWidth: 116
                Layout.alignment: Qt.AlignVCenter
                buttonHeight: 36
                horizontalPadding: 8
                backgroundColor: Theme.background
                textColor: Theme.surfaceTextSecondary
                borderColor: Theme.withAlpha(Theme.outline, 0.24)
                iconName: controller.connected ? "link_off" : "link"
                iconSize: 16
                fontSize: Theme.fontSizeSmall
                text: controller.connected ? root.tr("Disconnect") : root.tr("Connect")
                enabled: controller.ableToRun && (controller.connected || controller.headsetState === "none")
                busy: controller.pending !== null && controller.pending !== undefined && (controller.pending.label === "connect" || controller.pending.label === "disconnect")
                onClicked: controller.doConnection()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                height: 58
                spacing: 8

                XmProfileCard {
                    Layout.fillWidth: true
                    title: root.tr("Call")
                    subtitle: root.tr("Mic and speaker")
                    iconName: "headset_mic"
                    active: controller.headsetState === "hfp"
                    accentColor: Theme.primary
                    busy: controller.pending !== null && controller.pending !== undefined && controller.pending.label === "call"
                    interactive: controller.ableToSwitch
                    onClicked: controller.doCall()
                }
                XmProfileCard {
                    Layout.fillWidth: true
                    title: root.tr("Music")
                    subtitle: root.tr("High-quality audio")
                    iconName: "volume_up"
                    active: controller.headsetState === "a2dp"
                    accentColor: Theme.primary
                    busy: controller.pending !== null && controller.pending !== undefined && controller.pending.label === "music"
                    interactive: controller.ableToSwitch
                    onClicked: controller.doMusic()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                DankIcon {
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 1
                    name: "info"
                    size: 15
                    color: Theme.surfaceTextSecondary
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.hintText
                    color: Theme.surfaceTextSecondary
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: pluginRoot !== null && pluginRoot !== undefined && pluginRoot.showText && controller.message.length > 0
            text: controller.message
            color: Theme.info
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.WordWrap
        }

        DsCard {
            Layout.fillWidth: true
            padding: 12
            contentSpacing: 10

            XmVolumeRow {
                Layout.fillWidth: true
                title: root.tr("Speaker")
                iconName: "volume_up"
                mutedIconName: "volume_off"
                value: controller.info.speaker_volume
                muted: controller.info.speaker_muted === true
                interactive: controller.connected
                onVolumeRequested: value => controller.setVolume("speaker", value)
                onMuteRequested: muted => controller.setMute("speaker", muted)
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.withAlpha(Theme.outline, 0.24)
            }

            XmVolumeRow {
                Layout.fillWidth: true
                title: root.tr("Microphone")
                iconName: "mic"
                mutedIconName: "mic_off"
                value: controller.info.mic_volume
                muted: controller.info.mic_muted === true
                interactive: controller.headsetState === "hfp" || controller.testing
                unavailableText: root.tr("Call only")
                onVolumeRequested: value => controller.setVolume("mic", value)
                onMuteRequested: muted => controller.setMute("mic", muted)
            }
        }

        XmMicTestPanel {
            Layout.fillWidth: true
            controller: root.controller
            onTestRequested: root.controller.doTest()
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            DsButton {
                Layout.fillWidth: true
                buttonHeight: 40
                backgroundColor: Theme.background
                textColor: Theme.surfaceTextMedium
                borderColor: Theme.withAlpha(Theme.outline, 0.24)
                iconName: "refresh"
                iconSize: 16
                text: root.tr("Reconnect")
                enabled: controller.ableToRun
                busy: controller.pending !== null && controller.pending !== undefined && controller.pending.label === "reconnect"
                onClicked: controller.doReset()
            }
            DsButton {
                Layout.fillWidth: true
                buttonHeight: 40
                backgroundColor: Theme.withAlpha(Theme.success, 0.14)
                textColor: Theme.success
                borderColor: Theme.withAlpha(Theme.success, 0.24)
                iconName: "build"
                iconSize: 16
                text: root.tr("Fix for meeting")
                enabled: controller.ableToRun
                busy: controller.pending !== null && controller.pending !== undefined && controller.pending.label === "fix"
                onClicked: controller.doFix()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            height: 28
            spacing: 12

            DsButton {
                Layout.alignment: Qt.AlignVCenter
                buttonHeight: 28
                horizontalPadding: 5
                backgroundColor: "transparent"
                borderColor: "transparent"
                textColor: Theme.surfaceVariantText
                iconName: "restart_alt"
                iconSize: 14
                fontSize: Theme.fontSizeSmall - 1
                text: root.tr("Restore audio defaults")
                enabled: controller.ableToRun
                onClicked: controller.doRestoreDefaults(pluginRoot.confirmReset)
            }

            Item {
                Layout.fillWidth: true
            }

            DsButton {
                Layout.alignment: Qt.AlignVCenter
                buttonHeight: 28
                horizontalPadding: 5
                backgroundColor: "transparent"
                borderColor: "transparent"
                textColor: Theme.surfaceVariantText
                iconName: "terminal"
                iconSize: 14
                fontSize: Theme.fontSizeSmall - 1
                text: "via xm"
                onClicked: root.aboutVisible = true
            }

            DsButton {
                Layout.alignment: Qt.AlignVCenter
                buttonHeight: 28
                horizontalPadding: 5
                backgroundColor: "transparent"
                borderColor: "transparent"
                textColor: Theme.surfaceVariantText
                iconName: "person"
                iconSize: 14
                fontSize: Theme.fontSizeSmall - 1
                text: "Manoj Goswami"
                onClicked: Qt.openUrlExternally("https://github.com/manojpgoswamigit/xm-mic-audio-fix")
            }
        }
    }

    ColumnLayout {
        id: aboutView
        width: root.width
        visible: root.aboutVisible && !controller.confirmVisible
        spacing: 10

        StyledText {
            Layout.fillWidth: true
            text: root.tr("About") + " " + controller.deviceName
            color: Theme.surfaceText
            font.pixelSize: Theme.fontSizeLarge + 1
            font.weight: Theme.fontWeightBold
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
        }

        DsCard {
            Layout.fillWidth: true
            padding: 12
            contentSpacing: 0

            DsDetailRow {
                labelText: root.tr("Model")
                valueText: controller.deviceName
            }
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.withAlpha(Theme.outline, 0.24)
            }
            DsDetailRow {
                labelText: root.tr("Connection")
                valueText: controller.connected ? root.tr("Bluetooth Classic") : root.tr("Disconnected")
            }
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.withAlpha(Theme.outline, 0.24)
            }
            DsDetailRow {
                labelText: root.tr("Codec")
                valueText: root.codecText.length > 0 ? root.codecText : "—"
            }
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.withAlpha(Theme.outline, 0.24)
            }
            DsDetailRow {
                labelText: root.tr("Battery")
                valueText: root.batteryText.length > 0 ? root.batteryText : "—"
            }
        }

        StyledRect {
            Layout.fillWidth: true
            radius: 14
            color: Theme.withAlpha(Theme.primary, 0.16)
            implicitHeight: calloutRow.implicitHeight + 24

            RowLayout {
                id: calloutRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 12
                spacing: 10

                DankIcon {
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 1
                    name: "info"
                    size: 17
                    color: Theme.primary
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.tr("One Bluetooth Classic connection cannot provide simultaneous high-quality A2DP game audio and HFP microphone audio. Music disables the XM microphone; Call enables it with lower-quality playback.")
                    color: Theme.surfaceTextSecondary
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
                }
            }
        }

        DsCard {
            Layout.fillWidth: true
            padding: 12
            contentSpacing: 10

            StyledText {
                text: root.tr("Keyboard shortcuts")
                color: Theme.surfaceTextSecondary
                font.pixelSize: Theme.fontSizeSmall - 1
                font.weight: Theme.fontWeightMedium
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    DsShortcut {
                        keyText: "C"
                        label: root.tr("Call")
                    }
                    DsShortcut {
                        keyText: "T"
                        label: root.tr("Test mic")
                    }
                    DsShortcut {
                        keyText: "D"
                        label: root.tr("Toggle connection")
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    DsShortcut {
                        keyText: "M"
                        label: root.tr("Music")
                    }
                    DsShortcut {
                        keyText: "F"
                        label: root.tr("Fix meeting")
                    }
                    DsShortcut {
                        keyText: "R"
                        label: root.tr("Reconnect")
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            DsButton {
                Layout.fillWidth: true
                buttonHeight: 40
                backgroundColor: Theme.background
                textColor: Theme.surfaceText
                borderColor: Theme.withAlpha(Theme.outline, 0.24)
                iconName: "arrow_back"
                iconSize: 16
                text: root.tr("Back")
                onClicked: root.aboutVisible = false
            }
            DsButton {
                Layout.fillWidth: true
                buttonHeight: 40
                backgroundColor: Theme.primary
                textColor: Theme.primaryText
                iconName: "open_in_new"
                iconSize: 16
                text: "GitHub"
                onClicked: Qt.openUrlExternally("https://github.com/manojpgoswamigit/xm-mic-audio-fix")
            }
        }
    }

    StyledRect {
        id: confirmCard
        width: root.width
        visible: controller.confirmVisible
        implicitHeight: confirmContent.implicitHeight + 32
        radius: 14
        color: Theme.withAlpha(Theme.warning, 0.14)
        border.width: 1
        border.color: Theme.withAlpha(Theme.warning, 0.32)

        ColumnLayout {
            id: confirmContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 16
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                StyledRect {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 10
                    color: Theme.withAlpha(Theme.warning, 0.18)

                    DankIcon {
                        anchors.centerIn: parent
                        name: "restart_alt"
                        size: 18
                        color: Theme.warning
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    text: controller.confirmTitle
                    color: Theme.warning
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Theme.fontWeightBold
                    wrapMode: Text.WordWrap
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: controller.confirmBody
                color: Theme.surfaceTextSecondary
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                DsButton {
                    Layout.fillWidth: true
                    buttonHeight: 40
                    backgroundColor: Theme.background
                    textColor: Theme.surfaceText
                    borderColor: Theme.withAlpha(Theme.outline, 0.24)
                    text: root.tr("Cancel")
                    onClicked: controller.cancelConfirm()
                }
                DsButton {
                    Layout.fillWidth: true
                    buttonHeight: 40
                    backgroundColor: Theme.warning
                    textColor: Theme.primaryText
                    text: root.tr("Restore defaults")
                    onClicked: controller.runResetDefaults()
                }
            }
        }
    }
}
