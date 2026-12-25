import QtQuick 2.0
import Sailfish.Silica 1.0

Item {
    id: toastRoot

    property string message: ""

    anchors {
        left: parent.left
        right: parent.right
        bottom: parent.bottom
        margins: Theme.horizontalPageMargin
    }
    height: messageLabel.height + Theme.paddingMedium * 2
    opacity: message.length > 0 ? 1.0 : 0.0
    visible: opacity > 0.01
    z: 99

    Behavior on opacity { FadeAnimator { duration: 220 } }

    function show(text) {
        message = text || ""
        if (message.length > 0) {
            hideTimer.restart()
        }
    }

    Timer {
        id: hideTimer
        interval: 3200
        repeat: false
        onTriggered: toastRoot.message = ""
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.paddingSmall
        color: Theme.rgba(Theme.highlightDimmerColor, 0.94)
        border.width: 1
        border.color: Theme.rgba(Theme.highlightColor, 0.45)
    }

    Label {
        id: messageLabel
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
            leftMargin: Theme.paddingMedium
            rightMargin: Theme.paddingMedium
        }
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.primaryColor
        text: toastRoot.message
    }

    Connections {
        target: appWindow
        onToastMessage: toastRoot.show(text)
    }
}
