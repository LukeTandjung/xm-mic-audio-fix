import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common

Item {
    id: root

    property string gwolvesPath: "gwolves"
    property string processLauncher: "setsid"
    property string processKiller: "kill"
    property int pollInterval: 5
    property bool popupOpen: false
    property bool notificationsEnabled: true

    property int statusTimeoutMs: 4000
    property int actionTimeoutMs: 12000

    property string deviceState: "loading"
    property bool busy: false
    property string message: ""
    property var info: ({})
    property var pending: null
    property bool destroying: false
    property bool initialized: false
    property int cmdSeq: 0

    signal notificationRequested(string title, string body, bool isError)

    readonly property bool connected: deviceState === "ready" || deviceState === "asleep"
    readonly property bool awake: deviceState === "ready"
    readonly property string deviceName: info.name ? String(info.name) : tr("G-Wolves Mouse")
    readonly property int effectivePollInterval: popupOpen ? Math.max(2, pollInterval) : Math.max(15, pollInterval * 4)
    readonly property string compactLabel: {
        if (busy)
            return tr("Working…");
        switch (deviceState) {
        case "ready": return tr("Ready");
        case "asleep": return tr("Asleep");
        case "unavailable": return tr("No mouse");
        case "error": return tr("Error");
        default: return tr("Loading…");
        }
    }
    readonly property string statusLine: {
        if (busy)
            return tr("Working…");
        switch (deviceState) {
        case "ready": {
            const parts = [info.wireless ? tr("2.4 GHz receiver") : tr("Wired USB")];
            if (info.batteryPercent !== null && info.batteryPercent !== undefined) {
                const battery = Number(info.batteryPercent) + "%";
                parts.push(info.charging ? battery + " · " + tr("Charging") : battery);
            }
            return parts.join(" · ");
        }
        case "asleep":
            return tr("Mouse asleep — move it to wake");
        case "unavailable":
            return tr("No G-Wolves device found");
        case "error":
            return tr("Mouse state unavailable");
        default:
            return tr("Reading mouse settings…");
        }
    }
    readonly property string detailLine: {
        if (deviceState !== "ready")
            return "";
        const details = [];
        if (info.dpi !== null && info.dpi !== undefined)
            details.push(Number(info.dpi) + " DPI");
        if (info.pollingRateHz !== null && info.pollingRateHz !== undefined)
            details.push(Number(info.pollingRateHz) + " Hz");
        if (info.firmware)
            details.push(tr("Mouse") + " " + String(info.firmware));
        if (info.receiverFirmware)
            details.push(tr("Receiver") + " " + String(info.receiverFirmware));
        return details.join(" · ");
    }

    function tr(text) {
        return I18n.trFor("deviceSettings", text);
    }

    function setMessage(text) {
        message = text;
        if (text.length > 0)
            messageClearTimer.restart();
        else
            messageClearTimer.stop();
    }

    function notify(title, body, isError) {
        if (notificationsEnabled)
            notificationRequested(title, body, !!isError);
    }

    function trimEnd(value) {
        return String(value).replace(/[\r\n\s]+$/, "");
    }

    Timer {
        id: messageClearTimer
        interval: 8000
        onTriggered: root.message = "";
    }

    function terminateProcess(process) {
        if (!process || !process.running)
            return;

        process.terminationRequested = true;
        const pid = Number(process.processId);
        if (isFinite(pid) && pid > 0) {
            if (processLauncher.length > 0)
                Quickshell.execDetached([processKiller, "-KILL", "--", "-" + pid]);
            else
                process.signal(15);
        } else {
            process.running = false;
        }
    }

    Process {
        id: commandProcess

        property var activeRequest: null
        property bool exitObserved: false
        property bool terminationRequested: false
        property string output: ""
        property string errorOutput: ""

        running: false
        stdout: StdioCollector {
            onStreamFinished: commandProcess.output = text || "";
        }
        stderr: StdioCollector {
            onStreamFinished: commandProcess.errorOutput = text || "";
        }
        onExited: (exitCode, exitStatus) => {
            commandProcess.exitObserved = true;
            root.completePending(exitCode, exitStatus, false);
        }
        onStarted: {
            if (terminationRequested)
                root.terminateProcess(commandProcess);
        }
        onRunningChanged: {
            if (!running) {
                if (!commandProcess.exitObserved && commandProcess.activeRequest && !commandProcess.activeRequest.completionEmitted)
                    root.completePending(127, 0, true);
                commandProcess.exitObserved = false;
            }
        }
    }

    function startPending() {
        if (destroying || !pending || pending.process || commandProcess.running)
            return;

        const request = pending;
        request.process = commandProcess;
        commandProcess.activeRequest = request;
        commandProcess.terminationRequested = false;
        commandProcess.exitObserved = false;
        commandProcess.output = "";
        commandProcess.errorOutput = "";
        const prefix = processLauncher.length > 0 ? [processLauncher, "--wait"] : [];
        commandProcess.command = prefix.concat([gwolvesPath]).concat(request.args);
        commandProcess.running = true;
    }

    function completePending(exitCode, exitStatus, failedToStart) {
        const request = commandProcess.activeRequest;
        if (!request || request.completionEmitted)
            return;
        request.completionEmitted = true;
        commandProcess.activeRequest = null;

        if (pending === request) {
            pending = null;
            commandProcess.activeRequest = null;
            actionTimeoutTimer.stop();
            statusTimeoutTimer.stop();

            if (!request.isBackground)
                busy = false;

            if (request.timedOut) {
                if (request.isBackground) {
                    if (deviceState === "loading")
                        deviceState = "error";
                    setMessage(tr("Mouse status timed out. Move the mouse to wake it, then refresh."));
                } else {
                    setMessage(tr("Mouse command timed out. Move the mouse to wake it, then retry."));
                    notify(tr("G-Wolves command timed out"), message, true);
                }
                if (!destroying)
                    Qt.callLater(root.refreshStatus);
            } else if (!request.cancelled) {
                const output = commandProcess.output;
                if (request.onDone)
                    request.onDone(output, exitCode, exitStatus, commandProcess.errorOutput, failedToStart);
            }
        }
        startPending();
    }

    function cancelPending() {
        const request = pending;
        if (!request)
            return;

        pending = null;
        request.cancelled = true;
        actionTimeoutTimer.stop();
        statusTimeoutTimer.stop();

        if (request.process)
            terminateProcess(request.process);

        if (!request.isBackground)
            busy = false;
    }

    function run(args, label, isBackground, onDone) {
        if (pending) {
            if (pending.isBackground)
                cancelPending();
            else
                return false;
        }

        cmdSeq += 1;
        pending = {
            "generation": cmdSeq,
            "args": args,
            "label": label,
            "isBackground": !!isBackground,
            "onDone": onDone,
            "process": null,
            "cancelled": false,
            "timedOut": false,
            "completionEmitted": false
        };

        if (isBackground)
            statusTimeoutTimer.restart();
        else {
            busy = true;
            actionTimeoutTimer.restart();
        }

        startPending();
        return true;
    }

    Timer {
        id: actionTimeoutTimer
        interval: root.actionTimeoutMs
        onTriggered: {
            if (!root.pending)
                return;
            root.pending.timedOut = true;
            if (root.pending.process)
                root.terminateProcess(root.pending.process);
        }
    }

    Timer {
        id: statusTimeoutTimer
        interval: root.statusTimeoutMs
        onTriggered: {
            if (!root.pending)
                return;
            root.pending.timedOut = true;
            if (root.pending.process)
                root.terminateProcess(root.pending.process);
        }
    }

    Timer {
        id: pollTimer
        interval: Math.max(2, root.effectivePollInterval) * 1000
        repeat: true
        running: !root.destroying
        onTriggered: root.refreshStatus()
    }

    function applyStatus(out, code, exitStatus, errorText, failedToStart) {
        if (code !== 0 || failedToStart) {
            deviceState = "error";
            const detail = trimEnd(errorText || out);
            if (detail.length > 0)
                setMessage(detail.split("\n").pop());
            return;
        }

        try {
            const snapshot = JSON.parse(trimEnd(out));
            if (!snapshot || typeof snapshot !== "object" || Array.isArray(snapshot))
                throw new Error("Invalid status output");

            info = snapshot;
            if (!snapshot.connected) {
                deviceState = "unavailable";
                setMessage(snapshot.error ? String(snapshot.error) : "");
            } else if (snapshot.asleep) {
                deviceState = "asleep";
            } else {
                deviceState = "ready";
            }
        } catch (error) {
            deviceState = "error";
            setMessage(tr("Could not parse mouse status"));
        }
    }

    function refreshStatus() {
        if (destroying || busy || pending)
            return;
        run(["status", "--json"], "status", true, applyStatus);
    }

    function applyActionResult(out, code, exitStatus, errorText, failedToStart, label) {
        let payload = null;
        try {
            payload = JSON.parse(trimEnd(out));
        } catch (error) {
            payload = null;
        }

        if (code !== 0 || failedToStart || !payload || payload.ok !== true) {
            const errorMessage = payload && payload.error
                ? String(payload.error)
                : trimEnd(errorText || out).split("\n").pop();
            const messageText = errorMessage.length > 0 ? errorMessage : tr("Could not update ") + label;
            setMessage(messageText);
            notify(tr("G-Wolves ") + label + tr(" failed"), messageText, true);
            return;
        }

        setMessage(label + tr(" updated"));
        notify(tr("G-Wolves ") + label, label + tr(" updated"), false);
        if (!destroying)
            Qt.callLater(root.refreshStatus);
    }

    function runAction(args, label) {
        if (destroying)
            return false;
        if (busy || (pending && !pending.isBackground)) {
            setMessage(tr("Still running the previous mouse command."));
            return false;
        }
        return run(args.concat(["--json"]), label, false, function(out, code, exitStatus, errorText, failedToStart) {
            root.applyActionResult(out, code, exitStatus, errorText, failedToStart, label);
        });
    }

    function setDpi(value) {
        return runAction(["set", "dpi", String(Math.round(Number(value)))], tr("DPI"));
    }

    function setPollingRate(value) {
        return runAction(["set", "polling-rate", String(Math.round(Number(value)))], tr("Polling rate"));
    }

    function setLod(value) {
        return runAction(["set", "lod", String(value)], tr("Lift-off distance"));
    }

    function setDebounce(value) {
        return runAction(["set", "debounce", String(Math.round(Number(value)))], tr("Debounce"));
    }

    function setSleep(seconds) {
        return runAction(["set", "sleep", String(Math.round(Number(seconds)))], tr("Sleep timeout"));
    }

    function setMotionSync(value) {
        return runAction(["set", "motion-sync", value ? "on" : "off"], tr("Motion sync"));
    }

    function setAngleSnapping(value) {
        return runAction(["set", "angle-snapping", value ? "on" : "off"], tr("Angle snapping"));
    }

    function setRippleControl(value) {
        return runAction(["set", "ripple-control", value ? "on" : "off"], tr("Ripple control"));
    }

    function setPerformanceMode(value) {
        return runAction(["set", "performance-mode", value ? "on" : "off"], tr("Performance mode"));
    }

    function setButton(button, action) {
        return runAction(["button", String(button), String(action)], tr("Button") + " " + String(button));
    }

    onPopupOpenChanged: {
        if (initialized && popupOpen && !busy)
            refreshStatus();
    }

    Component.onCompleted: {
        initialized = true;
        Qt.callLater(refreshStatus);
    }
    Component.onDestruction: {
        destroying = true;
        pollTimer.stop();
        messageClearTimer.stop();
        if (pending)
            cancelPending();
    }
}
