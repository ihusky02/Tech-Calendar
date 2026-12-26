import QtQuick 2.0
import Sailfish.Silica 1.0
import org.nemomobile.calendar 1.0
import io.thp.pyotherside 1.5
import "i18n.js" as I18n
import "pages"
import "cover"

ApplicationWindow {
    id: appWindow

    // Immutable Tech Suite package identifier — DO NOT CHANGE across releases
    readonly property string techAppId: "tech.calendar.com.pl"
    property string appVersion: "0.1.1"
    property string uiLang: I18n.detectLang(Qt.locale().name)

    property bool backendLoaded: false
    property var _pendingCalls: []
    property var _pendingDraft: null
    property bool _cliArgsChecked: false
    property bool dbusBridgeReady: false

    // Calendar navigation & view state
    property date todayDate: startOfDay(new Date())
    property date selectedDate: startOfDay(new Date())
    property string activeViewMode: "agenda" // agenda | month | three_day | week | day

    // User settings (loaded from techcalendar_backend.py)
    property int firstDayOfWeek: 1           // 1 = Monday, 0 = Sunday
    property bool use24HourFormat: true
    property bool showWeekNumbers: true
    property int defaultReminderMinutes: 15
    property bool syncing: false

    // GitHub Auto-Updater state
    property string updateChannel: "stable"
    property string updateRepo: "ihusky02/Tech-Calendar"
    property bool updateAvailable: false
    property string latestVersion: ""
    property string latestTag: ""
    property string latestNotes: ""
    property string latestDownloadUrl: ""
    property string latestSha256Url: ""
    property string latestHtmlUrl: "https://github.com/ihusky02/Tech-Calendar/releases"
    property bool updateChecking: false
    property bool updateInstalling: false
    property string updateStatusText: ""
    property bool updateInstalledNeedsRestart: false

    signal toastMessage(string text)
    signal settingsLoaded()

    function tr(key) {
        return I18n.tr(uiLang, key)
    }

    function trFmt(key, params) {
        return I18n.trFmt(uiLang, key, params)
    }

    function startOfDay(d) {
        var dt = d ? new Date(d) : new Date()
        return new Date(dt.getFullYear(), dt.getMonth(), dt.getDate())
    }

    function addDays(d, days) {
        var dt = startOfDay(d)
        dt.setDate(dt.getDate() + days)
        return dt
    }

    function formatTime(d) {
        if (!d) return ""
        return Qt.formatTime(d, use24HourFormat ? "hh:mm" : "h:mm ap")
    }

    function formatShortDate(d) {
        if (!d) return ""
        return Qt.formatDate(d, "ddd, d MMM")
    }

    function formatMonthYear(d) {
        if (!d) return ""
        return Qt.formatDate(d, "MMMM yyyy")
    }

    function jumpToToday() {
        todayDate = startOfDay(new Date())
        selectedDate = todayDate
    }

    function stepSelectedDate(delta) {
        var dt = startOfDay(selectedDate)
        if (activeViewMode === "month") {
            dt.setMonth(dt.getMonth() + delta)
        } else if (activeViewMode === "week") {
            dt.setDate(dt.getDate() + delta * 7)
        } else if (activeViewMode === "three_day") {
            dt.setDate(dt.getDate() + delta * 3)
        } else {
            dt.setDate(dt.getDate() + delta)
        }
        selectedDate = dt
    }

    function openNewEvent(initialDate, initialHour) {
        var d = initialDate ? startOfDay(initialDate) : startOfDay(selectedDate)
        var params = { initialDate: d }
        if (initialHour !== undefined && initialHour !== null && initialHour >= 0) {
            params.initialHour = initialHour
        }
        pageStack.push(pageUrl("pages/EventEditorPage.qml"), params)
    }

    function formatDraftSource(sourceApp, sourceLabel) {
        var appKey = "draft_source_external"
        if (sourceApp === "tech-message" || sourceApp === "fishmessage") appKey = "draft_source_fishmessage"
        else if (sourceApp === "tech-web") appKey = "draft_source_techweb"
        else if (sourceApp === "tech-mail") appKey = "draft_source_techmail"
        else if (sourceApp === "ics") appKey = "draft_source_ics"
        var base = tr(appKey)
        var lbl = sourceLabel ? String(sourceLabel).trim() : ""
        return lbl.length > 0 ? (base + " • " + lbl) : base
    }

    function openDraftEvent(draft) {
        if (!draft) return
        if (draft.hasStart && draft.startYear > 0 && draft.startMonth > 0 && draft.startDay > 0) {
            selectedDate = new Date(draft.startYear, draft.startMonth - 1, draft.startDay)
        }
        if (typeof appWindow.activate === "function") {
            appWindow.activate()
        }
        if (pageStack.busy) {
            _pendingDraft = draft
            return
        }
        _pendingDraft = null
        var params = {
            initialDate: startOfDay(selectedDate),
            draftData: draft
        }
        if (pageStack.currentPage && pageStack.currentPage.isDraftEditor === true) {
            pageStack.replace(pageUrl("pages/EventEditorPage.qml"), params)
        } else {
            pageStack.push(pageUrl("pages/EventEditorPage.qml"), params)
        }
    }

    function handleIncomingDraftJson(payloadJson) {
        callBackend("validate_draft_event", [String(payloadJson || "")], function(res) {
            if (res && res.ok && res.draft) {
                appWindow.openDraftEvent(res.draft)
            } else {
                appWindow.toastMessage(appWindow.tr("draft_invalid"))
            }
        })
    }

    function handleIncomingIcsFile(filePath) {
        callBackend("parse_ics_file", [String(filePath || "")], function(res) {
            if (res && res.ok && res.draft) {
                appWindow.openDraftEvent(res.draft)
            } else {
                appWindow.toastMessage(appWindow.tr("ics_import_failed"))
            }
        })
    }

    function handleIncomingUri(uri) {
        callBackend("parse_tech_calendar_uri", [String(uri || "")], function(res) {
            if (res && res.ok && res.draft) {
                appWindow.openDraftEvent(res.draft)
            } else {
                appWindow.toastMessage(appWindow.tr("draft_invalid"))
            }
        })
    }

    function checkInboxDraft() {
        callBackend("consume_inbox_draft", [], function(res) {
            if (res && res.ok && res.hasDraft && res.draft) {
                appWindow.openDraftEvent(res.draft)
            }
        })
    }

    function checkLaunchArguments() {
        if (_cliArgsChecked) return
        _cliArgsChecked = true
        try {
            var args = Qt.application.arguments || []
            for (var i = 1; i < args.length; i++) {
                var a = String(args[i] || "").trim()
                if (!a || a === "harbour-tech-calendar" || a.indexOf("-") === 0) continue
                if (a.indexOf("tech-calendar://") === 0 || a.indexOf("file://") === 0 || /\.ics$/i.test(a)) {
                    handleIncomingUri(a)
                    return
                }
            }
        } catch (e) {
            // Ignore if arguments unavailable
        }
    }

    // Prefer auto-updated QML in ~/.local/share/harbour-tech-calendar/runtime/qml/ when installed
    property string _userRuntimeQml: "file://" + StandardPaths.genericData + "/harbour-tech-calendar/runtime/qml/"
    property bool useUserRuntime: false

    function pageUrl(relPath) {
        return useUserRuntime ? (_userRuntimeQml + relPath) : Qt.resolvedUrl(relPath)
    }

    Loader {
        id: runtimeProbe
        visible: false
        width: 0
        height: 0
        source: appWindow._userRuntimeQml + "RuntimeMarker.qml"
        onStatusChanged: {
            if (status === Loader.Ready) {
                appWindow.useUserRuntime = true
                if (item && item.runtimeVersion) appWindow.appVersion = item.runtimeVersion
                source = ""
            } else if (status === Loader.Error) {
                appWindow.useUserRuntime = false
            }
        }
    }

    // Resilient D-Bus bridge (org.techsuite.Calendar); never crashes app if Nemo.DBus is missing
    Loader {
        id: dbusBridgeLoader
        visible: false
        width: 0
        height: 0
        source: appWindow.pageUrl("components/TechSuiteDBusBridge.qml")
        onStatusChanged: {
            if (status === Loader.Ready) {
                appWindow.dbusBridgeReady = true
            } else if (status === Loader.Error) {
                appWindow.dbusBridgeReady = false
                console.warn("Tech-Calendar: D-Bus bridge unavailable, using inbox fallback only")
            }
        }
    }

    Connections {
        target: pageStack
        onBusyChanged: {
            if (!pageStack.busy && appWindow._pendingDraft) {
                var d = appWindow._pendingDraft
                appWindow._pendingDraft = null
                appWindow.openDraftEvent(d)
            }
        }
    }

    Connections {
        target: Qt.application
        onStateChanged: {
            if (Qt.application.state === Qt.ApplicationActive && appWindow.backendLoaded) {
                appWindow.checkInboxDraft()
            }
        }
    }

    // Shared 7-day AgendaModel used by the Sailfish CoverPage
    AgendaModel {
        id: coverAgendaModel
        startDate: appWindow.todayDate
        endDate: appWindow.addDays(appWindow.todayDate, 7)
    }
    property alias coverModel: coverAgendaModel

    initialPage: Component { MainPage {} }
    cover: Component { CoverPage {} }
    allowedOrientations: defaultAllowedOrientations

    Python {
        id: py
        property bool initialized: false

        function ensureLoaded(cb) {
            if (appWindow.backendLoaded) {
                if (cb) cb()
                return
            }
            if (cb) appWindow._pendingCalls.push(cb)
            if (initialized) return
            initialized = true

            var userPy = StandardPaths.genericData + "/harbour-tech-calendar/runtime/python"
            addImportPath(userPy)
            var relUrl = Qt.resolvedUrl("../python").toString()
            var relPath = relUrl.indexOf("file://") === 0 ? relUrl.slice(7) : relUrl
            addImportPath(relPath)
            addImportPath("/usr/share/harbour-tech-calendar/python")

            setHandler("syncFinished", function(res) {
                appWindow.syncing = false
                if (!res) return
                if (!res.ok) {
                    appWindow.toastMessage(appWindow.trFmt("sync_failed", { err: res.error || "D-Bus" }))
                } else if ((res.count || 0) > 0) {
                    appWindow.toastMessage(appWindow.trFmt("sync_done", { count: res.count }))
                } else {
                    appWindow.toastMessage(appWindow.tr("sync_no_profiles"))
                }
            })

            setHandler("updateCheckFinished", function(res) {
                appWindow.updateChecking = false
                if (!res) return
                if (res.channel) appWindow.updateChannel = res.channel
                if (res.repo) appWindow.updateRepo = res.repo
                if (res.currentVersion) appWindow.appVersion = res.currentVersion
                appWindow.updateAvailable = !!res.hasUpdate
                appWindow.latestVersion = res.latestVersion || appWindow.appVersion
                appWindow.latestTag = res.tag || ""
                appWindow.latestNotes = res.notes || ""
                appWindow.latestDownloadUrl = res.downloadUrl || ""
                appWindow.latestSha256Url = res.sha256Url || ""
                if (res.htmlUrl) appWindow.latestHtmlUrl = res.htmlUrl
                if (!res.ok) {
                    appWindow.updateStatusText = appWindow.trFmt("update_check_failed", { err: res.error || "network" })
                } else if (res.hasUpdate) {
                    appWindow.updateStatusText = appWindow.trFmt("new_version_available", { ver: res.latestVersion })
                } else {
                    appWindow.updateStatusText = appWindow.trFmt("up_to_date", { ver: appWindow.appVersion })
                }
            })

            setHandler("updateInstallProgress", function(p) {
                if (!p) return
                if (p.stageKey === "downloading") appWindow.updateStatusText = appWindow.tr("stage_downloading")
                else if (p.stageKey === "verifying") appWindow.updateStatusText = appWindow.tr("stage_verifying")
                else if (p.stageKey === "extracting") appWindow.updateStatusText = appWindow.tr("stage_extracting")
            })

            setHandler("updateInstallFinished", function(res) {
                appWindow.updateInstalling = false
                if (res && res.ok) {
                    appWindow.appVersion = res.installedVersion || appWindow.latestVersion
                    appWindow.updateAvailable = false
                    appWindow.updateInstalledNeedsRestart = true
                    appWindow.updateStatusText = appWindow.trFmt("updated_restart", { ver: appWindow.appVersion })
                } else {
                    appWindow.updateStatusText = appWindow.trFmt("update_failed", { err: (res && res.error) ? res.error : "error" })
                }
            })

            importModule("techcalendar_backend", function() {
                appWindow.backendLoaded = true
                call("techcalendar_backend.get_current_version", [], function(v) {
                    if (v) appWindow.appVersion = v
                })
                call("techcalendar_backend.get_system_language", [], function(sysLang) {
                    if (sysLang && appWindow.uiLang === "en" && sysLang !== "en") {
                        appWindow.uiLang = I18n.detectLang(sysLang)
                    }
                })
                appWindow.loadSettings()
                appWindow.refreshUpdateChannel()
                appWindow.checkLaunchArguments()
                appWindow.checkInboxDraft()
                var q = appWindow._pendingCalls.slice()
                appWindow._pendingCalls = []
                for (var i = 0; i < q.length; i++) q[i]()
            })
        }

        onError: {
            appWindow.syncing = false
            appWindow.updateChecking = false
            appWindow.updateInstalling = false
            appWindow.toastMessage(traceback)
        }
    }

    function callBackend(fn, args, cb) {
        py.ensureLoaded(function() {
            py.call("techcalendar_backend." + fn, args || [], cb || function() {})
        })
    }

    function loadSettings() {
        callBackend("load_settings", [], function(s) {
            if (!s) return
            if (s.defaultView) appWindow.activeViewMode = s.defaultView
            if (s.firstDayOfWeek !== undefined) appWindow.firstDayOfWeek = Number(s.firstDayOfWeek)
            if (s.use24HourFormat !== undefined) appWindow.use24HourFormat = !!s.use24HourFormat
            if (s.showWeekNumbers !== undefined) appWindow.showWeekNumbers = !!s.showWeekNumbers
            if (s.defaultReminderMinutes !== undefined) appWindow.defaultReminderMinutes = Number(s.defaultReminderMinutes)
            appWindow.settingsLoaded()
        })
    }

    function saveSettings(updates) {
        callBackend("save_settings", [updates || {}])
    }

    function triggerSync() {
        if (syncing) return
        syncing = true
        toastMessage(tr("sync_started"))
        callBackend("trigger_buteo_sync", [])
    }

    function refreshUpdateChannel(cb) {
        callBackend("get_update_channel", [], function(res) {
            if (res && res.channel) {
                appWindow.updateChannel = res.channel
                appWindow.updateRepo = res.repo || "ihusky02/Tech-Calendar"
                appWindow.latestHtmlUrl = "https://github.com/" + appWindow.updateRepo + "/releases"
            }
            if (cb) cb(res)
        })
    }

    function setUpdateChannel(channel, cb) {
        callBackend("set_update_channel", [channel], function(res) {
            if (res && res.channel) {
                appWindow.updateChannel = res.channel
                appWindow.updateRepo = res.repo || "ihusky02/Tech-Calendar"
                appWindow.latestHtmlUrl = "https://github.com/" + appWindow.updateRepo + "/releases"
                appWindow.updateAvailable = false
                appWindow.updateStatusText = ""
                appWindow.toastMessage(appWindow.trFmt("channel_switched", {
                    channel: res.channel === "alpha" ? "Alpha" : "Stable"
                }))
            }
            if (cb) cb(res)
        })
    }

    function checkForUpdates(force) {
        if (updateChecking || updateInstalling) return
        if (force) {
            updateChecking = true
            updateStatusText = tr("checking_updates")
        }
        callBackend("check_update", [!!force])
    }

    function installLatestUpdate() {
        if (updateInstalling || !latestDownloadUrl) return
        updateInstalling = true
        updateStatusText = tr("starting_download")
        callBackend("install_update", [latestDownloadUrl, latestSha256Url, latestVersion])
    }

    // Refresh todayDate periodically when the app stays open past midnight
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: {
            var nowDay = appWindow.startOfDay(new Date())
            if (nowDay.getTime() !== appWindow.todayDate.getTime()) {
                appWindow.todayDate = nowDay
            }
        }
    }

    Component.onCompleted: py.ensureLoaded()
}
