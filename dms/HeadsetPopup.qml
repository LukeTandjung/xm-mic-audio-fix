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

    readonly property string profileText: {
        switch (controller.headsetState) {
        case "a2dp": return "Music";
        case "hfp": return "Call";
        case "off": return "Standby";
        case "none": return "Offline";
        case "error": return "Error";
        default: return "Loading";
        }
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
        visible: !aboutVisible && !controller.confirmVisible
        spacing: Theme.spacingM

        RowLayout {
            Layout.fillWidth: true
            implicitHeight: 52
            spacing: Theme.spacingM

            StyledRect {
                Layout.preferredWidth: 48
                Layout.preferredHeight: 48
                radius: Theme.cornerRadiusS
                color: Theme.primaryBackground

                DankIcon {
                    anchors.centerIn: parent
                    name: controller.iconName
                    size: Theme.iconSizeLarge
                    color: pluginRoot.stateColor
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.spacingXS

                StyledText {
                    Layout.fillWidth: true
                    text: controller.deviceName
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Theme.fontWeightBold
                    elide: Text.ElideRight
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingXS

                    StyledRect {
                        implicitWidth: profileChipText.implicitWidth + Theme.spacingM * 2
                        implicitHeight: 22
                        radius: Theme.cornerRadiusS
                        color: Theme.primaryBackground

                        StyledText {
                            id: profileChipText
                            anchors.centerIn: parent
                            text: root.profileText + (controller.info.codec ? " · " + controller.info.codec : "")
                            color: pluginRoot.stateColor
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    StyledRect {
                        visible: controller.info.battery !== null && controller.info.battery !== undefined
                        implicitWidth: batteryChipText.implicitWidth + Theme.spacingM * 2
                        implicitHeight: 22
                        radius: Theme.cornerRadiusS
                        color: Theme.surfaceContainerHigh

                        StyledText {
                            id: batteryChipText
                            anchors.centerIn: parent
                            text: "▣ " + Number(controller.info.battery) + "%"
                            color: Theme.surfaceVariantText
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }
                }
            }

            DankButton {
                text: controller.connected ? I18n.trFor("deviceSettings", "Disconnect") : I18n.trFor("deviceSettings", "Connect")
                enabled: controller.ableToRun && (controller.connected || controller.headsetState === "none")
                busy: controller.pending && (controller.pending.label === "connect" || controller.pending.label === "disconnect")
                minimumWidth: 0
                onClicked: controller.doConnection()
            }

            DankActionButton {
                iconName: "info"
                tooltipText: I18n.trFor("deviceSettings", "About XM Headset")
                onClicked: aboutVisible = true
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingM

            XmProfileCard {
                title: I18n.trFor("deviceSettings", "Call")
                subtitle: I18n.trFor("deviceSettings", "Mic + speaker")
                iconName: "headset_mic"
                active: controller.headsetState === "hfp"
                accentColor: pluginRoot.stateColor
                busy: controller.pending && controller.pending.label === "call"
                interactive: controller.ableToSwitch
                onClicked: controller.doCall()
            }
            XmProfileCard {
                title: I18n.trFor("deviceSettings", "Music")
                subtitle: I18n.trFor("deviceSettings", "Hi-fi, no mic")
                iconName: "volume_up"
                active: controller.headsetState === "a2dp"
                accentColor: pluginRoot.stateColor
                busy: controller.pending && controller.pending.label === "music"
                interactive: controller.ableToSwitch
                onClicked: controller.doMusic()
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: pluginRoot.showText && controller.message.length > 0
            text: controller.message
            color: Theme.info
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.WordWrap
        }

        StyledRect {
            Layout.fillWidth: true
            implicitHeight: volumeContent.childrenRect.height + Theme.spacingM * 2
            radius: Theme.cornerRadius
            color: Theme.surfaceContainerHigh

            Column {
                id: volumeContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Theme.spacingM
                spacing: Theme.spacingXS

                XmVolumeRow {
                    title: I18n.trFor("deviceSettings", "Speaker")
                    iconName: "volume_up"
                    mutedIconName: "volume_off"
                    value: controller.info.speaker_volume
                    muted: controller.info.speaker_muted === true
                    interactive: controller.connected
                    onVolumeRequested: value => controller.setVolume("speaker", value)
                    onMuteRequested: muted => controller.setMute("speaker", muted)
                }
                XmVolumeRow {
                    title: I18n.trFor("deviceSettings", "Microphone")
                    iconName: "mic"
                    mutedIconName: "mic_off"
                    value: controller.info.mic_volume
                    muted: controller.info.mic_muted === true
                    interactive: controller.headsetState === "hfp" || controller.testing
                    unavailableText: I18n.trFor("deviceSettings", "Call profile only")
                    onVolumeRequested: value => controller.setVolume("mic", value)
                    onMuteRequested: muted => controller.setMute("mic", muted)
                }
            }
        }

        XmMicTestPanel {
            controller: root.controller
            onTestRequested: root.controller.doTest()
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingM

            DankButton {
                Layout.fillWidth: true
                text: I18n.trFor("deviceSettings", "Reconnect")
                iconName: "refresh"
                enabled: controller.ableToRun
                busy: controller.pending && controller.pending.label === "reconnect"
                backgroundColor: Theme.surfaceContainerHigh
                textColor: Theme.surfaceText
                buttonHeight: Theme.buttonHeightM
                onClicked: controller.doReset()
            }
            DankButton {
                Layout.fillWidth: true
                text: I18n.trFor("deviceSettings", "Fix for meeting")
                iconName: "build"
                enabled: controller.ableToRun
                busy: controller.pending && controller.pending.label === "fix"
                backgroundColor: Theme.withAlpha(Theme.success, 0.16)
                textColor: Theme.success
                buttonHeight: Theme.buttonHeightM
                onClicked: controller.doFix()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingS

            DankButton {
                Layout.fillWidth: true
                text: I18n.trFor("deviceSettings", "Restore audio defaults")
                iconName: "restart_alt"
                enabled: controller.ableToRun
                backgroundColor: "transparent"
                textColor: Theme.surfaceVariantText
                minimumWidth: 0
                buttonHeight: Theme.buttonHeightXS
                onClicked: controller.doRestoreDefaults(pluginRoot.confirmReset)
            }
            DankButton {
                Layout.fillWidth: true
                text: "via xm"
                iconName: "terminal"
                backgroundColor: "transparent"
                textColor: Theme.surfaceVariantText
                minimumWidth: 0
                buttonHeight: Theme.buttonHeightXS
                onClicked: aboutVisible = true
            }
            DankButton {
                Layout.fillWidth: true
                text: "Manoj Goswami"
                iconName: "person"
                backgroundColor: "transparent"
                textColor: Theme.surfaceVariantText
                minimumWidth: 0
                buttonHeight: Theme.buttonHeightXS
                onClicked: Qt.openUrlExternally("https://github.com/manojpgoswamigit/xm-mic-audio-fix")
            }
        }
    }

    StyledRect {
        width: root.width
        visible: aboutVisible
        implicitHeight: aboutContent.implicitHeight + Theme.spacingL * 2
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh

        ColumnLayout {
            id: aboutContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Theme.spacingL
            spacing: Theme.spacingM

            StyledText {
                text: I18n.trFor("deviceSettings", "About XM Headset")
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightBold
            }
            StyledText {
                Layout.fillWidth: true
                text: controller.deviceName + "\n" + controller.statusLine + (controller.detailLine.length > 0 ? "\n" + controller.detailLine : "")
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
            }
            StyledText {
                Layout.fillWidth: true
                text: I18n.trFor("deviceSettings", "One Bluetooth Classic connection cannot provide simultaneous high-quality A2DP game audio and HFP microphone audio. Music disables the XM microphone; Call enables it with lower-quality playback.")
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
            }
            StyledText {
                Layout.fillWidth: true
                text: "C  Call\nM  Music\nT  Test microphone\nD  Connect / disconnect\nR  Reconnect\nF  Fix for meeting\nEsc  Close / cancel"
                color: Theme.surfaceVariantText
                font.family: Theme.monoFontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
            StyledText {
                Layout.fillWidth: true
                text: I18n.trFor("deviceSettings", "Native DMS/Quickshell port of Manoj Goswami's MIT-licensed XM widget. The xm backend performs all PipeWire and BlueZ operations.")
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacingS
                DankButton {
                    Layout.fillWidth: true
                    text: I18n.trFor("deviceSettings", "Back")
                    onClicked: aboutVisible = false
                }
                DankButton {
                    Layout.fillWidth: true
                    text: "GitHub"
                    iconName: "open_in_new"
                    onClicked: Qt.openUrlExternally("https://github.com/manojpgoswamigit/xm-mic-audio-fix")
                }
            }
        }
    }

    StyledRect {
        width: root.width
        visible: controller.confirmVisible
        implicitHeight: confirmContent.implicitHeight + Theme.spacingL * 2
        radius: Theme.cornerRadius
        color: Theme.warningHover
        border.width: 1
        border.color: Theme.warning

        ColumnLayout {
            id: confirmContent
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Theme.spacingL
            spacing: Theme.spacingM

            StyledText {
                text: controller.confirmTitle
                color: Theme.warning
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightBold
            }
            StyledText {
                Layout.fillWidth: true
                text: controller.confirmBody
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacingS
                DankButton {
                    Layout.fillWidth: true
                    text: I18n.trFor("deviceSettings", "Cancel")
                    onClicked: controller.cancelConfirm()
                }
                DankButton {
                    Layout.fillWidth: true
                    text: I18n.trFor("deviceSettings", "Restore defaults")
                    backgroundColor: Theme.warning
                    textColor: Theme.background
                    onClicked: controller.runResetDefaults()
                }
            }
        }
    }
}
