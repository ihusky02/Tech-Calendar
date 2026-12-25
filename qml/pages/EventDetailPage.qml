import QtQuick 2.0
import Sailfish.Silica 1.0
import org.nemomobile.calendar 1.0

Page {
    id: detailPage

    property var eventObj: null
    property var occurrenceObj: null

    readonly property string detectedUrl: {
        var hay = ((eventObj && eventObj.location) ? String(eventObj.location) : "")
                  + "\n"
                  + ((eventObj && eventObj.description) ? String(eventObj.description) : "")
        var m = hay.match(/https?:\/\/[^\s<>"')]+/i)
        return m ? m[0].replace(/[.,;]+$/, "") : ""
    }

    readonly property string detectedPhone: {
        var hay = ((eventObj && eventObj.location) ? String(eventObj.location) : "")
                  + "\n"
                  + ((eventObj && eventObj.description) ? String(eventObj.description) : "")
        var clean = hay.replace(/https?:\/\/\S+/gi, " ")
        var m = clean.match(/(?:\+[0-9]{1,3}[\s-]?)?(?:[0-9][\s-]?){9,12}/)
        if (!m) return ""
        var normalized = m[0].replace(/[^0-9+]/g, "")
        return normalized.length >= 9 ? normalized : ""
    }

    allowedOrientations: Orientation.All

    RemorsePopup { id: remorse }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: contentCol.height + Theme.paddingLarge

        PullDownMenu {
            visible: eventObj && !eventObj.readOnly

            MenuItem {
                text: appWindow.tr("delete_event")
                onClicked: {
                    var instId = eventObj.instanceId
                    var startT = occurrenceObj ? occurrenceObj.startTime : new Date()
                    var isRecur = eventObj.recur !== CalendarEvent.RecurOnce
                    remorse.execute(appWindow.tr("deleting_event"), function() {
                        if (isRecur) {
                            Calendar.remove(instId, startT)
                        } else {
                            Calendar.removeAll(instId)
                        }
                        appWindow.toastMessage(appWindow.tr("event_deleted"))
                        pageStack.pop()
                    })
                }
            }

            MenuItem {
                text: appWindow.tr("edit_event")
                onClicked: {
                    pageStack.replace(appWindow.pageUrl("pages/EventEditorPage.qml"), {
                        sourceEvent: eventObj,
                        sourceOccurrence: occurrenceObj
                    })
                }
            }
        }

        Column {
            id: contentCol
            width: parent.width
            spacing: Theme.paddingMedium

            PageHeader {
                title: appWindow.tr("event_details")
            }

            Row {
                x: Theme.horizontalPageMargin
                width: parent.width - Theme.horizontalPageMargin * 2
                spacing: Theme.paddingMedium

                Rectangle {
                    width: Theme.paddingSmall
                    height: titleLabel.height
                    radius: width / 2
                    color: (eventObj && eventObj.color) ? eventObj.color : Theme.highlightColor
                }

                Label {
                    id: titleLabel
                    width: parent.width - Theme.paddingSmall - Theme.paddingMedium
                    wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeLarge
                    color: Theme.highlightColor
                    text: (eventObj && eventObj.displayLabel)
                          ? eventObj.displayLabel
                          : appWindow.tr("untitled_event")
                }
            }

            DetailItem {
                label: appWindow.tr("event_start_date")
                value: {
                    if (!occurrenceObj) return "—"
                    if (eventObj && eventObj.allDay) {
                        return appWindow.formatShortDate(occurrenceObj.startTime) + " (" + appWindow.tr("all_day") + ")"
                    }
                    return appWindow.formatShortDate(occurrenceObj.startTime) + ", " + appWindow.formatTime(occurrenceObj.startTime)
                }
            }

            DetailItem {
                visible: !(eventObj && eventObj.allDay)
                label: appWindow.tr("event_end_date")
                value: occurrenceObj
                       ? (appWindow.formatShortDate(occurrenceObj.endTime) + ", " + appWindow.formatTime(occurrenceObj.endTime))
                       : "—"
            }

            DetailItem {
                label: appWindow.tr("event_location_label")
                value: (eventObj && eventObj.location) ? eventObj.location : appWindow.tr("no_location")
            }

            SectionHeader {
                text: appWindow.tr("event_description_label")
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - Theme.horizontalPageMargin * 2
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeSmall
                color: (eventObj && eventObj.description) ? Theme.primaryColor : Theme.secondaryColor
                text: (eventObj && eventObj.description) ? eventObj.description : appWindow.tr("no_notes")
            }

            Label {
                visible: eventObj && eventObj.readOnly
                x: Theme.horizontalPageMargin
                width: parent.width - Theme.horizontalPageMargin * 2
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryHighlightColor
                text: appWindow.tr("event_read_only")
            }

            Column {
                visible: detailPage.detectedUrl.length > 0 || detailPage.detectedPhone.length > 0
                x: Theme.horizontalPageMargin
                width: parent.width - Theme.horizontalPageMargin * 2
                spacing: Theme.paddingMedium

                SectionHeader {
                    text: appWindow.tr("quick_actions")
                }

                Button {
                    visible: detailPage.detectedUrl.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    preferredWidth: Theme.buttonWidthLarge
                    text: appWindow.tr("open_link_techweb")
                    onClicked: Qt.openUrlExternally(detailPage.detectedUrl)
                }

                Button {
                    visible: detailPage.detectedPhone.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    preferredWidth: Theme.buttonWidthLarge
                    text: appWindow.tr("message_fishmessage") + " (" + detailPage.detectedPhone + ")"
                    onClicked: Qt.openUrlExternally("sms:" + detailPage.detectedPhone)
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
