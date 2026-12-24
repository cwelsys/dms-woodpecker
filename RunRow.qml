import QtQuick
import Quickshell
import qs.Common
import qs.DCommon.Widgets
import "WoodpeckerLogic.js" as Logic

Rectangle {
    id: root

    required property var run
    required property int now

    signal activated

    readonly property bool active: Logic.isActive(run)
    readonly property var workflows: Logic.visibleWorkflows(run)
    readonly property bool grouped: run.workflows.length > 1
    property var toggled: ({})

    function toggle(workflow, expanded) {
        toggled = Object.assign({}, toggled, {
            [workflow.pid]: !expanded
        });
    }

    implicitHeight: content.implicitHeight + Theme.spacingM * 2
    radius: Theme.cornerRadius
    color: area.containsMouse ? Theme.withAlpha(Theme.primary, Theme.stateLayerHover) : Theme.nestedSurface

    DRipple {
        id: ripple
        cornerRadius: root.radius
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => ripple.trigger(mouse.x, mouse.y)
        onClicked: root.activated()
    }

    component StepRow: Item {
        id: stepRow

        required property var step
        property string label: step.name

        width: parent?.width ?? 0
        height: Math.max(stepIcon.height, stepName.implicitHeight)

        StatusIcon {
            id: stepIcon
            anchors.verticalCenter: parent.verticalCenter
            status: stepRow.step.state
            size: Theme.fontSizeMedium + 2
        }

        StyledText {
            id: stepName
            anchors.left: stepIcon.right
            anchors.leftMargin: Theme.spacingS
            anchors.right: stepTime.left
            anchors.rightMargin: Theme.spacingS
            anchors.verticalCenter: parent.verticalCenter
            text: stepRow.label
            font.pixelSize: Theme.fontSizeSmall
            color: stepRow.step.state === "running" ? Theme.surfaceText : Theme.surfaceVariantText
            elide: Text.ElideRight
            wrapMode: Text.NoWrap
        }

        StyledText {
            id: stepTime
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: Logic.elapsed(stepRow.step, root.now)
            font.pixelSize: Theme.fontSizeSmall
            font.features: ({
                    "tnum": 1
                })
            color: Theme.surfaceVariantText
        }
    }

    Column {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.spacingM
        spacing: Theme.spacingS

        Item {
            width: parent.width
            height: labels.implicitHeight

            Item {
                id: icon
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.iconSize - 2
                height: width

                StatusIcon {
                    visible: root.run.status !== "running"
                    status: root.run.status
                    size: parent.width
                }

                Bird {
                    anchors.centerIn: parent
                    visible: root.run.status === "running"
                    pecking: visible
                    size: labels.height + Theme.spacingS
                }
            }

            Column {
                id: labels
                anchors.left: icon.right
                anchors.leftMargin: Theme.spacingM
                anchors.right: times.left
                anchors.rightMargin: Theme.spacingS

                StyledText {
                    width: parent.width
                    text: root.run.title ? Logic.shortRepo(root.run) + ": " + root.run.title : Logic.shortRepo(root.run)
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Font.Medium
                    color: Theme.surfaceText
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                }

                StyledText {
                    width: parent.width
                    text: ["#" + root.run.number, root.run.event.replace(/_/g, " "), root.run.branch, root.active && root.grouped ? Logic.doneCount(root.run) + " of " + root.run.workflows.length + " done" : ""].filter(Boolean).join(" · ")
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                }
            }

            Column {
                id: times
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter

                StyledText {
                    anchors.right: parent.right
                    text: Logic.elapsed(root.run, root.now)
                    font.pixelSize: Theme.fontSizeSmall
                    font.features: ({
                            "tnum": 1
                        })
                    color: Theme.surfaceText
                }

                StyledText {
                    anchors.right: parent.right
                    visible: text !== ""
                    text: root.active ? (root.run.status === "running" ? "" : Logic.currentStep(root.run)) : Logic.ago(root.run.finished || root.run.updated, root.now)
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                }
            }
        }

        Column {
            x: Theme.iconSize + Theme.spacingM - 2
            width: parent.width - x
            visible: root.workflows.length > 0
            spacing: Theme.spacingXS

            Repeater {
                model: ScriptModel {
                    objectProp: "pid"
                    values: root.workflows
                }

                delegate: Column {
                    id: workflowRow
                    required property var modelData
                    readonly property bool expanded: !root.grouped || (root.toggled[modelData.pid] ?? (modelData.state === "running" || Logic.didFail(modelData)))

                    width: parent.width
                    spacing: Theme.spacingXS

                    StepRow {
                        visible: root.grouped
                        step: workflowRow.modelData
                        label: workflowRow.modelData.label

                        DIcon {
                            anchors.right: parent.left
                            anchors.rightMargin: Theme.spacingXS
                            anchors.verticalCenter: parent.verticalCenter
                            name: workflowRow.expanded ? "expand_more" : "chevron_right"
                            size: Theme.fontSizeMedium + 2
                            color: Theme.surfaceVariantText
                        }

                        MouseArea {
                            anchors.fill: parent
                            anchors.leftMargin: -Theme.spacingL
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggle(workflowRow.modelData, workflowRow.expanded)
                        }
                    }

                    Column {
                        x: root.grouped ? Theme.spacingL : 0
                        width: parent.width - x
                        visible: workflowRow.expanded && workflowRow.modelData.steps.length > 0
                        spacing: Theme.spacingXS

                        Repeater {
                            model: ScriptModel {
                                objectProp: "pid"
                                values: workflowRow.modelData.steps
                            }

                            delegate: StepRow {
                                required property var modelData
                                step: modelData
                            }
                        }
                    }
                }
            }
        }
    }
}
