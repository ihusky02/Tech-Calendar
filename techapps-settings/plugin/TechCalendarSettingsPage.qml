// SPDX-License-Identifier: GPL-3.0-or-later
// TechCalendarSettingsPage.qml - Drop-in Tech-Calendar settings page for Sailfish OS Settings > TechApps
import QtQuick 2.0
import Sailfish.Silica 1.0
import io.thp.pyotherside 1.5

Page {
    id: page

    allowedOrientations: Orientation.All
    property string uiLang: Qt.locale().name.slice(0, 2).toLowerCase()
    property var cfg: ({
        "defaultView": "agenda",
        "firstDayOfWeek": 1,
        "use24HourFormat": true,
        "showWeekNumbers": true,
        "defaultReminderMinutes": 15,
        "updateChannel": "stable",
        "version": "0.1.2"
    })

    readonly property var views: [
        { "id": "agenda",    "pl": "Agenda",   "en": "Agenda" },
        { "id": "month",     "pl": "Miesiąc",  "en": "Month" },
        { "id": "three_day", "pl": "3 dni",    "en": "3 Days" },
        { "id": "week",      "pl": "Tydzień",  "en": "Week" },
        { "id": "day",       "pl": "Dzień",    "en": "Day" }
    ]

    readonly property var reminders: [
        { "min": -1,   "pl": "Brak",               "en": "None" },
        { "min": 0,    "pl": "W porze wydarzenia", "en": "At event time" },
        { "min": 5,    "pl": "5 minut przed",      "en": "5 minutes before" },
        { "min": 15,   "pl": "15 minut przed",     "en": "15 minutes before" },
        { "min": 30,   "pl": "30 minut przed",     "en": "30 minutes before" },
        { "min": 60,   "pl": "1 godzina przed",    "en": "1 hour before" },
        { "min": 1440, "pl": "1 dzień przed",      "en": "1 day before" }
    ]

    function t(plStr, enStr) {
        return uiLang === "pl" ? plStr : enStr
    }

    function syncControls() {
        var vi = 0
        for (var i = 0; i < views.length; i++) {
            if (views[i].id === cfg.defaultView) { vi = i; break }
        }
        viewCombo.currentIndex = vi
        dayCombo.currentIndex = cfg.firstDayOfWeek === 0 ? 1 : 0

        var ri = 3
        for (var j = 0; j < reminders.length; j++) {
            if (reminders[j].min === cfg.defaultReminderMinutes) { ri = j; break }
        }
        remCombo.currentIndex = ri
        chCombo.currentIndex = cfg.updateChannel === "alpha" ? 1 : 0
    }

    function savePatch(patch) {
        py.call("techcalendar_settings_helper.save_settings", [patch], function(res) {
            if (res) {
                page.cfg = res
                page.syncControls()
            }
        })
    }

    Python {
        id: py
        Component.onCompleted: {
            addImportPath("/usr/share/techapps-settings/apps.d")
            importModule("techcalendar_settings_helper", function() {
                py.call("techcalendar_settings_helper.get_settings", [], function(res) {
                    if (res) {
                        page.cfg = res
                        page.syncControls()
                    }
                })
            })
        }
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge * 2

        Column {
            id: col
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader {
                title: "Tech-Calendar"
                description: "v" + cfg.version
            }

            SectionHeader {
                text: page.t("Wyświetlanie kalendarza", "Calendar Display")
            }

            ComboBox {
                id: viewCombo
                label: page.t("Domyślny widok", "Default View")
                menu: ContextMenu {
                    Repeater {
                        model: page.views
                        delegate: MenuItem {
                            text: page.t(modelData.pl, modelData.en)
                            onClicked: page.savePatch({ "defaultView": modelData.id })
                        }
                    }
                }
            }

            ComboBox {
                id: dayCombo
                label: page.t("Pierwszy dzień tygodnia", "First Day of Week")
                menu: ContextMenu {
                    MenuItem {
                        text: page.t("Poniedziałek", "Monday")
                        onClicked: page.savePatch({ "firstDayOfWeek": 1 })
                    }
                    MenuItem {
                        text: page.t("Niedziela", "Sunday")
                        onClicked: page.savePatch({ "firstDayOfWeek": 0 })
                    }
                }
            }

            TextSwitch {
                text: page.t("Format 24-godzinny", "24-Hour Time Format")
                checked: !!cfg.use24HourFormat
                onClicked: page.savePatch({ "use24HourFormat": checked })
            }

            TextSwitch {
                text: page.t("Pokazuj numery tygodni", "Show Week Numbers")
                checked: !!cfg.showWeekNumbers
                onClicked: page.savePatch({ "showWeekNumbers": checked })
            }

            SectionHeader {
                text: page.t("Przypomnienia i aktualizacje", "Reminders & Updates")
            }

            ComboBox {
                id: remCombo
                label: page.t("Domyślne przypomnienie", "Default Reminder")
                menu: ContextMenu {
                    Repeater {
                        model: page.reminders
                        delegate: MenuItem {
                            text: page.t(modelData.pl, modelData.en)
                            onClicked: page.savePatch({ "defaultReminderMinutes": modelData.min })
                        }
                    }
                }
            }

            ComboBox {
                id: chCombo
                label: page.t("Kanał aktualizacji", "Update Channel")
                menu: ContextMenu {
                    MenuItem { text: "Stable"; onClicked: page.savePatch({ "updateChannel": "stable" }) }
                    MenuItem { text: "Alpha";  onClicked: page.savePatch({ "updateChannel": "alpha" }) }
                }
            }
        }

        VerticalScrollDecorator {}
    }
}
