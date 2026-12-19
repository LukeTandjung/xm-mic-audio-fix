import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

ColumnLayout {
    id: root

    property var controller: null
    property var pluginRoot: null

    property int localDpi: 800
    property int localDebounce: 0

    spacing: Theme.spacingM

    readonly property var info: controller && controller.info ? controller.info : ({})
    readonly property bool controlsEnabled: controller !== null && controller.awake && !controller.busy
    readonly property color stateColor: {
        if (!controller)
            return Theme.surfaceVariantText;
        switch (controller.deviceState) {
        case "ready": return Theme.primary;
        case "asleep": return Theme.warning;
        case "error": return Theme.error;
        default: return Theme.surfaceVariantText;
        }
    }

    function tr(text) {
        return I18n.trFor("deviceSettings", text);
    }

    function syncControls() {
        if (!controller)
            return;
        const data = controller.info || ({});
        if (!dpiSlider.isDragging && data.dpi !== null && data.dpi !== undefined) {
            const minDpi = data.dpiMin !== undefined ? Number(data.dpiMin) : 50;
            const maxDpi = data.dpiMax !== undefined ? Number(data.dpiMax) : 26000;
            localDpi = Math.max(minDpi, Math.min(maxDpi, Math.round(Number(data.dpi))));
        }
        if (!debounceSlider.isDragging && data.debounceMs !== null && data.debounceMs !== undefined) {
            const maxDebounce = data.debounceMax !== undefined ? Number(data.debounceMax) : 30;
            localDebounce = Math.max(0, Math.min(maxDebounce, Math.round(Number(data.debounceMs))));
        }
    }

    function sleepOptions() {
        const values = [];
        const configured = info.sleepOptions && info.sleepOptions.length > 0 ? info.sleepOptions : [30, 60, 120, 300, 600];
        for (let i = 0; i < configured.length; i++)
            values.push(Number(configured[i]));
        if (info.sleepSeconds !== null && info.sleepSeconds !== undefined && values.indexOf(Number(info.sleepSeconds)) < 0)
            values.push(Number(info.sleepSeconds));
        values.sort((a, b) => a - b);
        return values.map(value => String(value) + " s");
    }

    function buttonAction(button) {
        const mappings = info.buttonMappings;
        if (!mappings || mappings[button] === undefined)
            return "";
        return String(mappings[button]);
    }

    Connections {
        target: root.controller
        enabled: root.controller !== null

        function onInfoChanged() {
            root.syncControls();
        }
    }

    onControllerChanged: Qt.callLater(syncControls)
    Component.onCompleted: Qt.callLater(syncControls)

    Timer {
        id: dpiCommitTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (root.controller && root.controlsEnabled)
                root.controller.setDpi(root.localDpi);
        }
    }

    Timer {
        id: debounceCommitTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (root.controller && root.controlsEnabled)
                root.controller.setDebounce(root.localDebounce);
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spacingM

        StyledRect {
            Layout.preferredWidth: 48
            Layout.preferredHeight: 48
            radius: Theme.cornerRadiusS
            color: Theme.primaryBackground

            DankIcon {
                anchors.centerIn: parent
                name: "mouse"
                size: Theme.iconSizeLarge
                color: root.stateColor
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingXS

            StyledText {
                Layout.fillWidth: true
                text: root.controller ? root.controller.deviceName : root.tr("G-Wolves Mouse")
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightBold
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                text: root.controller ? root.controller.statusLine : root.tr("Reading mouse settings…")
                color: root.stateColor
                font.pixelSize: Theme.fontSizeMedium
                wrapMode: Text.WordWrap
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.controller !== null && root.controller.detailLine.length > 0
                text: root.controller ? root.controller.detailLine : ""
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
            }
        }

        DankActionButton {
            iconName: "refresh"
            tooltipText: root.tr("Refresh mouse status")
            enabled: root.controller !== null && !root.controller.busy
            onClicked: root.controller.refreshStatus()
        }
    }

    StyledRect {
        Layout.fillWidth: true
        visible: !root.controller || root.controller.deviceState !== "ready"
        implicitHeight: hintColumn.implicitHeight + Theme.spacingM * 2
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh

        ColumnLayout {
            id: hintColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Theme.spacingM
            spacing: Theme.spacingXS

            StyledText {
                Layout.fillWidth: true
                text: root.controller ? root.controller.statusLine : root.tr("Reading mouse settings…")
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Theme.fontWeightMedium
                wrapMode: Text.WordWrap
            }

            StyledText {
                Layout.fillWidth: true
                text: {
                    if (!root.controller)
                        return "";
                    if (root.controller.deviceState === "asleep")
                        return root.tr("Move the mouse to wake it, then press Refresh.");
                    if (root.controller.deviceState === "loading")
                        return root.tr("Reading configuration from the mouse…");
                    if (root.controller.message.length > 0)
                        return root.controller.message;
                    return root.tr("Check that the 2.4 GHz receiver is connected and gwolves is installed.");
                }
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
                visible: text.length > 0
            }
        }
    }

    StyledRect {
        Layout.fillWidth: true
        visible: root.controller !== null && root.controller.deviceState === "ready"
        implicitHeight: controlsColumn.implicitHeight + Theme.spacingM * 2
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh

        ColumnLayout {
            id: controlsColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Theme.spacingM
            spacing: Theme.spacingM

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacingM

                StyledText {
                    Layout.fillWidth: true
                    text: root.tr("DPI")
                    color: root.controlsEnabled ? Theme.surfaceText : Theme.onSurface_38
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Theme.fontWeightMedium
                }

                StyledText {
                    text: Math.round(root.localDpi) + " DPI"
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeMedium
                }
            }

            DankSlider {
                id: dpiSlider
                Layout.fillWidth: true
                enabled: root.controlsEnabled
                minimum: root.info.dpiMin !== undefined ? Number(root.info.dpiMin) : 50
                maximum: root.info.dpiMax !== undefined ? Number(root.info.dpiMax) : 26000
                step: root.info.dpiStep !== undefined ? Number(root.info.dpiStep) : 50
                showValue: false
                opacity: root.controlsEnabled ? 1 : 0.35

                Binding on value {
                    when: !dpiSlider.isDragging
                    value: root.localDpi
                    restoreMode: Binding.RestoreNone
                }

                onSliderValueChanged: newValue => {
                    root.localDpi = newValue;
                    root.dpiCommitTimer.restart();
                }

                onSliderDragFinished: newValue => {
                    root.dpiCommitTimer.stop();
                    root.localDpi = newValue;
                    if (root.controlsEnabled)
                        root.controller.setDpi(newValue);
                }
            }

            MouseDropdownRow {
                Layout.fillWidth: true
                label: root.tr("Polling rate")
                interactive: root.controlsEnabled
                currentValue: root.info.pollingRateHz !== null && root.info.pollingRateHz !== undefined ? String(root.info.pollingRateHz) + " Hz" : ""
                options: (root.info.supportedPollingRates || []).map(rate => String(rate) + " Hz")
                onValueChanged: value => {
                    if (root.controller && root.controlsEnabled)
                        root.controller.setPollingRate(parseInt(value));
                }
            }

            MouseDropdownRow {
                Layout.fillWidth: true
                label: root.tr("Lift-off distance")
                interactive: root.controlsEnabled
                currentValue: root.info.lod ? String(root.info.lod) : ""
                options: root.info.lodOptions || []
                onValueChanged: value => {
                    if (root.controller && root.controlsEnabled)
                        root.controller.setLod(value);
                }
            }

            DankCollapsibleSection {
                Layout.fillWidth: true
                title: root.tr("Tuning")
                expanded: false

                DankToggle {
                    Layout.fillWidth: true
                    text: root.tr("Motion sync")
                    description: root.tr("Synchronize sensor reads with USB polls")
                    checked: root.info.motionSync === true
                    enabled: root.controlsEnabled
                    onToggled: checked => {
                        if (root.controller && root.controlsEnabled)
                            root.controller.setMotionSync(checked);
                    }
                }

                DankToggle {
                    Layout.fillWidth: true
                    text: root.tr("Angle snapping")
                    checked: root.info.angleSnapping === true
                    enabled: root.controlsEnabled
                    onToggled: checked => {
                        if (root.controller && root.controlsEnabled)
                            root.controller.setAngleSnapping(checked);
                    }
                }

                DankToggle {
                    Layout.fillWidth: true
                    text: root.tr("Ripple control")
                    checked: root.info.rippleControl === true
                    enabled: root.controlsEnabled
                    onToggled: checked => {
                        if (root.controller && root.controlsEnabled)
                            root.controller.setRippleControl(checked);
                    }
                }

                DankToggle {
                    Layout.fillWidth: true
                    text: root.tr("Performance mode")
                    checked: root.info.performanceMode === true
                    enabled: root.controlsEnabled
                    onToggled: checked => {
                        if (root.controller && root.controlsEnabled)
                            root.controller.setPerformanceMode(checked);
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingM

                    StyledText {
                        Layout.fillWidth: true
                        text: root.tr("Debounce")
                        color: root.controlsEnabled ? Theme.surfaceText : Theme.onSurface_38
                        font.pixelSize: Theme.fontSizeMedium
                    }

                    StyledText {
                        text: Math.round(root.localDebounce) + " ms"
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeMedium
                    }
                }

                DankSlider {
                    id: debounceSlider
                    Layout.fillWidth: true
                    enabled: root.controlsEnabled
                    minimum: 0
                    maximum: root.info.debounceMax !== undefined ? Number(root.info.debounceMax) : 30
                    step: 1
                    showValue: false
                    opacity: root.controlsEnabled ? 1 : 0.35

                    Binding on value {
                        when: !debounceSlider.isDragging
                        value: root.localDebounce
                        restoreMode: Binding.RestoreNone
                    }

                    onSliderValueChanged: newValue => {
                        root.localDebounce = newValue;
                        root.debounceCommitTimer.restart();
                    }

                    onSliderDragFinished: newValue => {
                        root.debounceCommitTimer.stop();
                        root.localDebounce = newValue;
                        if (root.controlsEnabled)
                            root.controller.setDebounce(newValue);
                    }
                }

                MouseDropdownRow {
                    Layout.fillWidth: true
                    label: root.tr("Sleep timeout")
                    interactive: root.controlsEnabled
                    currentValue: root.info.sleepSeconds !== null && root.info.sleepSeconds !== undefined ? String(root.info.sleepSeconds) + " s" : ""
                    options: root.sleepOptions()
                    onValueChanged: value => {
                        if (root.controller && root.controlsEnabled)
                            root.controller.setSleep(parseInt(value));
                    }
                }
            }

            DankCollapsibleSection {
                Layout.fillWidth: true
                visible: root.info.buttonMappings !== null && root.info.buttonMappings !== undefined
                title: root.tr("Button mapping")
                expanded: false

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingS

                    MouseDropdownRow {
                        Layout.fillWidth: true
                        label: root.tr("Left")
                        interactive: root.controlsEnabled
                        currentValue: root.buttonAction("Left")
                        options: root.info.buttonOptions || []
                        onValueChanged: value => {
                            if (root.controller && root.controlsEnabled)
                                root.controller.setButton("Left", value);
                        }
                    }

                    MouseDropdownRow {
                        Layout.fillWidth: true
                        label: root.tr("Right")
                        interactive: root.controlsEnabled
                        currentValue: root.buttonAction("Right")
                        options: root.info.buttonOptions || []
                        onValueChanged: value => {
                            if (root.controller && root.controlsEnabled)
                                root.controller.setButton("Right", value);
                        }
                    }

                    MouseDropdownRow {
                        Layout.fillWidth: true
                        label: root.tr("Middle")
                        interactive: root.controlsEnabled
                        currentValue: root.buttonAction("Middle")
                        options: root.info.buttonOptions || []
                        onValueChanged: value => {
                            if (root.controller && root.controlsEnabled)
                                root.controller.setButton("Middle", value);
                        }
                    }

                    MouseDropdownRow {
                        Layout.fillWidth: true
                        label: root.tr("Back")
                        interactive: root.controlsEnabled
                        currentValue: root.buttonAction("Back")
                        options: root.info.buttonOptions || []
                        onValueChanged: value => {
                            if (root.controller && root.controlsEnabled)
                                root.controller.setButton("Back", value);
                        }
                    }

                    MouseDropdownRow {
                        Layout.fillWidth: true
                        label: root.tr("Forward")
                        interactive: root.controlsEnabled
                        currentValue: root.buttonAction("Forward")
                        options: root.info.buttonOptions || []
                        onValueChanged: value => {
                            if (root.controller && root.controlsEnabled)
                                root.controller.setButton("Forward", value);
                        }
                    }
                }
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        visible: root.controller !== null && root.controller.message.length > 0
        text: root.controller ? root.controller.message : ""
        color: Theme.info
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.WordWrap
    }
}
