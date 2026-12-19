import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets

StyledRect {
    id: root

    property var controller: null
    signal testRequested()

    readonly property var result: controller ? controller.testResult : null
    readonly property var displayedLevels: {
        if (controller && controller.testing)
            return controller.liveLevels;
        if (result && result.levels)
            return result.levels;
        return controller ? controller.liveLevels : [];
    }
    readonly property color verdictColor: {
        if (!result)
            return Theme.primary;
        if (result.verdict === "live")
            return Theme.success;
        if (result.verdict === "quiet")
            return Theme.warning;
        return Theme.error;
    }

    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + Theme.spacingM * 2
    radius: Theme.cornerRadius
    color: Theme.surfaceContainerHigh

    Column {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.spacingM
        spacing: Theme.spacingS

        Row {
            width: parent.width
            spacing: Theme.spacingM

            Column {
                width: parent.width - testButton.width - Theme.spacingM
                spacing: Theme.spacingXS

                StyledText {
                    text: I18n.trFor("deviceSettings", "Microphone check")
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Theme.fontWeightMedium
                }
                StyledText {
                    width: parent.width
                    text: root.controller && root.controller.testing
                        ? I18n.trFor("deviceSettings", "Talk now. The meter updates every 100 ms.")
                        : I18n.trFor("deviceSettings", "Switches to Call automatically, then tests")
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
                }
            }

            DankButton {
                id: testButton
                anchors.verticalCenter: parent.verticalCenter
                text: root.controller && root.controller.testing ? Number(root.controller.testCountdown) + " s" : I18n.trFor("deviceSettings", "Test")
                iconName: "mic"
                enabled: root.controller && root.controller.ableToRun && root.controller.connected
                onClicked: root.testRequested()
            }
        }

        Row {
            id: waveform
            width: parent.width
            height: 72
            spacing: 2
            visible: root.controller && (root.controller.testing || root.result)

            Repeater {
                model: 50
                delegate: StyledRect {
                    required property int index
                    readonly property real level: {
                        const levels = root.displayedLevels || [];
                        return index < levels.length ? Math.max(0, Math.min(1, Number(levels[index]))) : 0;
                    }
                    width: Math.max(1, (waveform.width - 49 * waveform.spacing) / 50)
                    height: Math.max(3, waveform.height * level)
                    anchors.bottom: waveform.bottom
                    radius: 1
                    color: root.verdictColor
                    opacity: level > 0 ? 1 : 0.2
                }
            }
        }

        StyledText {
            width: parent.width
            visible: root.result
            text: root.result ? String(root.result.label || root.result.verdict || "ERROR") : ""
            color: root.verdictColor
            font.pixelSize: Theme.fontSizeLarge
            font.weight: Theme.fontWeightMedium
        }

        StyledText {
            width: parent.width
            visible: root.result
            text: {
                if (!root.result)
                    return "";
                if (root.result.message)
                    return String(root.result.message);
                if (root.result.ok === false)
                    return I18n.trFor("deviceSettings", "No microphone capture was available.");
                return Number(root.result.peak_dbfs).toFixed(1) + " dBFS · " + Number(root.result.duration).toFixed(1) + " s";
            }
            color: Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.WordWrap
        }
    }
}
