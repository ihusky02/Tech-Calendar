import QtQuick 2.0
import Sailfish.Silica 1.0

PullDownMenu {
    busy: appWindow.syncing

    MenuItem {
        text: appWindow.tr("settings_and_about")
        onClicked: pageStack.push(appWindow.pageUrl("pages/SettingsPage.qml"))
    }
    MenuItem {
        text: appWindow.tr("calendars_and_sync")
        onClicked: pageStack.push(appWindow.pageUrl("pages/CalendarsPage.qml"))
    }
    MenuItem {
        text: appWindow.tr("sync_now")
        onClicked: appWindow.triggerSync()
    }
    MenuItem {
        text: appWindow.tr("new_event")
        onClicked: appWindow.openNewEvent(appWindow.selectedDate)
    }
}
