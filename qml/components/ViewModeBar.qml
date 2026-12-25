import QtQuick 2.0
import Sailfish.Silica 1.0

Item {
    id: root

    property string currentMode: "agenda"
    signal modeSelected(string mode)

    width: parent ? parent.width : Screen.width
    height: Theme.itemSizeSmall

    readonly property var modes: [
        { id: "agenda", key: "view_agenda" },
        { id: "month", key: "view_month" },
        { id: "three_day", key: "view_three_day" },
        { id: "week", key: "view_week" },
        { id: "day", key: "view_day" }
    ]

    Rectangle {
        anchors {
            fill: parent
            leftMargin: Theme.horizontalPageMargin
            rightMargin: Theme.horizontalPageMargin
            topMargin: Theme.paddingSmall
            bottomMargin: Theme.paddingSmall
        }
        radius: Theme.paddingSmall
        color: Theme.rgba(Theme.highlightBackgroundColor, 0.14)
        border.width: 1
        border.color: Theme.rgba(Theme.highlightColor, 0.22)

        Row {
            anchors.fill: parent

            Repeater {
                model: root.modes

                delegate: MouseArea {
                    width: parent.width / root.modes.length
                    height: parent.height
                    onClicked: root.modeSelected(modelData.id)

                    property bool isActive: root.currentMode === modelData.id

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 3
                        radius: Theme.paddingSmall - 2
                        color: parent.isActive
                               ? Theme.rgba(Theme.highlightBackgroundColor, 0.45)
                               : (parent.pressed ? Theme.rgba(Theme.highlightBackgroundColor, 0.2) : "transparent")
                    }

                    Label {
                        anchors.centerIn: parent
                        width: parent.width - Theme.paddingSmall
                        horizontalAlignment: Text.AlignHCenter
                        truncationMode: TruncationMode.Fade
                        text: appWindow.tr(modelData.key)
                        font.pixelSize: Theme.fontSizeExtraSmall
                        font.bold: parent.isActive
                        color: parent.isActive ? Theme.highlightColor : Theme.primaryColor
                    }
                }
            }
        }
    }
}
