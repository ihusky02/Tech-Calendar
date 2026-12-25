import QtQuick 2.0
import Sailfish.Silica 1.0
import org.nemomobile.calendar 1.0
import "../calendarUtils.js" as CalUtils

SilicaFlickable {
    id: monthFlick

    anchors.fill: parent
    contentHeight: mainCol.height + Theme.paddingLarge * 2

    property var monthData: CalUtils.buildMonthGrid(appWindow.selectedDate, appWindow.firstDayOfWeek)
    property string selectedKey: CalUtils.dateKey(appWindow.selectedDate)
    property string todayKey: CalUtils.dateKey(appWindow.todayDate)
    property var selectedDayEvents: []

    function refreshSelectedDayEvents() {
        selectedDayEvents = eventIndex.eventsForKey(selectedKey)
    }

    onSelectedKeyChanged: refreshSelectedDayEvents()

    RangeEventIndex {
        id: eventIndex
        startDate: monthFlick.monthData.startDate
        endDate: monthFlick.monthData.endDate
        onRevisionChanged: monthFlick.refreshSelectedDayEvents()
    }

    CalendarPullDownMenu {}

    Column {
        id: mainCol
        width: parent.width
        spacing: Theme.paddingSmall

        CalendarTopHeader {}

        // Month calendar grid card
        Item {
            id: gridContainer
            x: Theme.horizontalPageMargin
            width: parent.width - Theme.horizontalPageMargin * 2
            height: gridCol.height

            property real weekColWidth: appWindow.showWeekNumbers ? Math.round(Theme.fontSizeTiny * 2.1) : 0
            property real dayColWidth: (width - weekColWidth) / 7
            property real cellHeight: Math.min(Theme.itemSizeMedium, Math.max(Theme.itemSizeExtraSmall * 0.95, dayColWidth * 0.92))

            Column {
                id: gridCol
                width: parent.width
                spacing: 2

                // Weekday headers
                Row {
                    width: parent.width
                    height: Theme.fontSizeSmall + Theme.paddingSmall

                    Item {
                        visible: appWindow.showWeekNumbers
                        width: gridContainer.weekColWidth
                        height: parent.height
                    }

                    Repeater {
                        model: 7
                        delegate: Label {
                            width: gridContainer.dayColWidth
                            height: parent.height
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            font.pixelSize: Theme.fontSizeTiny
                            font.bold: true
                            color: Theme.secondaryHighlightColor
                            text: {
                                var d = monthFlick.monthData.days[index]
                                return d ? Qt.formatDate(d.date, "ddd") : ""
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.rgba(Theme.highlightColor, 0.2)
                }

                // Week rows (5 or 6 rows dynamically)
                Repeater {
                    model: monthFlick.monthData.rowCount

                    delegate: Row {
                        id: weekRow
                        property int rowIndex: index
                        width: parent.width
                        height: gridContainer.cellHeight

                        // Optional ISO week number gutter
                        Label {
                            visible: appWindow.showWeekNumbers
                            width: gridContainer.weekColWidth
                            height: parent.height
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            font.pixelSize: Theme.fontSizeTiny
                            color: Theme.rgba(Theme.secondaryColor, 0.7)
                            text: monthFlick.monthData.weekNumbers[weekRow.rowIndex] || ""
                        }

                        // 7 day cells in this week
                        Repeater {
                            model: 7

                            delegate: MouseArea {
                                id: dayCell
                                property int dayIdx: weekRow.rowIndex * 7 + index
                                property var dayInfo: monthFlick.monthData.days[dayIdx]
                                property bool isToday: dayInfo ? (dayInfo.key === monthFlick.todayKey) : false
                                property bool isSelected: dayInfo ? (dayInfo.key === monthFlick.selectedKey) : false
                                property var dayEvents: {
                                    // Touch revision to stay reactive when mKCal updates
                                    var _rev = eventIndex.revision
                                    return dayInfo ? eventIndex.eventsForKey(dayInfo.key) : []
                                }

                                width: gridContainer.dayColWidth
                                height: parent.height

                                onClicked: {
                                    if (dayInfo) appWindow.selectedDate = dayInfo.date
                                }
                                onPressAndHold: {
                                    if (dayInfo) {
                                        appWindow.selectedDate = dayInfo.date
                                        appWindow.openNewEvent(dayInfo.date)
                                    }
                                }

                                // Selection & press backdrop
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    radius: Theme.paddingSmall
                                    color: dayCell.isSelected
                                           ? Theme.rgba(Theme.highlightBackgroundColor, 0.36)
                                           : (dayCell.pressed ? Theme.rgba(Theme.highlightBackgroundColor, 0.18) : "transparent")
                                    border.width: dayCell.isSelected ? 1 : (dayCell.isToday ? 1 : 0)
                                    border.color: dayCell.isToday
                                                  ? Theme.highlightColor
                                                  : Theme.rgba(Theme.highlightColor, 0.55)
                                }

                                // Day number badge
                                Rectangle {
                                    id: todayCircle
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.top: parent.top
                                    anchors.topMargin: Theme.paddingSmall * 0.7
                                    width: Math.round(Theme.fontSizeSmall * 1.75)
                                    height: width
                                    radius: width / 2
                                    color: dayCell.isToday ? Theme.highlightColor : "transparent"

                                    Label {
                                        anchors.centerIn: parent
                                        text: dayCell.dayInfo ? String(dayCell.dayInfo.dayNumber) : ""
                                        font.pixelSize: Theme.fontSizeSmall
                                        font.bold: dayCell.isToday || dayCell.isSelected
                                        color: {
                                            if (dayCell.isToday) return Theme.colorScheme === Theme.LightOnDark ? "#000000" : "#ffffff"
                                            if (!dayCell.dayInfo || !dayCell.dayInfo.inCurrentMonth) return Theme.rgba(Theme.secondaryColor, 0.45)
                                            return dayCell.isSelected ? Theme.highlightColor : Theme.primaryColor
                                        }
                                    }
                                }

                                // Up to 4 colored event dots + overflow '+'
                                Row {
                                    anchors {
                                        horizontalCenter: parent.horizontalCenter
                                        bottom: parent.bottom
                                        bottomMargin: Theme.paddingSmall * 0.75
                                    }
                                    spacing: 3
                                    visible: dayCell.dayEvents.length > 0

                                    Repeater {
                                        model: Math.min(4, dayCell.dayEvents.length)
                                        delegate: Rectangle {
                                            width: Math.max(5, Math.round(Theme.paddingSmall * 0.65))
                                            height: width
                                            radius: width / 2
                                            color: {
                                                var ev = dayCell.dayEvents[index]
                                                return (ev && ev.color) ? ev.color : Theme.highlightColor
                                            }
                                        }
                                    }

                                    Label {
                                        visible: dayCell.dayEvents.length > 4
                                        text: "+"
                                        font.pixelSize: Math.max(10, Math.round(Theme.fontSizeTiny * 0.72))
                                        font.bold: true
                                        color: Theme.highlightColor
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Divider + Selected day header bar
        Rectangle {
            width: parent.width
            height: 1
            color: Theme.rgba(Theme.highlightColor, 0.2)
        }

        Item {
            width: parent.width
            height: Theme.itemSizeExtraSmall

            Label {
                anchors {
                    left: parent.left
                    leftMargin: Theme.horizontalPageMargin
                    right: addDayEventBtn.left
                    rightMargin: Theme.paddingSmall
                    verticalCenter: parent.verticalCenter
                }
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: Theme.highlightColor
                text: appWindow.formatShortDate(appWindow.selectedDate)
                      + (monthFlick.selectedDayEvents.length > 0
                         ? " • " + appWindow.trFmt("events_count", { count: monthFlick.selectedDayEvents.length })
                         : "")
            }

            IconButton {
                id: addDayEventBtn
                anchors {
                    right: parent.right
                    rightMargin: Theme.horizontalPageMargin - Theme.paddingSmall
                    verticalCenter: parent.verticalCenter
                }
                icon.source: "image://theme/icon-m-add"
                onClicked: appWindow.openNewEvent(appWindow.selectedDate)
            }
        }

        // Empty-day hint
        Column {
            visible: monthFlick.selectedDayEvents.length === 0
            width: parent.width
            spacing: Theme.paddingSmall

            Item { width: 1; height: Theme.paddingMedium }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - Theme.horizontalPageMargin * 2
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Theme.fontSizeMedium
                color: Theme.secondaryColor
                text: appWindow.tr("no_events_day")
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - Theme.horizontalPageMargin * 2
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.rgba(Theme.secondaryColor, 0.75)
                text: appWindow.tr("tap_to_add_event")
            }

            Item { width: 1; height: Theme.paddingLarge }
        }

        // Selected day's event list
        Repeater {
            model: monthFlick.selectedDayEvents

            delegate: ListItem {
                id: dayEvItem
                width: mainCol.width
                contentHeight: Math.max(Theme.itemSizeSmall, evCol.height + Theme.paddingMedium * 2)

                menu: ContextMenu {
                    MenuItem {
                        visible: !modelData.readOnly
                        text: appWindow.tr("edit_event")
                        onClicked: {
                            pageStack.push(appWindow.pageUrl("pages/EventEditorPage.qml"), {
                                sourceEvent: modelData.event,
                                sourceOccurrence: modelData.occurrence
                            })
                        }
                    }
                    MenuItem {
                        visible: !modelData.readOnly
                        text: appWindow.tr("delete_event")
                        onClicked: {
                            var instId = modelData.event.instanceId
                            var startT = modelData.occurrence ? modelData.occurrence.startTime : new Date()
                            var isRecur = modelData.event.recur !== CalendarEvent.RecurOnce
                            dayEvItem.remorseAction(appWindow.tr("deleting_event"), function() {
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
                        eventObj: modelData.event,
                        occurrenceObj: modelData.occurrence
                    })
                }

                Rectangle {
                    id: strip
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
                    color: modelData.color || Theme.highlightColor
                }

                Column {
                    id: evCol
                    anchors {
                        left: strip.right
                        leftMargin: Theme.paddingMedium
                        right: parent.right
                        rightMargin: Theme.horizontalPageMargin
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 2

                    Label {
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                        font.pixelSize: Theme.fontSizeMedium
                        color: dayEvItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                        text: modelData.title || appWindow.tr("untitled_event")
                    }

                    Label {
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryHighlightColor
                        text: modelData.allDay
                              ? appWindow.tr("all_day")
                              : (appWindow.formatTime(modelData.startTime) + " – " + appWindow.formatTime(modelData.endTime))
                    }

                    Label {
                        visible: modelData.location && modelData.location.length > 0
                        width: parent.width
                        truncationMode: TruncationMode.Fade
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: modelData.location || ""
                    }
                }
            }
        }
    }

    VerticalScrollDecorator {}
}
