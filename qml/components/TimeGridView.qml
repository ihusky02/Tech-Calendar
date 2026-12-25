import QtQuick 2.0
import Sailfish.Silica 1.0
import "../calendarUtils.js" as CalUtils

SilicaFlickable {
    id: gridFlick

    anchors.fill: parent
    contentHeight: stickyHeader.height + hourHeight * 24 + Theme.paddingLarge

    property int dayCount: 3 // 1 = Day, 3 = 3-Day, 7 = Week
    property var visibleDays: CalUtils.buildVisibleDays(appWindow.selectedDate, dayCount, appWindow.firstDayOfWeek)
    property string selectedKey: CalUtils.dateKey(appWindow.selectedDate)
    property string todayKey: CalUtils.dateKey(appWindow.todayDate)

    property real timeGutterWidth: Math.round(Theme.itemSizeSmall * (dayCount === 7 ? 0.62 : 0.78))
    property real hourHeight: Math.round(Theme.itemSizeMedium * 0.92)
    property real dayColWidth: Math.max(24, (width - timeGutterWidth - Theme.paddingSmall) / Math.max(1, dayCount))

    property int nowMinutes: currentMinutesOfDay()
    property bool hasAnyAllDay: false

    function currentMinutesOfDay() {
        var now = new Date()
        return now.getHours() * 60 + now.getMinutes()
    }

    function formatHourLabel(h) {
        if (appWindow.use24HourFormat) {
            return (h < 10 ? "0" : "") + h + ":00"
        }
        if (h === 0) return "12a"
        if (h < 12) return h + "a"
        if (h === 12) return "12p"
        return (h - 12) + "p"
    }

    function refreshAllDayFlag() {
        var found = false
        for (var i = 0; i < visibleDays.length; i++) {
            var evs = eventIndex.eventsForKey(visibleDays[i].key)
            if (CalUtils.filterAllDayEvents(evs).length > 0) {
                found = true
                break
            }
        }
        hasAnyAllDay = found
    }

    function scrollToActiveHour() {
        var now = new Date()
        var targetHour = now.getHours()
        if (targetHour < 7 || targetHour > 21) {
            targetHour = 7
        } else {
            targetHour = Math.max(0, targetHour - 1)
        }
        var targetY = targetHour * hourHeight
        var maxY = Math.max(0, contentHeight - height)
        contentY = Math.min(maxY, targetY)
    }

    onVisibleDaysChanged: refreshAllDayFlag()
    onDayCountChanged: scrollTimer.restart()
    Component.onCompleted: scrollTimer.restart()

    Timer {
        id: scrollTimer
        interval: 40
        repeat: false
        onTriggered: gridFlick.scrollToActiveHour()
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: gridFlick.nowMinutes = gridFlick.currentMinutesOfDay()
    }

    RangeEventIndex {
        id: eventIndex
        startDate: gridFlick.visibleDays.length > 0 ? gridFlick.visibleDays[0].date : appWindow.selectedDate
        endDate: gridFlick.visibleDays.length > 0
                 ? gridFlick.visibleDays[gridFlick.visibleDays.length - 1].date
                 : appWindow.selectedDate
        onRevisionChanged: gridFlick.refreshAllDayFlag()
    }

    CalendarPullDownMenu {}

    // 24-hour timeline body positioned below stickyHeader
    Item {
        id: timelineBody
        x: 0
        y: stickyHeader.height
        width: gridFlick.width
        height: gridFlick.hourHeight * 24

        // Horizontal hour & half-hour grid lines + time axis labels
        Repeater {
            model: 24

            delegate: Item {
                width: timelineBody.width
                height: gridFlick.hourHeight
                y: index * gridFlick.hourHeight

                Label {
                    width: gridFlick.timeGutterWidth - Theme.paddingSmall
                    anchors {
                        left: parent.left
                        top: parent.top
                        topMargin: index === 0 ? 2 : -Math.round(height / 2)
                    }
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: Theme.fontSizeTiny
                    color: Theme.secondaryColor
                    text: gridFlick.formatHourLabel(index)
                }

                // Main hour divider line
                Rectangle {
                    x: gridFlick.timeGutterWidth
                    y: 0
                    width: parent.width - gridFlick.timeGutterWidth - Theme.paddingSmall
                    height: 1
                    color: Theme.rgba(Theme.highlightColor, 0.2)
                }

                // Subtle half-hour guide line
                Rectangle {
                    x: gridFlick.timeGutterWidth
                    y: Math.round(gridFlick.hourHeight / 2)
                    width: parent.width - gridFlick.timeGutterWidth - Theme.paddingSmall
                    height: 1
                    color: Theme.rgba(Theme.highlightColor, 0.08)
                }
            }
        }

        // Day columns with tap-to-create and overlap-laid-out timed event blocks
        Row {
            x: gridFlick.timeGutterWidth
            y: 0
            width: gridFlick.dayColWidth * gridFlick.visibleDays.length
            height: timelineBody.height

            Repeater {
                model: gridFlick.visibleDays

                delegate: Item {
                    id: dayCol
                    property var dayInfo: modelData
                    property bool isToday: dayInfo.key === gridFlick.todayKey
                    property var laidOutEvents: {
                        var _rev = eventIndex.revision
                        return CalUtils.layoutTimedEvents(eventIndex.eventsForKey(dayInfo.key))
                    }

                    width: gridFlick.dayColWidth
                    height: timelineBody.height

                    // Subtle tint on today's column
                    Rectangle {
                        anchors.fill: parent
                        color: dayCol.isToday ? Theme.rgba(Theme.highlightColor, 0.05) : "transparent"
                    }

                    // Left vertical column divider
                    Rectangle {
                        x: 0
                        y: 0
                        width: 1
                        height: parent.height
                        color: Theme.rgba(Theme.highlightColor, 0.16)
                    }

                    // Tap empty slot to create a new event at that hour
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            var clickedHour = Math.floor(mouse.y / gridFlick.hourHeight)
                            if (clickedHour < 0) clickedHour = 0
                            if (clickedHour > 23) clickedHour = 23
                            appWindow.selectedDate = dayCol.dayInfo.date
                            appWindow.openNewEvent(dayCol.dayInfo.date, clickedHour)
                        }
                    }

                    // Timed event blocks
                    Repeater {
                        model: dayCol.laidOutEvents

                        delegate: MouseArea {
                            id: evBlock
                            property var itemData: modelData
                            property color evColor: itemData.color || Theme.highlightColor
                            property real slotWidth: dayCol.width / Math.max(1, itemData.colCount)
                            property real minBlockH: Math.max(Theme.fontSizeExtraSmall * 1.6, gridFlick.hourHeight * 0.42)

                            x: itemData.colIndex * slotWidth + 2
                            y: (itemData.startMin / 60.0) * gridFlick.hourHeight + 1
                            width: Math.max(14, slotWidth - 4)
                            height: Math.max(minBlockH, ((itemData.endMin - itemData.startMin) / 60.0) * gridFlick.hourHeight - 2)
                            z: 5

                            onClicked: {
                                pageStack.push(appWindow.pageUrl("pages/EventDetailPage.qml"), {
                                    eventObj: itemData.event,
                                    occurrenceObj: itemData.occurrence
                                })
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: Math.max(4, Theme.paddingSmall * 0.5)
                                color: Theme.rgba(evBlock.evColor, evBlock.pressed ? 0.48 : 0.28)
                                border.width: 1
                                border.color: Theme.rgba(evBlock.evColor, 0.72)
                                clip: true

                                // Left solid calendar color accent strip
                                Rectangle {
                                    anchors {
                                        left: parent.left
                                        top: parent.top
                                        bottom: parent.bottom
                                    }
                                    width: Math.max(3, Math.round(Theme.paddingSmall * 0.45))
                                    color: evBlock.evColor
                                }

                                Column {
                                    anchors {
                                        left: parent.left
                                        leftMargin: Theme.paddingSmall
                                        right: parent.right
                                        rightMargin: 3
                                        top: parent.top
                                        topMargin: 2
                                    }
                                    spacing: 1

                                    Label {
                                        width: parent.width
                                        maximumLineCount: evBlock.height > gridFlick.hourHeight * 0.85 ? 2 : 1
                                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                        elide: Text.ElideRight
                                        font.pixelSize: gridFlick.dayCount === 7 ? Theme.fontSizeTiny : Theme.fontSizeExtraSmall
                                        font.bold: true
                                        color: Theme.primaryColor
                                        text: itemData.title || appWindow.tr("untitled_event")
                                    }

                                    Label {
                                        visible: evBlock.height >= gridFlick.hourHeight * 0.65 && gridFlick.dayCount <= 3
                                        width: parent.width
                                        truncationMode: TruncationMode.Fade
                                        font.pixelSize: Theme.fontSizeTiny
                                        color: Theme.secondaryColor
                                        text: appWindow.formatTime(itemData.startTime) + " – " + appWindow.formatTime(itemData.endTime)
                                    }
                                }
                            }
                        }
                    }

                    // Live current-time indicator line & dot on today's column
                    Item {
                        visible: dayCol.isToday
                        x: 0
                        y: (gridFlick.nowMinutes / 60.0) * gridFlick.hourHeight
                        width: parent.width
                        height: 2
                        z: 12

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            x: -4
                            width: 8
                            height: 8
                            radius: 4
                            color: "#ff5252"
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: "#ff5252"
                        }
                    }
                }
            }
        }
    }

    // Sticky top header (CalendarTopHeader + Day Columns Bar + All-Day Strip)
    Item {
        id: stickyHeader
        x: 0
        y: Math.max(0, gridFlick.contentY)
        width: gridFlick.width
        height: stickyCol.height
        z: 20

        Rectangle {
            anchors.fill: parent
            color: Theme.rgba(Theme.highlightDimmerColor, 0.96)
        }

        Column {
            id: stickyCol
            width: parent.width
            spacing: 0

            CalendarTopHeader {}

            Item { width: 1; height: Theme.paddingSmall / 2 }

            // Day column header strip
            Item {
                width: parent.width
                height: Theme.itemSizeExtraSmall

                // ISO week badge in left gutter
                Label {
                    visible: appWindow.showWeekNumbers && gridFlick.visibleDays.length > 0
                    width: gridFlick.timeGutterWidth - Theme.paddingSmall
                    height: parent.height
                    horizontalAlignment: Text.AlignRight
                    verticalAlignment: Text.AlignVCenter
                    font.pixelSize: Theme.fontSizeTiny
                    color: Theme.secondaryColor
                    text: gridFlick.visibleDays.length > 0
                          ? appWindow.trFmt("week_short", { num: CalUtils.isoWeekNumber(gridFlick.visibleDays[0].date) })
                          : ""
                }

                Row {
                    x: gridFlick.timeGutterWidth
                    width: gridFlick.dayColWidth * gridFlick.visibleDays.length
                    height: parent.height

                    Repeater {
                        model: gridFlick.visibleDays

                        delegate: MouseArea {
                            id: dayHeaderCell
                            property bool isToday: modelData.key === gridFlick.todayKey
                            property bool isSelected: modelData.key === gridFlick.selectedKey

                            width: gridFlick.dayColWidth
                            height: parent.height
                            onClicked: appWindow.selectedDate = modelData.date

                            Column {
                                anchors.centerIn: parent
                                spacing: 1

                                Label {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    font.pixelSize: Theme.fontSizeTiny
                                    color: dayHeaderCell.isToday
                                           ? Theme.highlightColor
                                           : (dayHeaderCell.isSelected ? Theme.primaryColor : Theme.secondaryColor)
                                    text: Qt.formatDate(modelData.date, gridFlick.dayCount === 1 ? "dddd" : "ddd")
                                }

                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: Math.round(Theme.fontSizeSmall * 1.6)
                                    height: width
                                    radius: width / 2
                                    color: dayHeaderCell.isToday
                                           ? Theme.highlightColor
                                           : (dayHeaderCell.isSelected ? Theme.rgba(Theme.highlightBackgroundColor, 0.35) : "transparent")

                                    Label {
                                        anchors.centerIn: parent
                                        font.pixelSize: Theme.fontSizeExtraSmall
                                        font.bold: dayHeaderCell.isToday || dayHeaderCell.isSelected
                                        color: dayHeaderCell.isToday
                                               ? (Theme.colorScheme === Theme.LightOnDark ? "#000000" : "#ffffff")
                                               : Theme.primaryColor
                                        text: String(modelData.dayNumber)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Collapsible All-Day events strip
            Item {
                visible: gridFlick.hasAnyAllDay
                width: parent.width
                height: visible ? Math.max(Theme.fontSizeSmall + Theme.paddingMedium, allDayRow.height + Theme.paddingSmall) : 0

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.rgba(Theme.highlightColor, 0.16)
                }

                Label {
                    width: gridFlick.timeGutterWidth - Theme.paddingSmall
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: Math.max(10, Math.round(Theme.fontSizeTiny * 0.85))
                    color: Theme.secondaryColor
                    text: appWindow.tr("all_day")
                    elide: Text.ElideRight
                }

                Row {
                    id: allDayRow
                    x: gridFlick.timeGutterWidth
                    y: Theme.paddingSmall / 2
                    width: gridFlick.dayColWidth * gridFlick.visibleDays.length

                    Repeater {
                        model: gridFlick.visibleDays

                        delegate: Column {
                            id: allDayCol
                            property var allDayItems: {
                                var _rev = eventIndex.revision
                                return CalUtils.filterAllDayEvents(eventIndex.eventsForKey(modelData.key))
                            }

                            width: gridFlick.dayColWidth
                            spacing: 2

                            Repeater {
                                model: Math.min(3, allDayCol.allDayItems.length)

                                delegate: MouseArea {
                                    property var evData: allDayCol.allDayItems[index]
                                    width: allDayCol.width - 4
                                    x: 2
                                    height: Theme.fontSizeTiny + Theme.paddingSmall
                                    onClicked: {
                                        pageStack.push(appWindow.pageUrl("pages/EventDetailPage.qml"), {
                                            eventObj: evData.event,
                                            occurrenceObj: evData.occurrence
                                        })
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 4
                                        color: Theme.rgba(evData.color || Theme.highlightColor, 0.35)
                                        border.width: 1
                                        border.color: evData.color || Theme.highlightColor

                                        Label {
                                            anchors {
                                                left: parent.left
                                                right: parent.right
                                                leftMargin: 4
                                                rightMargin: 4
                                                verticalCenter: parent.verticalCenter
                                            }
                                            elide: Text.ElideRight
                                            font.pixelSize: Math.max(10, Math.round(Theme.fontSizeTiny * 0.88))
                                            color: Theme.primaryColor
                                            text: evData.title || appWindow.tr("untitled_event")
                                        }
                                    }
                                }
                            }

                            Label {
                                visible: allDayCol.allDayItems.length > 3
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                font.pixelSize: Math.max(10, Math.round(Theme.fontSizeTiny * 0.8))
                                color: Theme.highlightColor
                                text: "+" + (allDayCol.allDayItems.length - 3)
                            }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.rgba(Theme.highlightColor, 0.3)
            }
        }
    }

    VerticalScrollDecorator {}
}
