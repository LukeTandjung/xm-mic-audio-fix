import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common

Item {
    id: root

    property string xmPath: "xm"
    property string processLauncher: "setsid"
    property string processKiller: "kill"
    property int pollInterval: 2
    property bool popupOpen: false
    property bool notificationsEnabled: true

    property int actionTimeoutMs: 90000
    property int statusTimeoutMs: 4000
    property int volumeTimeoutMs: 15000
    readonly property int volumeHoldMs: 1500

    property string headsetState: "loading"
    readonly property string visualState: busy || testing ? "busy" : headsetState
    property bool busy: false
    property bool testing: false
    property int testCountdown: 5
    property int micTestGeneration: 0
    property string message: ""
    property var info: ({})
    property var testResult: null
    property var liveLevels: []

    property bool confirmVisible: false
    property string confirmTitle: ""
    property string confirmBody: ""

    readonly property bool ableToRun: !busy && !testing
    readonly property bool connected: headsetState === "a2dp" || headsetState === "hfp" || headsetState === "off"
    readonly property bool ableToSwitch: ableToRun && connected
    readonly property string deviceName: info.device ? String(info.device) : tr("XM Headset")
    readonly property string compactLabel: {
        if (busy)
            return tr("Working…");
        if (testing)
            return tr("Mic test…");
        switch (headsetState) {
        case "a2dp": return "A2DP";
        case "hfp": return "HFP";
        case "off": return tr("Off");
        case "none": return tr("No headset");
        case "error": return tr("Error");
        default: return tr("Loading…");
        }
    }
    readonly property string iconName: {
        if (headsetState === "none")
            return "bluetooth_disabled";
        if (headsetState === "error")
            return "warning";
        if (headsetState === "off")
            return "headphones";
        return "headset_mic";
    }
    readonly property string statusLine: {
        if (busy)
            return tr("Working…");
        if (testing)
            return tr("Recording microphone…");
        switch (headsetState) {
        case "a2dp": return tr("Music · A2DP · no XM microphone");
        case "hfp": return tr("Call · HFP · microphone + speaker");
        case "off": return tr("Connected · audio profile off");
        case "none": return tr("No connected headset");
        case "error": return tr("Headset state unavailable");
        default: return tr("Reading headset state…");
        }
    }
    readonly property string detailLine: {
        const details = [];
        if (info.profile)
            details.push(String(info.profile));
        if (info.codec)
            details.push(String(info.codec));
        if (info.battery !== null && info.battery !== undefined)
            details.push(Number(info.battery) + "%");
        return details.join(" · ");
    }

    property var pending: null
    property int cmdSeq: 0

    property string liveLevelFile: ""
    property int liveLevelCount: 0

    property var volumeQueue: ({})
    property var volumeQueueOrder: []
    property int volumeSeq: 0
    property real volumeHoldUntil: 0
    readonly property var volumeControls: ({
        "speaker": { "cmd": "volume", "level": "speaker_volume", "muted": "speaker_muted" },
        "mic": { "cmd": "mic-volume", "level": "mic_volume", "muted": "mic_muted" }
    })

    property bool destroying: false

    signal notificationRequested(string title, string body, bool isError)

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

    Timer {
        id: messageClearTimer
        interval: 8000
        onTriggered: root.message = "";
    }

    Process {
        id: primaryProcess

        property var activeRequest: null
        property bool exitObserved: false
        property bool terminationRequested: false
        property string output: ""
        property string errorOutput: ""

        running: false
        stdout: StdioCollector {
            onStreamFinished: primaryProcess.output = text || "";
        }
        stderr: StdioCollector {
            onStreamFinished: primaryProcess.errorOutput = text || "";
        }
        onExited: (exitCode, exitStatus) => {
            exitObserved = true;
            root.completePrimary(exitCode, exitStatus, false);
        }
        onStarted: {
            if (terminationRequested)
                root.terminateProcess(primaryProcess);
        }
        onRunningChanged: {
            if (!running) {
                if (!exitObserved && activeRequest && !activeRequest.completionEmitted)
                    root.completePrimary(127, 0, true);
                exitObserved = false;
                root.startPendingPrimary();
            }
        }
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
            // QProcess::terminate() is a no-op while NotStarted. If startup
            // wins the race, onStarted retries now that a real PID exists.
            process.running = false;
        }
    }

    function startPendingPrimary() {
        if (destroying || !pending || pending.process || primaryProcess.running)
            return;

        const request = pending;
        const prefix = processLauncher.length > 0 ? [processLauncher, "--wait"] : [];
        request.process = primaryProcess;
        primaryProcess.activeRequest = request;
        primaryProcess.terminationRequested = false;
        primaryProcess.exitObserved = false;
        primaryProcess.output = "";
        primaryProcess.errorOutput = "";
        primaryProcess.command = prefix.concat([xmPath]).concat(request.args);
        primaryProcess.running = true;
    }

    function completePrimary(exitCode, exitStatus, failedToStart) {
        const request = primaryProcess.activeRequest;
        if (!request || request.completionEmitted)
            return;
        request.completionEmitted = true;
        primaryProcess.activeRequest = null;

        const isCurrent = pending === request;
        if (isCurrent) {
            pending = null;
            actionTimeoutTimer.stop();
            statusTimeoutTimer.stop();

            if (!request.isBackground) {
                if (request.quiet) {
                    testing = false;
                    testCountdownTimer.stop();
                    ingestLiveLevels(liveFile.text());
                    stopLiveMeter();
                } else {
                    busy = false;
                }
            }

            if (request.timedOut) {
                if (request.isBackground) {
                    headsetState = "error";
                } else if (request.quiet) {
                    setMessage(tr("The mic test timed out. Try Reconnect, then test again."));
                } else {
                    setMessage(tr("That command timed out. The headset may be asleep."));
                    notify("xm " + request.label + tr(" timed out"), message, true);
                }
                if (!destroying)
                    refreshInfo();
            } else {
                if (request.isBackground && (exitCode !== 0 || failedToStart)) {
                    headsetState = "error";
                    const errorText = trimEnd(primaryProcess.errorOutput || primaryProcess.output);
                    if (errorText.length > 0)
                        setMessage(errorText.split("\n").pop());
                }
                if (!request.cancelled && request.onDone)
                    request.onDone(primaryProcess.output, exitCode, exitStatus, primaryProcess.errorOutput);
            }
        }

        startPendingPrimary();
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

        if (request.quiet) {
            testing = false;
            testCountdownTimer.stop();
            stopLiveMeter();
        } else if (!request.isBackground) {
            busy = false;
        }
    }

    function run(args, label, isBackground, onDone, options) {
        const opts = options || ({});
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
            "quiet": !!opts.quiet,
            "micTestGeneration": opts.micTestGeneration || 0,
            "onDone": onDone,
            "process": null,
            "cancelled": false,
            "timedOut": false
        };

        if (isBackground)
            statusTimeoutTimer.restart();
        else {
            if (opts.quiet)
                testing = true;
            else
                busy = true;
            actionTimeoutTimer.restart();
        }

        startPendingPrimary();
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
        interval: Math.max(1, root.pollInterval) * 1000
        repeat: true
        running: !root.destroying
        onTriggered: root.refreshStatus()
    }

    Timer {
        id: infoRefreshTimer
        interval: 12000
        repeat: true
        running: root.popupOpen && !root.destroying
        onTriggered: root.refreshInfo();
    }

    function trimEnd(value) {
        return String(value).replace(/[\r\n\s]+$/, "");
    }

    function refreshStatus() {
        if (busy || testing || pending)
            return;

        run(["status", "--machine"], "status", true, function(out, code) {
            const token = trimEnd(out);
            if (code === 0 && ["a2dp", "hfp", "off", "none", "error"].indexOf(token) >= 0) {
                headsetState = token;
                if (token !== "hfp")
                    testResult = null;
                if (["a2dp", "hfp", "off"].indexOf(token) >= 0 && message.indexOf(tr("timed out")) >= 0)
                    message = "";
            } else {
                headsetState = "error";
            }
        });
    }

    function refreshInfo() {
        if (destroying || busy || testing || (pending && pending.label === "info"))
            return;
        run(["info", "--json"], "info", true, applyInfo);
    }

    function applyInfo(out, code) {
        if (code !== 0)
            return;

        try {
            const snapshot = JSON.parse(trimEnd(out));
            if (!snapshot || typeof snapshot !== "object" || Array.isArray(snapshot))
                return;

            if (volumeInFlight()) {
                for (const which in volumeControls) {
                    const control = volumeControls[which];
                    if (info[control.level] !== undefined)
                        snapshot[control.level] = info[control.level];
                    if (info[control.muted] !== undefined)
                        snapshot[control.muted] = info[control.muted];
                }
            }

            info = snapshot;
            if (["a2dp", "hfp", "off", "none", "error"].indexOf(snapshot.state) >= 0)
                headsetState = snapshot.state;
        } catch (error) {
            // Keep the last valid device snapshot when output is malformed.
        }
    }

    onPopupOpenChanged: {
        if (popupOpen) {
            refreshInfo();
        } else {
            micTestGeneration += 1;
            if (pending && (pending.quiet || pending.micTestGeneration > 0))
                cancelPending();
            testing = false;
            testCountdownTimer.stop();
            stopLiveMeter();
            testResult = null;
            liveLevels = [];
            cancelConfirm();
        }
    }

    Timer {
        id: testCountdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            if (root.testCountdown > 0)
                root.testCountdown -= 1;
        }
    }

    FileView {
        id: liveFile
        path: root.liveLevelFile
        printErrors: false
        onLoaded: root.ingestLiveLevels(text());
    }

    Timer {
        id: liveMeterTimer
        interval: 120
        repeat: true
        running: root.testing && root.liveLevelFile.length > 0
        onTriggered: liveFile.reload();
    }

    function ingestLiveLevels(output) {
        if (!testing || !output)
            return;

        let complete = String(output);
        if (complete.charAt(complete.length - 1) !== "\n") {
            const cut = complete.lastIndexOf("\n");
            if (cut < 0)
                return;
            complete = complete.slice(0, cut + 1);
        }

        const lines = complete.split("\n").filter(line => line.trim().length > 0);
        for (let index = liveLevelCount; index < lines.length; index += 1)
            appendLiveLevel(Number(lines[index]));
        liveLevelCount = Math.max(liveLevelCount, lines.length);
    }

    function appendLiveLevel(value) {
        if (!isFinite(value))
            return;
        const next = liveLevels.slice();
        next.push(Math.max(0, Math.min(1, value)));
        while (next.length > 50)
            next.shift();
        liveLevels = next;
    }

    function startLiveMeter() {
        liveLevels = [];
        liveLevelCount = 0;
        liveLevelFile = "/tmp/xm-live-" + Date.now() + "-" + Math.floor(Math.random() * 1000000) + ".txt";
    }

    function stopLiveMeter() {
        const path = liveLevelFile;
        liveLevelFile = "";
        if (path.length > 0)
            Quickshell.execDetached(["rm", "-f", "--", path]);
    }

    Process {
        id: volumeProcess

        property var activeRequest: null
        property bool exitObserved: false
        property bool terminationRequested: false
        property string output: ""
        property string errorOutput: ""

        running: false
        stdout: StdioCollector {
            onStreamFinished: volumeProcess.output = text || "";
        }
        stderr: StdioCollector {
            onStreamFinished: volumeProcess.errorOutput = text || "";
        }
        onExited: (exitCode, exitStatus) => {
            exitObserved = true;
            root.completeVolume(exitCode, false);
        }
        onStarted: {
            if (terminationRequested)
                root.terminateProcess(volumeProcess);
        }
        onRunningChanged: {
            if (!running) {
                if (!exitObserved && activeRequest && !activeRequest.completionEmitted)
                    root.completeVolume(127, true);
                exitObserved = false;
                root.flushVolume();
            }
        }
    }

    function volumeInFlight() {
        return volumeProcess.activeRequest !== null || volumeQueueOrder.length > 0 || Date.now() < volumeHoldUntil;
    }

    function queueVolume(key, args) {
        const queue = volumeQueue;
        queue[key] = args;
        volumeQueue = queue;
        const order = volumeQueueOrder.filter(item => item !== key);
        order.push(key);
        volumeQueueOrder = order;
        volumeHoldUntil = Date.now() + volumeHoldMs;
        volumeSettleTimer.restart();
        flushVolume();
    }

    function flushVolume() {
        if (destroying || volumeProcess.running || volumeGapTimer.running || volumeQueueOrder.length === 0)
            return;

        const order = volumeQueueOrder.slice();
        const key = order.shift();
        volumeQueueOrder = order;
        const queue = volumeQueue;
        const args = queue[key];
        delete queue[key];
        volumeQueue = queue;

        volumeSeq += 1;
        const request = { "generation": volumeSeq, "args": args, "timedOut": false };
        const prefix = processLauncher.length > 0 ? [processLauncher, "--wait"] : [];
        volumeProcess.activeRequest = request;
        volumeProcess.terminationRequested = false;
        volumeProcess.exitObserved = false;
        volumeProcess.output = "";
        volumeProcess.errorOutput = "";
        volumeProcess.command = prefix.concat([xmPath]).concat(args);
        volumeGapTimer.restart();
        volumeTimeoutTimer.restart();
        volumeProcess.running = true;
    }

    function completeVolume(exitCode, failedToStart) {
        const request = volumeProcess.activeRequest;
        if (!request || request.completionEmitted)
            return;
        request.completionEmitted = true;
        volumeProcess.activeRequest = null;
        volumeTimeoutTimer.stop();

        if (request.timedOut)
            setMessage(tr("The volume command timed out."));
        else if (exitCode !== 0 || failedToStart) {
            const errorText = trimEnd(volumeProcess.errorOutput || volumeProcess.output);
            setMessage(errorText.length > 0 ? errorText.split("\n").pop() : tr("Could not change the volume."));
        }

        flushVolume();
    }

    Timer {
        id: volumeGapTimer
        interval: 60
        onTriggered: root.flushVolume();
    }

    Timer {
        id: volumeTimeoutTimer
        interval: root.volumeTimeoutMs
        onTriggered: {
            if (!root.volumeProcess.activeRequest)
                return;
            root.volumeProcess.activeRequest.timedOut = true;
            root.terminateProcess(root.volumeProcess);
        }
    }

    Timer {
        id: volumeSettleTimer
        interval: root.volumeHoldMs + 100
        onTriggered: {
            if (root.volumeInFlight())
                restart();
            else
                root.refreshInfo();
        }
    }

    function patchInfo(fields) {
        const next = {};
        const current = info || ({});
        for (const key in current)
            next[key] = current[key];
        for (const key in fields)
            next[key] = fields[key];
        info = next;
    }

    function setVolume(which, value) {
        const control = volumeControls[which];
        if (!control)
            return;

        const level = Math.max(0, Math.min(100, Math.round(Number(value) || 0)));
        const fields = {};
        fields[control.level] = level;
        const wasMuted = info[control.muted] === true;
        if (wasMuted)
            fields[control.muted] = false;
        patchInfo(fields);
        queueVolume(which + "-level", [control.cmd, String(level)]);
        if (wasMuted)
            queueVolume(which + "-mute", [control.cmd, "unmute"]);
    }

    function setMute(which, muted) {
        const control = volumeControls[which];
        if (!control)
            return;
        const fields = {};
        fields[control.muted] = !!muted;
        patchInfo(fields);
        queueVolume(which + "-mute", [control.cmd, muted ? "mute" : "unmute"]);
    }

    function doCall() {
        switchProfile("call", tr("Call profile on: mic + speaker both work."));
    }

    function doMusic() {
        testResult = null;
        switchProfile("music", tr("Music profile on: hi-fi, no mic."));
    }

    function switchProfile(command, successMessage) {
        if (!ableToSwitch)
            return;
        setMessage(tr("Switching to ") + command + "…");
        if (!run([command], command, false, function(out, code, exitStatus) {
            if (code === 0 && exitStatus === 0) {
                headsetState = command === "call" ? "hfp" : "a2dp";
                setMessage(successMessage);
                notify("xm " + command, successMessage, false);
            } else {
                const failure = tr("xm ") + command + tr(" failed (exit ") + code + ").";
                setMessage(failure);
                notify("xm " + command + tr(" failed"), failure, true);
            }
            refreshInfo();
        }))
            setMessage(tr("Still running the previous command."));
    }

    function doTest() {
        if (!connected || !ableToRun)
            return;
        testResult = null;
        micTestGeneration += 1;
        const generation = micTestGeneration;

        if (headsetState !== "hfp") {
            setMessage(tr("Switching to Call for the mic test…"));
            if (!run(["call"], "call", false, function(out, code, exitStatus) {
                if (code === 0 && exitStatus === 0) {
                    setMessage("");
                    headsetState = "hfp";
                    if (!run(["info", "--json"], "info", false, function(output, infoCode) {
                        applyInfo(output, infoCode);
                        startMicTest(generation);
                    }, { "micTestGeneration": generation }))
                        startMicTest(generation);
                } else {
                    setMessage(tr("Could not switch to Call. Try Reconnect, then test again."));
                    refreshInfo();
                }
            }, { "micTestGeneration": generation }))
                setMessage(tr("Still running the previous command."));
            return;
        }
        startMicTest(generation);
    }

    function startMicTest(generation) {
        if (testing || destroying || !popupOpen || generation !== micTestGeneration)
            return;

        startLiveMeter();
        testCountdown = 5;
        testCountdownTimer.restart();
        setMessage("");

        const args = ["test", "--json", "--live-file", liveLevelFile];
        if (!run(args, "test", false, function(out, code) {
            let result = null;
            try {
                result = JSON.parse(trimEnd(out));
            } catch (error) {
                result = null;
            }
            if (!result || typeof result !== "object" || Array.isArray(result)) {
                result = {
                    "ok": false,
                    "verdict": "error",
                    "label": "ERROR",
                    "message": tr("xm test returned an unexpected result"),
                    "levels": []
                };
            }
            testResult = result;

            let notification;
            if (result.ok === false)
                notification = tr("No microphone available - try Reconnect.");
            else if (result.verdict === "live")
                notification = tr("LIVE - microphone is working (") + Number(result.peak_dbfs).toFixed(1) + " dBFS)";
            else if (result.verdict === "quiet")
                notification = tr("QUIET - move closer or raise the headset mic volume");
            else
                notification = tr("SILENT - try Reconnect, then test again");
            notify("xm test", notification, result.ok === false || result.verdict === "silent");
            refreshInfo();
        }, { "quiet": true, "micTestGeneration": generation })) {
            testing = false;
            testCountdownTimer.stop();
            stopLiveMeter();
            setMessage(tr("Still running the previous command."));
        }
    }

    function doConnection() {
        if (!ableToRun || (headsetState !== "none" && !connected))
            return;
        const action = connected ? "disconnect" : "connect";
        testResult = null;
        setMessage(action === "connect" ? tr("Connecting the headset…") : tr("Disconnecting the headset…"));
        if (!run([action], action, false, function(out, code, exitStatus, error) {
            const failure = trimEnd(error || out);
            setMessage(code === 0
                ? (action === "connect" ? tr("Headset connected.") : tr("Headset disconnected."))
                : (failure || tr("Could not change the headset connection.")));
            refreshInfo();
        }))
            setMessage(tr("Still running the previous command."));
    }

    function doReset() {
        runRecovery("reconnect", tr("Reconnecting the headset (up to ~60 seconds)…"), tr("Headset link reset."));
    }

    function doFix() {
        runRecovery("fix", tr("Fixing for a meeting (reconnect + Call)…"), tr("Ready for the meeting: mic + speaker."));
    }

    function runRecovery(command, startMessage, successMessage) {
        if (!ableToRun)
            return;
        testResult = null;
        setMessage(startMessage);
        if (!run([command], command, false, function(out, code) {
            const result = code === 0 ? successMessage : "xm " + command + tr(" failed (exit ") + code + ").";
            setMessage(result);
            notify("xm " + command, result, code !== 0);
            refreshInfo();
        }))
            setMessage(tr("Still running the previous command."));
    }

    function askConfirm() {
        confirmTitle = tr("Restore audio defaults?");
        confirmBody = tr("This removes the xm WirePlumber drop-in and restarts WirePlumber, turning automatic A2DP/HFP switching back on. Declarative configuration may restore the drop-in on the next activation.");
        confirmVisible = true;
    }

    function cancelConfirm() {
        confirmVisible = false;
        confirmTitle = "";
        confirmBody = "";
    }

    function doRestoreDefaults(confirmationRequired) {
        if (!ableToRun)
            return;
        if (confirmationRequired) {
            askConfirm();
            return;
        }
        runResetDefaults();
    }

    function runResetDefaults() {
        cancelConfirm();
        setMessage(tr("Restoring WirePlumber defaults…"));
        if (!run(["defaults-reset"], "defaults", false, function(out, code) {
            const result = code === 0 ? tr("WirePlumber defaults restored.") : tr("Could not restore defaults (exit ") + code + ").";
            setMessage(result);
            notify("xm defaults", result, code !== 0);
            refreshInfo();
        }))
            setMessage(tr("Still running the previous command."));
    }

    Component.onCompleted: Qt.callLater(refreshInfo)
    Component.onDestruction: {
        destroying = true;
        cancelPending();
        if (volumeProcess)
            terminateProcess(volumeProcess);
        stopLiveMeter();
    }
}
