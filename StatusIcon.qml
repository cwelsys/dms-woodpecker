import QtQuick
import qs.Common
import qs.DCommon.Widgets
import "WoodpeckerLogic.js" as Logic

Item {
    id: root

    property string status: ""
    property real size: Theme.iconSize
    property color idleColor: Theme.surfaceVariantText

    implicitWidth: size
    implicitHeight: size

    DSpinner {
        anchors.centerIn: parent
        size: root.size * 0.85
        visible: root.status === "running"
    }

    DIcon {
        anchors.centerIn: parent
        visible: root.status !== "running"
        name: Logic.statusIcon(root.status)
        size: root.size
        color: {
            switch (root.status) {
            case "success":
                return Theme.success;
            case "failure":
            case "error":
                return Theme.error;
            case "blocked":
                return Theme.warning;
            default:
                return root.idleColor;
            }
        }
    }
}
