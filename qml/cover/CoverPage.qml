import QtQuick 2.0
import Sailfish.Silica 1.0

CoverBackground {
    id: coverPage

    Column {
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: Theme.paddingLarge
            leftMargin: Theme.paddingMedium
            rightMargin: Theme.paddingMedium
        }
        spacing: Theme.paddingSmall

        Row {
            spacing: Theme.paddingSmall
            anchors.horizontalCenter: parent.horizontalCenter

            Label {
                text: Qt.formatDate(appWindow.todayDate, "d")
                font.pixelSize: Theme.fontSizeHuge
                font.bold: true
                color: Theme.highlightColor
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                Label {
                    text: Qt.formatDate(appWindow.todayDate, "ddd")
                    font.pixelSize: Theme.fontSizeSmall
                    font.bold: true
                    color: Theme.primaryColor
                }
                Label {
                    text: Qt.formatDate(appWindow.todayDate, "MMM")
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.rgba(Theme.highlightColor, 0.25)
        }

        Label {
            visible: appWindow.coverModel.count === 0
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: appWindow.tr("cover_no_events")
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryColor
        }

        Repeater {
            model: appWindow.coverModel

            delegate: Item {
                visible: index < 2
                width: parent ? parent.width : 0
                height: visible ? eventCol.height + Theme.paddingSmall : 0

                Rectangle {
                    id: accentBar
                    width: 4
                    height: eventCol.height
                    radius: 2
                    color: (model.event && model.event.color) ? model.event.color : Theme.highlightColor
                }

                Column {
                    id: eventCol
                    anchors {
                        left: accentBar.right
                        leftMargin: Theme.paddingSmall
                        right: parent.right
                    }

                    Label {
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                        text: (model.event && model.event.displayLabel)
                              ? model.event.displayLabel
                              : appWindow.tr("untitled_event")
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.primaryColor
                    }

                    Label {
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                        text: {
                            if (!model.occurrence) return ""
                            var dayStr = Qt.formatDate(model.occurrence.startTime, "ddd d")
                            if (model.event && model.event.allDay) {
                                return dayStr + " • " + appWindow.tr("all_day")
                            }
                            return dayStr + " • " + appWindow.formatTime(model.occurrence.startTime)
                        }
                        font.pixelSize: Theme.fontSizeTiny
                        color: Theme.secondaryHighlightColor
                    }
                }
            }
        }
    }

    CoverActionList {
        CoverAction {
            iconSource: "image://theme/icon-cover-new"
            onTriggered: {
                appWindow.activate()
                appWindow.openNewEvent(appWindow.todayDate)
            }
        }
        CoverAction {
            iconSource: "image://theme/icon-cover-sync"
            onTriggered: appWindow.triggerSync()
        }
    }
}
