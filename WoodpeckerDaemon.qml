import QtQuick
import Quickshell.Io
import qs.Services
import "WoodpeckerLogic.js" as Logic

Item {
    id: root

    property var pluginService: null
    property string pluginId: ""

    property string serverUrl: ""
    property string tokenCommand: ""
    readonly property bool configured: serverUrl !== "" && tokenCommand !== ""

    property var runs: []
    property int ackAt: -1
    property bool connected: false
    property bool ready: false
    property bool restarting: false
    property string problem: ""
    property int retryDelay: 5000

    readonly property string script: Qt.resolvedUrl("woodpecker.sh").toString().replace("file://", "")
    readonly property var scriptEnvironment: ({
            "WOODPECKER_URL": serverUrl,
            "WOODPECKER_TOKEN_COMMAND": tokenCommand
        })

    Component.onCompleted: Qt.callLater(loadSettings)

    function loadSettings() {
        if (!pluginService || !pluginId)
            return;
        const url = String(pluginService.loadPluginData(pluginId, "serverUrl", "")).trim();
        const command = String(pluginService.loadPluginData(pluginId, "tokenCommand", "")).trim();
        if (ready && url === serverUrl && command === tokenCommand)
            return;
        ackAt = pluginService.loadPluginState(pluginId, "ackAt", -1);
        if (url !== serverUrl) {
            const saved = pluginService.loadPluginState(pluginId, "failures", {});
            runs = saved.serverUrl === url ? saved.runs : [];
        }
        serverUrl = url;
        tokenCommand = command;
        ready = true;
        problem = configured ? "" : "Set the server URL and token command in the plugin settings";
        retryDelay = 5000;
        restart();
        publish();
    }

    function publish() {
        pluginService.setGlobalVar(pluginId, "state", {
            runs: runs,
            ackAt: ackAt,
            connected: connected,
            problem: problem,
            serverUrl: serverUrl
        });
    }

    function restart() {
        connected = false;
        snapshot.running = false;
        retryTimer.stop();
        if (stream.running) {
            restarting = true;
            stream.running = false;
        } else if (configured) {
            stream.running = true;
        }
    }

    function setRuns(next) {
        runs = Logic.trim(next, ackAt);
        saveFailures();
        publish();
    }

    function saveFailures() {
        const failures = Logic.unseenFailures(runs, ackAt);
        const saved = pluginService.loadPluginState(pluginId, "failures", {});
        if (saved.serverUrl === serverUrl && Logic.sameRuns(saved.runs, failures))
            return;
        pluginService.savePluginState(pluginId, "failures", {
            serverUrl: serverUrl,
            runs: failures
        });
    }

    function snapshotFailed(message) {
        const denied = /error: 40[13]/.test(message);
        if (denied)
            problem = "The server rejected the token";
        else if (message.includes("token command"))
            problem = message;
        console.warn("Woodpecker snapshot:", message);
        if (problem)
            retryDelay = 300000;
        publish();
        stream.running = false;
    }

    Connections {
        target: root.pluginService
        function onPluginDataChanged(changedId) {
            if (changedId === root.pluginId)
                root.loadSettings();
        }
        function onPluginStateChanged(changedId) {
            if (changedId !== root.pluginId)
                return;
            const ackAt = root.pluginService.loadPluginState(root.pluginId, "ackAt", -1);
            if (ackAt === root.ackAt)
                return;
            root.ackAt = ackAt;
            root.saveFailures();
            root.publish();
        }
    }

    Connections {
        target: SessionService
        function onSessionResumed() {
            root.retryDelay = 5000;
            root.restart();
        }
    }

    Process {
        id: stream
        command: ["bash", root.script, "stream"]
        environment: root.scriptEnvironment

        stdout: SplitParser {
            splitMarker: "\n\n"
            onRead: message => {
                watchdog.restart();
                if (!root.connected) {
                    root.connected = true;
                    snapshot.running = true;
                }
                const run = Logic.parseEvent(message);
                if (run)
                    root.setRuns(Logic.merge(root.runs, run));
            }
        }

        stderr: StdioCollector {
            id: streamErrors
        }

        onExited: exitCode => {
            watchdog.stop();
            root.connected = false;
            if (root.restarting) {
                root.restarting = false;
                if (root.configured)
                    retryTimer.schedule(100);
                return;
            }
            if (exitCode === 3) {
                root.problem = "The token command returned nothing";
                root.retryDelay = 300000;
            }
            console.warn("Woodpecker stream closed:", exitCode, streamErrors.text.trim());
            root.publish();
            retryTimer.schedule(root.retryDelay);
            root.retryDelay = Math.min(root.retryDelay * 2, 60000);
        }
    }

    Process {
        id: snapshot
        command: ["bash", root.script, "snapshot"]
        environment: root.scriptEnvironment

        stdout: StdioCollector {
            id: snapshotOutput
        }
        stderr: StdioCollector {
            id: snapshotErrors
        }

        onExited: exitCode => {
            if (!root.connected)
                return;
            if (exitCode !== 0) {
                root.snapshotFailed(snapshotErrors.text.trim());
                return;
            }
            let runs;
            try {
                runs = Logic.parseSnapshot(snapshotOutput.text);
            } catch (e) {
                root.snapshotFailed("unreadable response: " + e);
                return;
            }
            root.problem = "";
            root.retryDelay = 5000;
            if (root.ackAt < 0) {
                root.ackAt = Logic.latestFinish(runs);
                root.pluginService.savePluginState(root.pluginId, "ackAt", root.ackAt);
            }
            root.setRuns(Logic.applySnapshot(root.runs, runs));
        }
    }

    Timer {
        id: retryTimer
        function schedule(delay) {
            interval = delay;
            restart();
        }
        onTriggered: {
            if (root.configured)
                stream.running = true;
        }
    }

    Timer {
        id: watchdog
        interval: 75000
        onTriggered: root.restart()
    }
}
