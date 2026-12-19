import QtQuick
import Quickshell
import Quickshell.Io
import "./dms" as Dms

Scope {
    id: root

    property int step: 0
    property bool controlBusy: false
    property bool wakeRequested: false
    property bool asleepRefreshRequested: false

    function fail(reason) {
        console.error("GWOLVES_CONTROLLER_FAIL: " + reason);
        Qt.exit(1);
    }

    function control(values) {
        if (root.controlBusy)
            return false;
        root.controlBusy = true;
        controlProcess.command = [Quickshell.env("GWOLVES_TEST_FIXTURE"), "control", values];
        controlProcess.running = true;
        return true;
    }

    Dms.MouseController {
        id: controller
        gwolvesPath: Quickshell.env("GWOLVES_TEST_FIXTURE")
        pollInterval: 30
        statusTimeoutMs: 1200
        actionTimeoutMs: 1500
        popupOpen: true
    }

    Timer {
        id: tick
        interval: 60
        repeat: true
        running: true
        onTriggered: {
            if (root.step === 0) {
                if (controller.deviceState === "error")
                    root.fail("initial status failed: " + controller.message);
                if (controller.deviceState === "ready" && controller.info.dpi === 1600) {
                    if (controller.info.name !== "G-Wolves Fenrir Pro" || controller.info.batteryPercent !== 65)
                        root.fail("initial identity/battery mismatch: " + JSON.stringify(controller.info));
                    controller.setDpi(800);
                    root.step = 1;
                }
            } else if (root.step === 1) {
                if (!controller.busy && controller.info.dpi === 800) {
                    controller.setPollingRate(4000);
                    root.step = 2;
                }
            } else if (root.step === 2) {
                if (!controller.busy && controller.info.pollingRateHz === 4000) {
                    controller.setMotionSync(false);
                    root.step = 3;
                }
            } else if (root.step === 3) {
                if (!controller.busy && controller.info.motionSync === false) {
                    controller.setSleep(120);
                    root.step = 4;
                }
            } else if (root.step === 4) {
                if (!controller.busy && controller.info.sleepSeconds === 120) {
                    controller.setButton("Back", "DPI Loop");
                    root.step = 5;
                }
            } else if (root.step === 5) {
                if (!controller.busy && controller.info.buttonMappings && controller.info.buttonMappings.Back === "DPI Loop") {
                    if (root.control("asleep=1")) {
                        root.step = 6;
                    }
                }
            } else if (root.step === 6) {
                if (root.controlBusy || controller.busy)
                    return;
                if (controller.deviceState === "error")
                    root.fail("asleep status failed: " + controller.message);
                if (!root.asleepRefreshRequested) {
                    root.asleepRefreshRequested = true;
                    controller.refreshStatus();
                    return;
                }
                if (controller.deviceState !== "asleep")
                    return;
                if (root.control("asleep=0"))
                    root.step = 7;
            } else if (root.step === 7) {
                if (root.controlBusy || controller.busy)
                    return;
                if (controller.deviceState === "error")
                    root.fail("wake status failed: " + controller.message);
                if (!root.wakeRequested) {
                    root.wakeRequested = true;
                    controller.refreshStatus();
                    return;
                }
                if (controller.deviceState !== "ready" || controller.info.sleepSeconds !== 120)
                    return;
                if (root.control("fail=dpi"))
                    root.step = 8;
            } else if (root.step === 8) {
                if (root.controlBusy || controller.busy)
                    return;
                if (controller.setDpi(1600))
                    root.step = 9;
            } else if (root.step === 9) {
                if (controller.busy)
                    return;
                if (controller.message.indexOf("simulated failure for dpi") < 0)
                    root.fail("failure message missing: " + controller.message);
                if (controller.info.dpi !== 800)
                    root.fail("failed DPI write changed state: " + controller.info.dpi);
                console.info("GWOLVES_CONTROLLER_SMOKE_PASS");
                Qt.exit(0);
            }
        }
    }

    Process {
        id: controlProcess
        stdout: StdioCollector {
            onStreamFinished: root.controlBusy = false;
        }
        onExited: exitCode => {
            if (exitCode !== 0)
                root.fail("control process failed");
            root.controlBusy = false;
        }
    }

    Timer {
        interval: 30000
        running: true
        onTriggered: root.fail("scenario deadline at step " + root.step + " state=" + controller.deviceState + " message=" + controller.message)
    }

    Component.onDestruction: {
        if (controller.pending && controller.pending.process)
            controller.terminateProcess(controller.pending.process);
    }
}
