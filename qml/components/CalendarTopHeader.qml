import QtQuick 2.0
import Sailfish.Silica 1.0
import "../calendarUtils.js" as CalUtils

Column {
    id: headerCol

    width: parent ? parent.width : Screen.width
    spacing: Theme.paddingSmall

    property string subtitleText: {
        var mode = appWindow.activeViewMode
        if (mode === "week") {
            var ws = CalUtils.startOfWeek(appWindow.selectedDate, appWindow.firstDayOfWeek)
            var we = CalUtils.addDays(ws, 6)
            return Qt.formatDate(ws, "d MMM") + " – " + Qt.formatDate(we, "d MMM")
                   + " • " + appWindow.trFmt("week_short", { num: CalUtils.isoWeekNumber(ws) })
        }
        if (mode === "three_day") {
            var e3 = CalUtils.addDays(appWindow.selectedDate, 2)
            return Qt.formatDate(appWindow.selectedDate, "d MMM") + " – " + Qt.formatDate(e3, "d MMM")
        }
        return appWindow.formatShortDate(appWindow.selectedDate)
    }

    PageHeader {
        title: appWindow.formatMonthYear(appWindow.selectedDate)
        description: headerCol.subtitleText
    }

    Item {
        width: parent.width
        height: Theme.itemSizeExtraSmall

        Row {
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: Theme.horizontalPageMargin
                rightMargin: Theme.horizontalPageMargin
            }
            spacing: Theme.paddingSmall

            IconButton {
                icon.source: "image://theme/icon-m-left"
                onClicked: appWindow.stepSelectedDate(-1)
            }

            Button {
                width: Math.max(Theme.buttonWidthExtraSmall,
                                parent.width - Theme.iconSizeMedium * 3 - Theme.paddingSmall * 6)
                preferredWidth: width
                text: appWindow.tr("today")
                onClicked: appWindow.jumpToToday()
            }

            IconButton {
                icon.source: "image://theme/icon-m-right"
                onClicked: appWindow.stepSelectedDate(1)
            }

            IconButton {
                icon.source: "image://theme/icon-m-add"
                onClicked: appWindow.openNewEvent(appWindow.selectedDate)
            }
        }
    }

    ViewModeBar {
        currentMode: appWindow.activeViewMode
        onModeSelected: appWindow.activeViewMode = mode
    }
}
