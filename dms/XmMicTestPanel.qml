import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets

DsCard {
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

    contentSpacing: 8

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        StyledRect {
            Layout.preferredWidth: 36
            Layout.preferredHeight: 36
            radius: 10
            color: Theme.withAlpha(Theme.primary, 0.16)

            DankIcon {
                anchors.centerIn: parent
                name: "graphic_eq"
                size: 18
                color: Theme.primary
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            StyledText {
                Layout.fillWidth: true
                text: I18n.trFor("deviceSettings", "Microphone check")
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeSmall + 1
                font.weight: Theme.fontWeightMedium
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
            }
            StyledText {
                Layout.fillWidth: true
                text: root.controller && root.controller.testing
                    ? I18n.trFor("deviceSettings", "Talk now. The meter updates every 100 ms.")
                    : I18n.trFor("deviceSettings", "Switch to Call and record a test")
                color: Theme.surfaceTextSecondary
                font.pixelSize: Theme.fontSizeSmall - 1
                wrapMode: Text.NoWrap
                elide: Text.ElideRight
            }
        }

        DsButton {
            Layout.preferredWidth: 72
            buttonHeight: 32
            horizontalPadding: 8
            backgroundColor: Theme.primary
            textColor: Theme.primaryText
            iconName: "mic"
            iconSize: 14
            fontSize: Theme.fontSizeSmall
            text: root.controller && root.controller.testing
                ? Number(root.controller.testCountdown) + " s"
                : I18n.trFor("deviceSettings", "Test")
            enabled: root.controller && root.controller.ableToRun && root.controller.connected
            onClicked: root.testRequested()
        }
    }

    Row {
        id: waveform
        Layout.fillWidth: true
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
                radius: 2
                color: root.verdictColor
                opacity: level > 0 ? 1 : 0.2
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        visible: root.result !== null
        text: root.result ? String(root.result.label || root.result.verdict || "ERROR") : ""
        color: root.verdictColor
        font.pixelSize: Theme.fontSizeLarge
        font.weight: Theme.fontWeightMedium
        wrapMode: Text.NoWrap
    }

    StyledText {
        Layout.fillWidth: true
        visible: root.result !== null
        text: {
            if (!root.result)
                return "";
            if (root.result.message)
                return String(root.result.message);
            if (root.result.ok === false)
                return I18n.trFor("deviceSettings", "No microphone capture was available.");
            return Number(root.result.peak_dbfs).toFixed(1) + " dBFS, " + Number(root.result.duration).toFixed(1) + " s";
        }
        color: Theme.surfaceTextSecondary
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.WordWrap
    }
}
