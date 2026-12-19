import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets

ColumnLayout {
    id: root

    property var controller: null
    property var pluginRoot: null
    property bool aboutVisible: false

    property real localDpi: 800
    property int localDebounce: 0

    spacing: 10

    readonly property var info: controller && controller.info ? controller.info : ({})
    readonly property bool ready: controller !== null && controller.deviceState === "ready"
    readonly property bool asleep: controller !== null && controller.deviceState === "asleep"
    readonly property bool controlsEnabled: root.ready && controller !== null && !controller.busy
    readonly property color stateColor: {
        if (!controller)
            return Theme.surfaceTextSecondary;
        switch (controller.deviceState) {
        case "ready": return Theme.primary;
        case "asleep": return Theme.warning;
        case "error": return Theme.error;
        case "unavailable": return Theme.warning;
        default: return Theme.surfaceTextSecondary;
        }
    }
    readonly property real dpiMin: info.dpiMin !== undefined && info.dpiMin !== null ? Number(info.dpiMin) : 50
    readonly property real dpiMax: info.dpiMax !== undefined && info.dpiMax !== null ? Number(info.dpiMax) : 26000
    readonly property real dpiStep: info.dpiStep !== undefined && info.dpiStep !== null ? Number(info.dpiStep) : 50
    readonly property var dpiPresets: [400, 800, 1600, 3200]
    readonly property string batteryText: info.batteryPercent !== null && info.batteryPercent !== undefined
        ? Number(info.batteryPercent) + "%"
        : ""
    readonly property string batteryIcon: info.charging ? "battery_charging_full" : "battery_full"
    readonly property string receiverText: info.wireless === false ? tr("Wired USB") : "2.4 GHz"
    readonly property string asleepReceiverText: info.wireless === false ? tr("Wired USB") : tr("2.4 GHz receiver")
    readonly property string firmwareText: info.firmware ? tr("Firmware") + " " + String(info.firmware) : ""
    readonly property string statePillText: {
        if (!controller)
            return tr("Loading…");
        return controller.compactLabel;
    }
    readonly property string stateTitle: {
        if (!controller)
            return tr("Reading mouse settings…");
        switch (controller.deviceState) {
        case "asleep": return tr("Mouse is asleep");
        case "error": return tr("Mouse settings unavailable");
        case "unavailable": return tr("No G-Wolves device found");
        case "loading": return tr("Reading mouse settings…");
        default: return controller.statusLine;
        }
    }
    readonly property string stateBody: {
        if (!controller)
            return tr("Waiting for the receiver to respond.");
        switch (controller.deviceState) {
        case "asleep": return tr("Move or click the mouse to wake it. Settings appear as soon as the mouse responds.");
        case "error":
            return controller.message.length > 0
                ? controller.message
                : tr("Check that the 2.4 GHz receiver is connected and gwolves is installed.");
        case "unavailable":
            return controller.message.length > 0
                ? controller.message
                : tr("Connect a G-Wolves mouse and check that gwolves is installed.");
        case "loading": return tr("Waiting for the receiver to respond.");
        default: return "";
        }
    }
    readonly property string stateIcon: controller && controller.deviceState === "error" ? "warning" : "mouse"

    function tr(text) {
        return I18n.trFor("deviceSettings", text);
    }

    function toggleAbout() {
        aboutVisible = !aboutVisible;
    }

    function formatNumber(value) {
        return String(Math.round(Number(value))).replace(/\B(?=(\d{3})+(?!\d))/g, ",");
    }

    function dpiRangeText() {
        return root.formatNumber(root.dpiMin) + "–" + root.formatNumber(root.dpiMax) + " DPI";
    }

    function clampDpi(value) {
        const min = root.dpiMin;
        const max = root.dpiMax;
        const step = root.dpiStep > 0 ? root.dpiStep : 50;
        const clamped = Math.max(min, Math.min(max, Number(value)));
        const steps = Math.round((clamped - min) / step);
        return Math.max(min, Math.min(max, min + steps * step));
    }

    function applyDpi(value) {
        if (!root.controlsEnabled)
            return;
        const next = root.clampDpi(value);
        if (next === Math.round(root.localDpi))
            return;
        root.localDpi = next;
        root.controller.setDpi(next);
    }

    function stepDpi(direction) {
        root.applyDpi(Math.round(root.localDpi) + direction * root.dpiStep);
    }

    function sleepOptions() {
        const values = [];
        const configured = root.info.sleepOptions && root.info.sleepOptions.length > 0 ? root.info.sleepOptions : [30, 60, 120, 300, 600];
        for (let i = 0; i < configured.length; i++)
            values.push(Number(configured[i]));
        if (root.info.sleepSeconds !== null && root.info.sleepSeconds !== undefined && values.indexOf(Number(root.info.sleepSeconds)) < 0)
            values.push(Number(root.info.sleepSeconds));
        values.sort((a, b) => a - b);
        return values.map(value => String(value) + " s");
    }

    function buttonAction(button) {
        const mappings = root.info.buttonMappings;
        if (!mappings || mappings[button] === undefined)
            return "";
        return String(mappings[button]);
    }

    function syncControls() {
        if (!controller)
            return;
        const data = controller.info || ({});
        if (data.dpi !== null && data.dpi !== undefined) {
            const minDpi = data.dpiMin !== undefined && data.dpiMin !== null ? Number(data.dpiMin) : 50;
            const maxDpi = data.dpiMax !== undefined && data.dpiMax !== null ? Number(data.dpiMax) : 26000;
            root.localDpi = Math.max(minDpi, Math.min(maxDpi, Math.round(Number(data.dpi))));
        }
        if (!debounceSlider.isDragging && data.debounceMs !== null && data.debounceMs !== undefined) {
            const maxDebounce = data.debounceMax !== undefined && data.debounceMax !== null ? Number(data.debounceMax) : 30;
            root.localDebounce = Math.max(0, Math.min(maxDebounce, Math.round(Number(data.debounceMs))));
        }
    }

    Connections {
        target: root.controller
        enabled: root.controller !== null

        function onInfoChanged() {
            root.syncControls();
        }
    }

    onControllerChanged: Qt.callLater(root.syncControls)
    Component.onCompleted: Qt.callLater(root.syncControls)

    Timer {
        id: debounceCommitTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (root.controller && root.controlsEnabled)
                root.controller.setDebounce(root.localDebounce);
        }
    }

    ColumnLayout {
        id: mainContent
        Layout.fillWidth: true
        visible: !root.aboutVisible
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            implicitHeight: 48
            spacing: 12

            StyledRect {
                Layout.preferredWidth: 48
                Layout.preferredHeight: 48
                radius: 12
                color: Theme.withAlpha(root.stateColor, 0.16)

                DankIcon {
                    anchors.centerIn: parent
                    name: "mouse"
                    size: 24
                    color: root.stateColor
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
                        text: root.controller ? root.controller.deviceName : root.tr("G-Wolves Mouse")
                        color: Theme.surfaceText
                        font.pixelSize: Theme.fontSizeLarge + 1
                        font.weight: Theme.fontWeightBold
                        wrapMode: Text.NoWrap
                        elide: Text.ElideRight
                    }

                    DsPill {
                        visible: root.ready && root.batteryText.length > 0
                        text: root.batteryText
                        iconName: root.batteryIcon
                        iconColor: Theme.success
                        foreground: Theme.success
                        background: Theme.withAlpha(Theme.success, 0.16)
                        fontWeight: Theme.fontWeightBold
                    }

                    DsPill {
                        visible: root.ready && root.batteryText.length === 0
                        text: root.tr("Ready")
                        foreground: Theme.surfaceTextSecondary
                        background: Theme.withAlpha(Theme.outline, 0.22)
                    }

                    DsPill {
                        visible: !root.ready
                        text: root.statePillText
                        foreground: root.stateColor
                        background: Theme.withAlpha(root.stateColor, 0.16)
                        fontWeight: Theme.fontWeightBold
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    height: 24
                    spacing: 6

                    DsPill {
                        visible: root.ready
                        text: root.receiverText
                        foreground: Theme.surfaceTextSecondary
                        background: Theme.withAlpha(Theme.outline, 0.22)
                    }

                    DsPill {
                        visible: root.ready && root.firmwareText.length > 0
                        text: root.firmwareText
                        foreground: Theme.surfaceTextSecondary
                        background: Theme.withAlpha(Theme.outline, 0.22)
                    }

                    DsPill {
                        visible: root.asleep
                        text: root.asleepReceiverText
                        foreground: Theme.surfaceTextSecondary
                        background: Theme.withAlpha(Theme.outline, 0.22)
                    }
                }
            }

            DsIconButton {
                Layout.alignment: Qt.AlignVCenter
                buttonSize: 36
                iconSize: 18
                buttonRadius: 10
                iconName: "refresh"
                foreground: Theme.surfaceTextSecondary
                background: Theme.background
                borderColor: Theme.withAlpha(Theme.outline, 0.24)
                tooltipText: root.tr("Refresh mouse status")
                enabled: root.controller !== null && !root.controller.busy
                onClicked: root.controller.refreshStatus()
            }
        }

        DsCard {
            Layout.fillWidth: true
            visible: !root.ready
            padding: 24
            contentSpacing: 12

            StyledRect {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 56
                Layout.preferredHeight: 56
                radius: 16
                color: Theme.withAlpha(root.stateColor, 0.16)

                DankIcon {
                    anchors.centerIn: parent
                    name: root.stateIcon
                    size: 28
                    color: root.stateColor
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: root.stateTitle
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Theme.fontWeightBold
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }

            StyledText {
                Layout.fillWidth: true
                text: root.stateBody
                color: Theme.surfaceTextSecondary
                font.pixelSize: Theme.fontSizeSmall
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }

            DsButton {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 148
                buttonHeight: 40
                backgroundColor: Theme.primary
                textColor: Theme.primaryText
                iconName: "refresh"
                iconSize: 16
                text: root.tr("Refresh now")
                enabled: root.controller !== null && !root.controller.busy
                busy: root.controller !== null && root.controller.busy
                onClicked: root.controller.refreshStatus()
            }
        }

        DsCard {
            Layout.fillWidth: true
            visible: root.ready
            padding: 12
            contentSpacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                StyledText {
                    Layout.fillWidth: true
                    text: root.tr("Pointer")
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeSmall + 1
                    font.weight: Theme.fontWeightMedium
                }

                StyledText {
                    text: root.dpiRangeText()
                    color: Theme.surfaceTextSecondary
                    font.pixelSize: Theme.fontSizeSmall - 1
                    font.weight: Theme.fontWeightMedium
                    wrapMode: Text.NoWrap
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    height: 34
                    spacing: 8

                    StyledText {
                        text: root.tr("DPI")
                        color: Theme.surfaceTextMedium
                        font.pixelSize: Theme.fontSizeSmall + 1
                        font.weight: Theme.fontWeightMedium
                        wrapMode: Text.NoWrap
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    StyledRect {
                        Layout.preferredWidth: 144
                        Layout.preferredHeight: 34
                        radius: 10
                        color: Theme.surface
                        border.width: 1
                        border.color: Theme.withAlpha(Theme.outline, 0.35)

                        RowLayout {
                            anchors.fill: parent
                            spacing: 0

                            DsIconButton {
                                buttonSize: 34
                                iconSize: 16
                                buttonRadius: 10
                                iconName: "remove"
                                background: "transparent"
                                borderColor: "transparent"
                                foreground: root.controlsEnabled && root.localDpi > root.dpiMin ? Theme.surfaceTextSecondary : Theme.onSurface_38
                                tooltipText: root.tr("Lower DPI")
                                enabled: root.controlsEnabled && root.localDpi > root.dpiMin
                                onClicked: root.stepDpi(-1)
                            }

                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true

                                StyledText {
                                    anchors.centerIn: parent
                                    text: Math.round(root.localDpi)
                                    color: root.controlsEnabled ? Theme.surfaceText : Theme.onSurface_38
                                    font.pixelSize: Theme.fontSizeSmall + 1
                                    font.weight: Theme.fontWeightBold
                                    wrapMode: Text.NoWrap
                                }
                            }

                            DsIconButton {
                                buttonSize: 34
                                iconSize: 16
                                buttonRadius: 10
                                iconName: "add"
                                background: "transparent"
                                borderColor: "transparent"
                                foreground: root.controlsEnabled && root.localDpi < root.dpiMax ? Theme.surfaceTextSecondary : Theme.onSurface_38
                                tooltipText: root.tr("Raise DPI")
                                enabled: root.controlsEnabled && root.localDpi < root.dpiMax
                                onClicked: root.stepDpi(1)
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    height: 26
                    spacing: 6

                    Repeater {
                        model: root.dpiPresets
                        delegate: DsButton {
                            required property var modelData
                            readonly property bool presetActive: Math.round(root.localDpi) === Number(modelData)

                            Layout.fillWidth: true
                            buttonHeight: 26
                            buttonRadius: 999
                            horizontalPadding: 4
                            fontSize: Theme.fontSizeSmall - 1
                            fontWeight: Theme.fontWeightMedium
                            text: String(modelData)
                            backgroundColor: presetActive ? Theme.primary : Theme.surface
                            textColor: presetActive ? Theme.primaryText : Theme.surfaceTextMedium
                            borderColor: presetActive ? "transparent" : Theme.withAlpha(Theme.outline, 0.35)
                            enabled: root.controlsEnabled
                            onClicked: root.applyDpi(Number(modelData))
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.withAlpha(Theme.outline, 0.24)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    StyledText {
                        text: root.tr("Polling rate")
                        color: Theme.surfaceTextSecondary
                        font.pixelSize: Theme.fontSizeSmall - 1
                        font.weight: Theme.fontWeightMedium
                        wrapMode: Text.NoWrap
                    }

                    DsSelect {
                        Layout.fillWidth: true
                        interactive: root.controlsEnabled
                        currentValue: root.info.pollingRateHz !== null && root.info.pollingRateHz !== undefined ? String(root.info.pollingRateHz) + " Hz" : ""
                        options: (root.info.supportedPollingRates || []).map(rate => String(rate) + " Hz")
                        onValueChanged: value => {
                            if (root.controller && root.controlsEnabled)
                                root.controller.setPollingRate(parseInt(value));
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    StyledText {
                        text: root.tr("Lift-off distance")
                        color: Theme.surfaceTextSecondary
                        font.pixelSize: Theme.fontSizeSmall - 1
                        font.weight: Theme.fontWeightMedium
                        wrapMode: Text.NoWrap
                    }

                    DsSelect {
                        Layout.fillWidth: true
                        interactive: root.controlsEnabled
                        currentValue: root.info.lod ? String(root.info.lod) : ""
                        options: root.info.lodOptions || []
                        onValueChanged: value => {
                            if (root.controller && root.controlsEnabled)
                                root.controller.setLod(value);
                        }
                    }
                }
            }
        }

        DsCard {
            Layout.fillWidth: true
            visible: root.ready
            padding: 12
            contentSpacing: 8

            StyledText {
                text: root.tr("Tuning")
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeSmall + 1
                font.weight: Theme.fontWeightMedium
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 12
                rowSpacing: 6

                DsToggleRow {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    label: root.tr("Motion sync")
                    checked: root.info.motionSync === true
                    enabled: root.controlsEnabled
                    onToggled: checked => {
                        if (root.controller && root.controlsEnabled)
                            root.controller.setMotionSync(checked);
                    }
                }

                DsToggleRow {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    label: root.tr("Angle snapping")
                    checked: root.info.angleSnapping === true
                    enabled: root.controlsEnabled
                    onToggled: checked => {
                        if (root.controller && root.controlsEnabled)
                            root.controller.setAngleSnapping(checked);
                    }
                }

                DsToggleRow {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    label: root.tr("Ripple control")
                    checked: root.info.rippleControl === true
                    enabled: root.controlsEnabled
                    onToggled: checked => {
                        if (root.controller && root.controlsEnabled)
                            root.controller.setRippleControl(checked);
                    }
                }

                DsToggleRow {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    label: root.tr("Performance mode")
                    checked: root.info.performanceMode === true
                    enabled: root.controlsEnabled
                    onToggled: checked => {
                        if (root.controller && root.controlsEnabled)
                            root.controller.setPerformanceMode(checked);
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.withAlpha(Theme.outline, 0.24)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        StyledText {
                            Layout.fillWidth: true
                            text: root.tr("Debounce")
                            color: Theme.surfaceTextSecondary
                            font.pixelSize: Theme.fontSizeSmall - 1
                            font.weight: Theme.fontWeightMedium
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                        }

                        StyledText {
                            text: Math.round(root.localDebounce) + " ms"
                            color: Theme.surfaceTextMedium
                            font.pixelSize: Theme.fontSizeSmall - 1
                            font.weight: Theme.fontWeightMedium
                            wrapMode: Text.NoWrap
                        }
                    }

                    DsSlider {
                        id: debounceSlider
                        Layout.fillWidth: true
                        controlHeight: 34
                        minimum: 0
                        maximum: root.info.debounceMax !== undefined && root.info.debounceMax !== null ? Number(root.info.debounceMax) : 30
                        step: 1
                        interactive: root.controlsEnabled
                        value: root.localDebounce
                        accessibleName: root.tr("Debounce")
                        onSliderValueChanged: newValue => {
                            root.localDebounce = newValue;
                            if (root.controlsEnabled)
                                debounceCommitTimer.restart();
                        }
                        onSliderDragFinished: newValue => {
                            debounceCommitTimer.stop();
                            root.localDebounce = newValue;
                            if (root.controller && root.controlsEnabled)
                                root.controller.setDebounce(newValue);
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    StyledText {
                        text: root.tr("Sleep timeout")
                        color: Theme.surfaceTextSecondary
                        font.pixelSize: Theme.fontSizeSmall - 1
                        font.weight: Theme.fontWeightMedium
                        wrapMode: Text.NoWrap
                    }

                    DsSelect {
                        Layout.fillWidth: true
                        interactive: root.controlsEnabled
                        currentValue: root.info.sleepSeconds !== null && root.info.sleepSeconds !== undefined ? String(root.info.sleepSeconds) + " s" : ""
                        options: root.sleepOptions()
                        onValueChanged: value => {
                            if (root.controller && root.controlsEnabled)
                                root.controller.setSleep(parseInt(value));
                        }
                    }
                }
            }
        }

        DsCard {
            Layout.fillWidth: true
            visible: root.ready && root.info.buttonMappings !== null && root.info.buttonMappings !== undefined
            padding: 12
            contentSpacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                StyledText {
                    Layout.fillWidth: true
                    text: root.tr("Button mapping")
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeSmall + 1
                    font.weight: Theme.fontWeightMedium
                }

                StyledText {
                    text: root.tr("Saved to mouse")
                    color: Theme.surfaceTextSecondary
                    font.pixelSize: Theme.fontSizeSmall - 1
                    font.weight: Theme.fontWeightMedium
                    wrapMode: Text.NoWrap
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 8
                rowSpacing: 6

                DsButtonMapRow {
                    Layout.fillWidth: true
                    labelText: root.tr("Left")
                    interactive: root.controlsEnabled
                    currentValue: root.buttonAction("Left")
                    options: root.info.buttonOptions || []
                    onValueChanged: value => {
                        if (root.controller && root.controlsEnabled)
                            root.controller.setButton("Left", value);
                    }
                }

                DsButtonMapRow {
                    Layout.fillWidth: true
                    labelText: root.tr("Right")
                    interactive: root.controlsEnabled
                    currentValue: root.buttonAction("Right")
                    options: root.info.buttonOptions || []
                    onValueChanged: value => {
                        if (root.controller && root.controlsEnabled)
                            root.controller.setButton("Right", value);
                    }
                }

                DsButtonMapRow {
                    Layout.fillWidth: true
                    labelText: root.tr("Middle")
                    interactive: root.controlsEnabled
                    currentValue: root.buttonAction("Middle")
                    options: root.info.buttonOptions || []
                    onValueChanged: value => {
                        if (root.controller && root.controlsEnabled)
                            root.controller.setButton("Middle", value);
                    }
                }

                DsButtonMapRow {
                    Layout.fillWidth: true
                    labelText: root.tr("Back")
                    interactive: root.controlsEnabled
                    currentValue: root.buttonAction("Back")
                    options: root.info.buttonOptions || []
                    onValueChanged: value => {
                        if (root.controller && root.controlsEnabled)
                            root.controller.setButton("Back", value);
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                height: 34
                spacing: 6

                StyledText {
                    Layout.preferredWidth: 48
                    text: root.tr("Forward")
                    color: Theme.surfaceTextSecondary
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Theme.fontWeightMedium
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }

                Item {
                    Layout.fillWidth: true
                }

                DsSelect {
                    Layout.preferredWidth: 152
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

        StyledText {
            Layout.fillWidth: true
            visible: root.ready && root.controller !== null && root.controller.message.length > 0
            text: root.controller ? root.controller.message : ""
            color: Theme.info
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.WordWrap
        }
    }

    ColumnLayout {
        id: aboutContent
        Layout.fillWidth: true
        visible: root.aboutVisible
        spacing: 10

        StyledText {
            Layout.fillWidth: true
            text: root.tr("About") + " " + (root.controller ? root.controller.deviceName : root.tr("G-Wolves Mouse"))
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
                valueText: root.info.model ? String(root.info.model) : (root.controller ? root.controller.deviceName : "—")
            }
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.withAlpha(Theme.outline, 0.24)
            }
            DsDetailRow {
                labelText: root.tr("Connection")
                valueText: root.controller && root.controller.connected ? root.asleepReceiverText : root.tr("Not connected")
            }
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.withAlpha(Theme.outline, 0.24)
            }
            DsDetailRow {
                labelText: root.tr("Mouse firmware")
                valueText: root.info.firmware ? String(root.info.firmware) : "—"
            }
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.withAlpha(Theme.outline, 0.24)
            }
            DsDetailRow {
                labelText: root.tr("Receiver firmware")
                valueText: root.info.receiverFirmware ? String(root.info.receiverFirmware) : "—"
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
            implicitHeight: aboutCallout.implicitHeight + 24

            RowLayout {
                id: aboutCallout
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
                    text: root.tr("Settings are written to the mouse's onboard memory and verified after each change.")
                    color: Theme.surfaceTextSecondary
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.WordWrap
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
}
