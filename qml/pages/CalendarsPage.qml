import QtQuick 2.0
import Sailfish.Silica 1.0
import org.nemomobile.calendar 1.0

Page {
    id: calendarsPage

    allowedOrientations: Orientation.All

    NotebookModel { id: notebookModel }

    function toggleNotebookVisibility(uid, currentlyExcluded) {
        var list = Calendar.excludedNotebooks ? Calendar.excludedNotebooks.slice() : []
        var idx = list.indexOf(uid)
        if (currentlyExcluded) {
            if (idx !== -1) list.splice(idx, 1)
        } else {
            if (idx === -1) list.push(uid)
        }
        Calendar.excludedNotebooks = list
    }

    SilicaListView {
        anchors.fill: parent
        model: notebookModel

        PullDownMenu {
            busy: appWindow.syncing

            MenuItem {
                text: appWindow.tr("sync_now")
                onClicked: appWindow.triggerSync()
            }
        }

        header: Column {
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader {
                title: appWindow.tr("calendars_title")
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - Theme.horizontalPageMargin * 2
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: appWindow.tr("calendars_hint")
            }
        }

        delegate: ListItem {
            id: calRow
            contentHeight: Theme.itemSizeMedium

            onClicked: calendarsPage.toggleNotebookVisibility(model.uid, model.excluded)

            Rectangle {
                id: colorDot
                anchors {
                    left: parent.left
                    leftMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                width: Theme.iconSizeSmall
                height: width
                radius: width / 2
                color: model.color || Theme.highlightColor
                opacity: model.excluded ? 0.3 : 1.0
            }

            Column {
                anchors {
                    left: colorDot.right
                    leftMargin: Theme.paddingMedium
                    right: visSwitch.left
                    rightMargin: Theme.paddingSmall
                    verticalCenter: parent.verticalCenter
                }

                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    text: model.name || model.uid
                    color: model.excluded ? Theme.secondaryColor : Theme.primaryColor
                }

                Label {
                    width: parent.width
                    truncationMode: TruncationMode.Fade
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryColor
                    text: {
                        var parts = []
                        parts.push(model.localCalendar ? appWindow.tr("local_calendar") : appWindow.tr("synced_calendar"))
                        if (model.isDefault) parts.push(appWindow.tr("default_badge"))
                        if (model.isReadOnly) parts.push(appWindow.tr("read_only_badge"))
                        return parts.join(" • ")
                    }
                }
            }

            Switch {
                id: visSwitch
                anchors {
                    right: parent.right
                    rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                checked: !model.excluded
                automaticCheck: false
                onClicked: calendarsPage.toggleNotebookVisibility(model.uid, model.excluded)
            }
        }

        VerticalScrollDecorator {}
    }
}
