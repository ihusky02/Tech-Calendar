import QtQuick 2.0
import Sailfish.Silica 1.0
import org.nemomobile.calendar 1.0

Dialog {
    id: editorDialog

    property date initialDate: appWindow.selectedDate
    property int initialHour: -1
    property var sourceEvent: null
    property var sourceOccurrence: null
    property var draftData: null
    readonly property bool isDraftEditor: !sourceEvent && draftData !== null

    property date startDateTime: new Date()
    property date endDateTime: new Date()
    property string selectedCalendarUid: Calendar.defaultNotebook || ""
    property int reminderSeconds: appWindow.defaultReminderMinutes >= 0
                                  ? appWindow.defaultReminderMinutes * 60
                                  : -1

    readonly property var reminderOptions: [
        { sec: -1, key: "reminder_none" },
        { sec: 0, key: "reminder_at_time" },
        { sec: 300, key: "reminder_5m" },
        { sec: 900, key: "reminder_15m" },
        { sec: 1800, key: "reminder_30m" },
        { sec: 3600, key: "reminder_1h" },
        { sec: 86400, key: "reminder_1d" }
    ]

    allowedOrientations: Orientation.All
    canAccept: titleField.text.trim().length > 0

    NotebookModel { id: notebooks }

    function initFromInputs() {
        if (sourceEvent && sourceOccurrence) {
            titleField.text = sourceEvent.displayLabel || ""
            locationField.text = sourceEvent.location || ""
            descriptionField.text = sourceEvent.description || ""
            allDaySwitch.checked = !!sourceEvent.allDay
            startDateTime = new Date(sourceOccurrence.startTime)
            endDateTime = new Date(sourceOccurrence.endTime)
            if (sourceEvent.calendarUid) selectedCalendarUid = sourceEvent.calendarUid
            if (sourceEvent.reminder !== undefined) reminderSeconds = sourceEvent.reminder
        } else if (draftData) {
            titleField.text = draftData.title || ""
            locationField.text = draftData.location || ""
            descriptionField.text = draftData.description || ""
            allDaySwitch.checked = !!draftData.allDay
            if (draftData.hasStart && draftData.startYear > 0 && draftData.startMonth > 0 && draftData.startDay > 0) {
                startDateTime = new Date(
                    draftData.startYear,
                    draftData.startMonth - 1,
                    draftData.startDay,
                    draftData.startHour || 0,
                    draftData.startMinute || 0,
                    0, 0
                )
                if (draftData.hasEnd && draftData.endYear > 0 && draftData.endMonth > 0 && draftData.endDay > 0) {
                    endDateTime = new Date(
                        draftData.endYear,
                        draftData.endMonth - 1,
                        draftData.endDay,
                        draftData.endHour || 0,
                        draftData.endMinute || 0,
                        0, 0
                    )
                } else {
                    endDateTime = new Date(startDateTime.getTime() + 60 * 60 * 1000)
                }
            } else {
                var nowDraft = new Date()
                var baseDraft = appWindow.startOfDay(initialDate)
                var nextHourDraft = (initialHour >= 0 && initialHour <= 23) ? initialHour : (nowDraft.getHours() + 1)
                if (nextHourDraft > 23) nextHourDraft = 9
                baseDraft.setHours(nextHourDraft, 0, 0, 0)
                startDateTime = baseDraft
                endDateTime = new Date(baseDraft.getTime() + 60 * 60 * 1000)
            }
            if (draftData.reminderSeconds !== undefined && Number(draftData.reminderSeconds) >= -1) {
                reminderSeconds = Number(draftData.reminderSeconds)
            }
        } else {
            var now = new Date()
            var base = appWindow.startOfDay(initialDate)
            var nextHour = (initialHour >= 0 && initialHour <= 23) ? initialHour : (now.getHours() + 1)
            if (nextHour > 23) nextHour = 9
            base.setHours(nextHour, 0, 0, 0)
            startDateTime = base
            endDateTime = new Date(base.getTime() + 60 * 60 * 1000)
        }
        syncReminderCombo()
    }

    function syncReminderCombo() {
        var idx = 0
        for (var i = 0; i < reminderOptions.length; i++) {
            if (reminderOptions[i].sec === reminderSeconds) {
                idx = i
                break
            }
        }
        reminderCombo.currentIndex = idx
    }

    function openDatePicker(isStart) {
        var current = isStart ? startDateTime : endDateTime
        var dlg = pageStack.push("Sailfish.Silica.DatePickerDialog", {
            date: current
        })
        dlg.accepted.connect(function() {
            var updated = new Date(
                dlg.year, dlg.month - 1, dlg.day,
                current.getHours(), current.getMinutes(), 0, 0
            )
            if (isStart) {
                var durationMs = Math.max(30 * 60 * 1000, endDateTime.getTime() - startDateTime.getTime())
                startDateTime = updated
                if (endDateTime.getTime() <= startDateTime.getTime()) {
                    endDateTime = new Date(startDateTime.getTime() + durationMs)
                }
            } else {
                endDateTime = updated
                if (endDateTime.getTime() < startDateTime.getTime()) {
                    startDateTime = new Date(endDateTime.getTime() - 60 * 60 * 1000)
                }
            }
        })
    }

    function openTimePicker(isStart) {
        var current = isStart ? startDateTime : endDateTime
        var dlg = pageStack.push("Sailfish.Silica.TimePickerDialog", {
            hour: current.getHours(),
            minute: current.getMinutes(),
            hourMode: appWindow.use24HourFormat ? DateTime.TwentyFourHours : DateTime.TwelveHours
        })
        dlg.accepted.connect(function() {
            var updated = new Date(
                current.getFullYear(), current.getMonth(), current.getDate(),
                dlg.hour, dlg.minute, 0, 0
            )
            if (isStart) {
                var durationMs = Math.max(30 * 60 * 1000, endDateTime.getTime() - startDateTime.getTime())
                startDateTime = updated
                if (endDateTime.getTime() <= startDateTime.getTime()) {
                    endDateTime = new Date(startDateTime.getTime() + durationMs)
                }
            } else {
                endDateTime = updated
            }
        })
    }

    onAccepted: {
        try {
            var mod = sourceEvent
                      ? (sourceOccurrence ? Calendar.createModification(sourceEvent, sourceOccurrence) : Calendar.createModification(sourceEvent))
                      : Calendar.createNewEvent()
            if (!mod) {
                appWindow.toastMessage(appWindow.tr("event_save_failed"))
                return
            }
            mod.displayLabel = titleField.text.trim()
            mod.location = locationField.text.trim()
            mod.description = descriptionField.text.trim()
            mod.allDay = allDaySwitch.checked
            if (selectedCalendarUid && selectedCalendarUid.length > 0) {
                mod.calendarUid = selectedCalendarUid
            }
            mod.reminder = reminderSeconds
            mod.setStartTime(startDateTime, Qt.LocalTime)
            mod.setEndTime(endDateTime, Qt.LocalTime)
            mod.save()
            appWindow.toastMessage(appWindow.tr("event_saved"))
        } catch (err) {
            appWindow.toastMessage(appWindow.tr("event_save_failed") + ": " + String(err))
        }
    }

    Component.onCompleted: initFromInputs()

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: formCol.height + Theme.paddingLarge

        Column {
            id: formCol
            width: parent.width
            spacing: Theme.paddingSmall

            DialogHeader {
                title: sourceEvent ? appWindow.tr("edit_event") : appWindow.tr("new_event")
                acceptText: sourceEvent ? appWindow.tr("save") : appWindow.tr("create")
                cancelText: appWindow.tr("cancel")
            }

            // Human-in-the-loop source banner for incoming TechSuite / .ics drafts
            Rectangle {
                visible: editorDialog.isDraftEditor
                x: Theme.horizontalPageMargin
                width: parent.width - Theme.horizontalPageMargin * 2
                height: draftBannerCol.height + Theme.paddingMedium * 2
                radius: Theme.paddingSmall
                color: Theme.rgba(Theme.highlightBackgroundColor, Theme.highlightBackgroundOpacity * 0.55)
                border.width: 1
                border.color: Theme.rgba(Theme.highlightColor, 0.35)

                Column {
                    id: draftBannerCol
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        leftMargin: Theme.paddingMedium
                        rightMargin: Theme.paddingMedium
                    }
                    spacing: Theme.paddingSmall / 2

                    Label {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        font.pixelSize: Theme.fontSizeSmall
                        font.bold: true
                        color: Theme.highlightColor
                        text: editorDialog.draftData
                              ? appWindow.trFmt("draft_from_app", {
                                    source: appWindow.formatDraftSource(
                                        editorDialog.draftData.sourceApp,
                                        editorDialog.draftData.sourceLabel
                                    )
                                })
                              : ""
                    }

                    Label {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryColor
                        text: appWindow.tr("draft_review_hint")
                    }

                    Label {
                        visible: editorDialog.draftData && (editorDialog.draftData.totalEvents || 1) > 1
                        width: parent.width
                        wrapMode: Text.WordWrap
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Theme.secondaryHighlightColor
                        text: editorDialog.draftData
                              ? appWindow.trFmt("ics_multi_event_note", {
                                    count: editorDialog.draftData.totalEvents
                                })
                              : ""
                    }
                }
            }

            TextField {
                id: titleField
                width: parent.width
                label: appWindow.tr("event_title_label")
                placeholderText: appWindow.tr("event_title_placeholder")
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: locationField.focus = true
            }

            TextSwitch {
                id: allDaySwitch
                text: appWindow.tr("all_day")
            }

            ValueButton {
                label: appWindow.tr("event_start_date")
                value: Qt.formatDate(editorDialog.startDateTime, "ddd, d MMM yyyy")
                onClicked: editorDialog.openDatePicker(true)
            }

            ValueButton {
                visible: !allDaySwitch.checked
                label: appWindow.tr("event_start_time")
                value: appWindow.formatTime(editorDialog.startDateTime)
                onClicked: editorDialog.openTimePicker(true)
            }

            ValueButton {
                label: appWindow.tr("event_end_date")
                value: Qt.formatDate(editorDialog.endDateTime, "ddd, d MMM yyyy")
                onClicked: editorDialog.openDatePicker(false)
            }

            ValueButton {
                visible: !allDaySwitch.checked
                label: appWindow.tr("event_end_time")
                value: appWindow.formatTime(editorDialog.endDateTime)
                onClicked: editorDialog.openTimePicker(false)
            }

            ComboBox {
                id: calendarCombo
                label: appWindow.tr("event_calendar_label")
                menu: ContextMenu {
                    Repeater {
                        model: notebooks
                        delegate: MenuItem {
                            enabled: !model.isReadOnly
                            text: model.name + (model.isReadOnly ? " (" + appWindow.tr("read_only_badge") + ")" : "")
                            onClicked: editorDialog.selectedCalendarUid = model.uid
                            Component.onCompleted: {
                                if (model.uid === editorDialog.selectedCalendarUid) {
                                    calendarCombo.currentIndex = index
                                } else if (!editorDialog.selectedCalendarUid && model.isDefault) {
                                    editorDialog.selectedCalendarUid = model.uid
                                    calendarCombo.currentIndex = index
                                }
                            }
                        }
                    }
                }
            }

            ComboBox {
                id: reminderCombo
                label: appWindow.tr("event_reminder_label")
                menu: ContextMenu {
                    Repeater {
                        model: editorDialog.reminderOptions
                        delegate: MenuItem {
                            text: appWindow.tr(modelData.key)
                            onClicked: editorDialog.reminderSeconds = modelData.sec
                        }
                    }
                }
            }

            TextField {
                id: locationField
                width: parent.width
                label: appWindow.tr("event_location_label")
                placeholderText: appWindow.tr("event_location_placeholder")
                EnterKey.iconSource: "image://theme/icon-m-enter-next"
                EnterKey.onClicked: descriptionField.focus = true
            }

            TextArea {
                id: descriptionField
                width: parent.width
                label: appWindow.tr("event_description_label")
                placeholderText: appWindow.tr("event_description_placeholder")
            }
        }

        VerticalScrollDecorator {}
    }
}
