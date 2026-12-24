import QtQuick
import Quickshell
import qs.Common
import qs.Widgets
import qs.DCommon.Widgets
import qs.Modules.Plugins
import "WoodpeckerLogic.js" as Logic

PluginComponent {
    id: root

    layerNamespacePlugin: "woodpecker"
    popoutWidth: 420
    property int maxListHeight: 520

    PluginGlobalVar {
        id: shared
        varName: "state"
        defaultValue: ({})
    }

    readonly property var runs: shared.value.runs ?? []
    readonly property int ackAt: shared.value.ackAt ?? 0
    readonly property bool connected: shared.value.connected ?? false
    readonly property string problem: shared.value.problem ?? ""
    readonly property string serverUrl: shared.value.serverUrl ?? ""

    readonly property var active: Logic.activeRuns(runs)
    readonly property var failures: Logic.unseenFailures(runs, ackAt)
    readonly property var recent: Logic.recentRuns(runs, ackAt)
    readonly property var current: active[0] ?? null

    property int now: Math.floor(Date.now() / 1000)

    readonly property bool showBird: pluginData?.showBird ?? true
    readonly property bool showRepo: pluginData?.showRepo ?? true
    readonly property bool showStep: pluginData?.showStep ?? true
    readonly property bool showElapsed: pluginData?.showElapsed ?? true

    readonly property var liveFace: {
        const running = Logic.activeRuns(runs);
        const failed = Logic.unseenFailures(runs, ackAt);
        if (running.length > 0) {
            const run = running[0];
            const elapsed = showElapsed ? Logic.elapsed(run, now) : "";
            const parts = [showRepo ? Logic.shortRepo(run) : "", showStep ? Logic.currentStep(run) : "", elapsed].filter(Boolean);
            if (parts.length > 0 && running.length > 1)
                parts.push("+" + (running.length - 1));
            return {
                status: run.status,
                text: parts.join(" · "),
                shortText: elapsed,
                failed: failed.length > 0
            };
        }
        if (failed.length > 0)
            return {
                status: "failure",
                text: !showRepo ? "" : failed.length > 1 ? failed.length + " failed" : Logic.failureText(failed[0]),
                shortText: "",
                failed: false
            };
        if (problem || interactionActive || (pluginData?.showWhenIdle ?? false))
            return {
                status: problem ? "problem" : "idle",
                text: "",
                shortText: "",
                failed: false
            };
        return null;
    }

    property var face: ({
            status: "idle",
            text: "",
            shortText: "",
            failed: false
        })
    onLiveFaceChanged: {
        if (liveFace)
            face = liveFace;
    }

    readonly property bool shown: liveFace !== null
    readonly property bool present: shown || reveal > 0
    property real reveal: shown ? 1 : 0

    opacity: reveal

    Behavior on reveal {
        enabled: !Theme.reduceMotion
        NumberAnimation {
            duration: Theme.mediumDuration
            easing.type: Theme.emphasizedEasing
        }
    }

    function dismissFailures() {
        if (failures.length === 0)
            return;
        const latest = failures.reduce((max, run) => Math.max(max, run.finished || run.updated), ackAt);
        pluginService.savePluginState(pluginId, "ackAt", latest);
    }

    function openRun(run) {
        Qt.openUrlExternally(Logic.runUrl(serverUrl, run));
        closePopout();
    }

    Timer {
        interval: 1000
        repeat: true
        triggeredOnStart: true
        running: root.shown && root.surfaceLive && (root.active.length > 0 || root.interactionActive)
        onTriggered: root.now = Math.floor(Date.now() / 1000)
    }

    component PillFace: Grid {
        id: pillFace

        property string text: ""
        readonly property bool birdStatus: ["running", "pending", "created", "idle"].includes(root.face.status)
        readonly property bool birdShown: birdStatus && (root.showBird || text === "")

        spacing: Theme.spacingS
        verticalItemAlignment: Grid.AlignVCenter
        horizontalItemAlignment: Grid.AlignHCenter

        Item {
            visible: pillFace.birdShown || !pillFace.birdStatus
            implicitWidth: pillFace.birdShown ? bird.implicitWidth : root.iconSize
            implicitHeight: root.iconSize

            Bird {
                id: bird
                anchors.centerIn: parent
                visible: pillFace.birdShown
                headOnly: true
                size: root.iconSize + 2
                pecking: root.face.status === "running"
                color: Theme.widgetIconColor
            }

            DIcon {
                anchors.centerIn: parent
                visible: !pillFace.birdStatus
                name: root.face.status === "problem" ? "sync_problem" : Logic.statusIcon(root.face.status)
                size: root.iconSize
                color: root.face.status === "failure" ? Theme.error : Theme.warning
            }
        }

        StyledText {
            visible: text !== ""
            text: pillFace.text
            font.pixelSize: root.textSize
            font.features: ({
                    "tnum": 1
                })
            color: Theme.widgetTextColor
        }

        DIcon {
            visible: root.face.failed
            name: "error"
            size: root.iconSize
            color: Theme.error
        }
    }

    component DismissArea: MouseArea {
        readonly property real padding: (root.barConfig?.widgetPadding ?? SettingsData.barWidgetPaddingDefault) * (root.widgetThickness / 30)

        anchors.fill: parent
        anchors.leftMargin: root.isVertical ? -(root.widgetThickness - parent.width) / 2 : -padding
        anchors.rightMargin: anchors.leftMargin
        anchors.topMargin: root.isVertical ? -padding : -(root.widgetThickness - parent.height) / 2
        anchors.bottomMargin: anchors.topMargin
        acceptedButtons: Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: root.dismissFailures()
    }

    component Resize: NumberAnimation {
        duration: Theme.shortDuration
        easing.type: Theme.standardEasing
    }

    Component {
        id: horizontalFace

        Item {
            id: horizontalClip
            property real fullWidth: horizontalContent.implicitWidth

            implicitWidth: fullWidth * root.reveal
            implicitHeight: horizontalContent.implicitHeight
            clip: implicitWidth < horizontalContent.implicitWidth

            Behavior on fullWidth {
                enabled: root.reveal === 1 && !Theme.reduceMotion
                Resize {}
            }

            PillFace {
                id: horizontalContent
                rows: 1
                text: root.face.text
            }

            DismissArea {}
        }
    }

    Component {
        id: verticalFace

        Item {
            implicitWidth: verticalContent.implicitWidth
            implicitHeight: verticalContent.implicitHeight * root.reveal
            clip: root.reveal < 1

            PillFace {
                id: verticalContent
                columns: 1
                text: root.face.shortText
            }

            DismissArea {}
        }
    }

    horizontalBarPill: present ? horizontalFace : null
    verticalBarPill: present ? verticalFace : null

    popoutContent: Component {
        PopoutComponent {
            headerText: "Woodpecker"
            detailsText: {
                if (root.problem)
                    return root.problem;
                return root.connected ? "" : "Reconnecting to the server";
            }

            headerActions: Component {
                Row {
                    spacing: Theme.spacingXS

                    DActionButton {
                        visible: root.failures.length > 0
                        iconName: "done_all"
                        tooltipText: "Dismiss failures"
                        onClicked: root.dismissFailures()
                    }

                    DActionButton {
                        visible: root.serverUrl !== ""
                        iconName: "open_in_new"
                        tooltipText: "Open Woodpecker"
                        onClicked: {
                            Qt.openUrlExternally(root.serverUrl);
                            root.closePopout();
                        }
                    }
                }
            }

            DFlickable {
                width: parent.width
                height: Math.min(list.implicitHeight, root.maxListHeight)
                contentHeight: list.implicitHeight
                clip: true

                Column {
                    id: list
                    width: parent.width
                    spacing: Theme.spacingS

                    Repeater {
                        model: ScriptModel {
                            objectProp: "id"
                            values: root.active.concat(root.failures)
                        }

                        delegate: RunRow {
                            required property var modelData
                            width: list.width
                            run: modelData
                            now: root.now
                            onActivated: root.openRun(modelData)
                        }
                    }

                    StyledText {
                        visible: root.recent.length > 0
                        text: "Recent"
                        leftPadding: Theme.spacingS
                        topPadding: Theme.spacingS
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.Medium
                        color: Theme.surfaceVariantText
                    }

                    Repeater {
                        model: ScriptModel {
                            objectProp: "id"
                            values: root.recent
                        }

                        delegate: RunRow {
                            required property var modelData
                            width: list.width
                            run: modelData
                            now: root.now
                            onActivated: root.openRun(modelData)
                        }
                    }
                }
            }
        }
    }
}
