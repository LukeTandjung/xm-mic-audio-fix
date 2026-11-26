import QtQuick
import Quickshell
import Quickshell.Io
import "./dms" as Dms

Scope {
    id: root

    property int step: 0

    function fail(reason) {
        console.error("DMS_CONTROLLER_FAIL: " + reason);
        Qt.exit(1);
    }

    Dms.XmController {
        id: controller
        xmPath: Quickshell.env("XM_TEST_FIXTURE")
        pollInterval: 30
        actionTimeoutMs: 1000
        statusTimeoutMs: 500
        volumeTimeoutMs: 1000
        popupOpen: true

        onInfoChanged: {
            if (root.step === 0 && info.device === "Controller Fixture") {
                root.step = -1;
                Qt.callLater(function() {
                    if (controller.headsetState !== "a2dp" || controller.info.battery !== 91)
                        root.fail("initial info did not match fixture: " + controller.headsetState + " " + JSON.stringify(controller.info));
                    root.step = 1;
                    controller.doCall();
                    controller.doCall();
                });
            }
        }
        onBusyChanged: {
            if (busy)
                return;
            if (root.step === 1) {
                Qt.callLater(function() {
                    if (root.step !== 1)
                        return;
                    if (controller.headsetState !== "hfp")
                        root.fail("Call did not select HFP: " + controller.headsetState);
                    root.step = 2;
                    controller.doMusic();
                });
            } else if (root.step === 2) {
                Qt.callLater(function() {
                    if (root.step !== 2)
                        return;
                    if (controller.headsetState !== "a2dp")
                        root.fail("Music did not select A2DP: " + controller.headsetState);
                    root.step = 3;
                    controller.setVolume("speaker", 10);
                    controller.setVolume("speaker", 20);
                    controller.setVolume("speaker", 35);
                    controller.setMute("mic", true);
                    volumeReadbackTimer.restart();
                });
            } else if (root.step === 5) {
                Qt.callLater(function() {
                    if (controller.message.indexOf("timed out") < 0)
                        root.fail("hung Call did not report its timeout: " + controller.message);
                    root.step = 6;
                    controlProcess.command = [Quickshell.env("XM_TEST_FIXTURE"), "reset"];
                    controlProcess.running = true;
                });
            }
        }
        onTestResultChanged: {
            if (root.step !== 4 || !testResult)
                return;
            if (testResult.verdict !== "live" || liveLevels.length === 0)
                root.fail("mic test verdict or live waveform missing");
            root.step = 5;
            actionTimeoutMs = 250;
            controlProcess.running = true;
        }
    }

    Timer {
        id: volumeReadbackTimer
        interval: 1800
        onTriggered: {
            if (root.step !== 3)
                return;
            if (controller.info.speaker_volume !== 35 || controller.info.mic_muted !== true)
                root.fail("volume newest-value/readback mismatch: " + JSON.stringify(controller.info));
            root.step = 4;
            controller.doTest();
        }
    }

    Process {
        id: controlProcess
        command: [Quickshell.env("XM_TEST_FIXTURE"), "control", "hang=call"]
        running: false
        onExited: exitCode => {
            if (exitCode !== 0)
                root.fail("could not update command fixture");
            if (root.step === 5) {
                controller.doCall();
            } else if (root.step === 6) {
                root.step = 7;
                controller.headsetState = "a2dp";
                controller.doTest();
                controller.popupOpen = false;
                controller.popupOpen = true;
                closeCheckTimer.restart();
            }
        }
    }

    Timer {
        id: closeCheckTimer
        interval: 700
        onTriggered: {
            if (controller.testing || controller.testResult !== null)
                root.fail("popup close/reopen allowed a stale mic test to start");
            console.info("DMS_CONTROLLER_SMOKE_PASS");
            Qt.exit(0);
        }
    }

    Timer {
        interval: 60000
        running: true
        onTriggered: root.fail("scenario deadline at step " + root.step + " state=" + controller.headsetState + " message=" + controller.message + " testing=" + controller.testing + " popupOpen=" + controller.popupOpen + " generation=" + controller.micTestGeneration + " pending=" + (controller.pending && controller.pending.label));
    }

    Component.onDestruction: {
        if (controller.pending && controller.pending.process)
            controller.terminateProcess(controller.pending.process);
    }
}
