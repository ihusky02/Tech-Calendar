import QtQuick 2.0
import Sailfish.Silica 1.0
import org.nemomobile.calendar 1.0
import "../components"

Page {
    id: mainPage

    allowedOrientations: Orientation.All

    readonly property bool isAgendaMode: appWindow.activeViewMode === "agenda"
    readonly property bool isMonthMode: appWindow.activeViewMode === "month"
    readonly property bool isTimeGridMode: appWindow.activeViewMode === "day"
                                           || appWindow.activeViewMode === "three_day"
                                           || appWindow.activeViewMode === "week"
    readonly property int timeGridDayCount: {
        if (appWindow.activeViewMode === "day") return 1
        if (appWindow.activeViewMode === "week") return 7
        return 3
    }

    // 1. Agenda View (30-day rolling list from selectedDate)
    AgendaModel {
        id: agendaModel
        startDate: appWindow.selectedDate
        endDate: appWindow.addDays(appWindow.selectedDate, 30)
    }

    SilicaListView {
        id: listView
        anchors.fill: parent
        visible: mainPage.isAgendaMode
        model: mainPage.isAgendaMode ? agendaModel : null

        CalendarPullDownMenu {}

        header: CalendarTopHeader {}

        delegate: ListItem {
            id: eventItem
            contentHeight: Math.max(Theme.itemSizeMedium, rowContent.height + Theme.paddingMedium * 2)

            menu: ContextMenu {
                MenuItem {
                    visible: model.event && !model.event.readOnly
                    text: appWindow.tr("edit_event")
                    onClicked: {
                        pageStack.push(appWindow.pageUrl("pages/EventEditorPage.qml"), {
                            sourceEvent: model.event,
                            sourceOccurrence: model.occurrence
                        })
                    }
                }
                MenuItem {
                    visible: model.event && !model.event.readOnly
                    text: appWindow.tr("delete_event")
                    onClicked: {
                        var instId = model.event.instanceId
                        var startT = model.occurrence ? model.occurrence.startTime : new Date()
                        var isRecur = model.event.recur !== CalendarEvent.RecurOnce
                        eventItem.remorseAction(appWindow.tr("deleting_event"), function() {
                            if (isRecur) {
                                Calendar.remove(instId, startT)
                            } else {
                                Calendar.removeAll(instId)
                            }
                            appWindow.toastMessage(appWindow.tr("event_deleted"))
                        })
                    }
                }
            }

            onClicked: {
                pageStack.push(appWindow.pageUrl("pages/EventDetailPage.qml"), {
                    eventObj: model.event,
                    occurrenceObj: model.occurrence
                })
            }

            Rectangle {
                id: colorStrip
                anchors {
                    left: parent.left
                    leftMargin: Theme.horizontalPageMargin
                    top: parent.top
                    bottom: parent.bottom
                    topMargin: Theme.paddingSmall
                    bottomMargin: Theme.paddingSmall
                }
                width: Theme.paddingSmall / 2
                radius: width / 2
                color: (model.event && model.event.color) ? model.event.color : Theme.highlightColor
            }

            Column {
                id: rowContent
                anchors {
                    left: colorStrip.right
                    leftMargin: Theme.paddingMedium
                    right: parent.right
                    rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                spacing: 2

                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    text: (model.event && model.event.displayLabel)
                          ? model.event.displayLabel
                          : appWindow.tr("untitled_event")
                    color: eventItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                    font.pixelSize: Theme.fontSizeMedium
                }

                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryHighlightColor
                    text: {
                        if (!model.occurrence) return ""
                        var datePart = appWindow.formatShortDate(model.occurrence.startTime)
                        if (model.event && model.event.allDay) {
                            return datePart + " • " + appWindow.tr("all_day")
                        }
                        return datePart + " • " + appWindow.formatTime(model.occurrence.startTime)
                               + " – " + appWindow.formatTime(model.occurrence.endTime)
                    }
                }

                Label {
                    visible: model.event && model.event.location && model.event.location.length > 0
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: model.event ? (model.event.location || "") : ""
                }
            }
        }

        ViewPlaceholder {
            enabled: mainPage.isAgendaMode && agendaModel.count === 0
            text: appWindow.tr("no_events_range")
            hintText: appWindow.tr("no_events_hint")
        }

        VerticalScrollDecorator {}
    }

    // 2. Interactive Month View
    Loader {
        id: monthLoader
        anchors.fill: parent
        active: mainPage.isMonthMode
        visible: active
        source: appWindow.pageUrl("components/MonthView.qml")
    }

    // 3. Interactive Time Grid View (Day / 3-Day / Week)
    Loader {
        id: timeGridLoader
        anchors.fill: parent
        active: mainPage.isTimeGridMode
        visible: active
        source: appWindow.pageUrl("components/TimeGridView.qml")
    }

    Binding {
        target: timeGridLoader.item
        property: "dayCount"
        value: mainPage.timeGridDayCount
        when: timeGridLoader.status === Loader.Ready && timeGridLoader.item !== null
    }

    ToastBanner {}
}
