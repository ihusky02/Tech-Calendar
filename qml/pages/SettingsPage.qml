import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: settingsPage

    allowedOrientations: Orientation.All

    readonly property var viewOptions: [
        { id: "agenda", key: "view_agenda" },
        { id: "month", key: "view_month" },
        { id: "three_day", key: "view_three_day" },
        { id: "week", key: "view_week" },
        { id: "day", key: "view_day" }
    ]

    function syncCombos() {
        var vIdx = 0
        for (var i = 0; i < viewOptions.length; i++) {
            if (viewOptions[i].id === appWindow.activeViewMode) {
                vIdx = i
                break
            }
        }
        defaultViewCombo.currentIndex = vIdx
        firstDayCombo.currentIndex = appWindow.firstDayOfWeek === 0 ? 1 : 0
        channelCombo.currentIndex = appWindow.updateChannel === "alpha" ? 1 : 0
    }

    Component.onCompleted: {
        syncCombos()
        appWindow.refreshUpdateChannel(function() {
            channelCombo.currentIndex = appWindow.updateChannel === "alpha" ? 1 : 0
        })
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge

        Column {
            id: col
            width: parent.width
            spacing: Theme.paddingSmall

            PageHeader {
                title: appWindow.tr("settings_title")
            }

            SectionHeader {
                text: appWindow.tr("section_display")
            }

            ComboBox {
                id: defaultViewCombo
                label: appWindow.tr("default_view_label")
                menu: ContextMenu {
                    Repeater {
                        model: settingsPage.viewOptions
                        delegate: MenuItem {
                            text: appWindow.tr(modelData.key)
                            onClicked: {
                                appWindow.activeViewMode = modelData.id
                                appWindow.saveSettings({ defaultView: modelData.id })
                            }
                        }
                    }
                }
            }

            ComboBox {
                id: firstDayCombo
                label: appWindow.tr("first_day_label")
                menu: ContextMenu {
                    MenuItem {
                        text: appWindow.tr("monday")
                        onClicked: {
                            appWindow.firstDayOfWeek = 1
                            appWindow.saveSettings({ firstDayOfWeek: 1 })
                        }
                    }
                    MenuItem {
                        text: appWindow.tr("sunday")
                        onClicked: {
                            appWindow.firstDayOfWeek = 0
                            appWindow.saveSettings({ firstDayOfWeek: 0 })
                        }
                    }
                }
            }

            TextSwitch {
                text: appWindow.tr("use_24h_label")
                checked: appWindow.use24HourFormat
                onClicked: {
                    appWindow.use24HourFormat = checked
                    appWindow.saveSettings({ use24HourFormat: checked })
                }
            }

            TextSwitch {
                text: appWindow.tr("show_week_numbers_label")
                checked: appWindow.showWeekNumbers
                onClicked: {
                    appWindow.showWeekNumbers = checked
                    appWindow.saveSettings({ showWeekNumbers: checked })
                }
            }

            SectionHeader {
                text: appWindow.tr("section_updates")
            }

            DetailItem {
                label: appWindow.tr("version_label")
                value: "v" + appWindow.appVersion + " (" + (appWindow.updateChannel === "alpha" ? "Alpha" : "Stable") + ")"
            }

            ComboBox {
                id: channelCombo
                label: appWindow.tr("update_channel_label")
                menu: ContextMenu {
                    MenuItem {
                        text: appWindow.tr("channel_stable")
                        onClicked: appWindow.setUpdateChannel("stable")
                    }
                    MenuItem {
                        text: appWindow.tr("channel_alpha")
                        onClicked: appWindow.setUpdateChannel("alpha")
                    }
                }
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - Theme.horizontalPageMargin * 2
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: appWindow.tr("about_blurb")
            }

            Label {
                visible: appWindow.updateStatusText.length > 0
                x: Theme.horizontalPageMargin
                width: parent.width - Theme.horizontalPageMargin * 2
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.highlightColor
                text: appWindow.updateStatusText
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: !appWindow.updateChecking && !appWindow.updateInstalling
                text: appWindow.tr("check_updates")
                onClicked: appWindow.checkForUpdates(true)
            }

            Button {
                visible: appWindow.updateAvailable && appWindow.latestDownloadUrl.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: !appWindow.updateInstalling
                text: appWindow.trFmt("install_update", { ver: appWindow.latestVersion })
                onClicked: appWindow.installLatestUpdate()
            }
        }

        VerticalScrollDecorator {}
    }
}
