import QtQuick 2.0
import org.nemomobile.calendar 1.0
import "../calendarUtils.js" as CalUtils

Item {
    id: indexRoot

    property date startDate: new Date()
    property date endDate: new Date()
    property var eventsByDate: ({})
    property int totalCount: 0
    property int revision: 0

    visible: false
    width: 0
    height: 0

    function eventsForDate(d) {
        var key = CalUtils.dateKey(d)
        return eventsByDate[key] || []
    }

    function eventsForKey(key) {
        return eventsByDate[key] || []
    }

    function scheduleRebuild() {
        rebuildTimer.restart()
    }

    function rebuildNow() {
        var collected = []
        var n = rangeModel.count
        for (var i = 0; i < n; i++) {
            var ev = rangeModel.get(i, AgendaModel.EventObjectRole)
            var occ = rangeModel.get(i, AgendaModel.OccurrenceObjectRole)
            if (ev && occ) {
                collected.push({
                    event: ev,
                    occurrence: occ
                })
            }
        }
        eventsByDate = CalUtils.indexOccurrences(collected, startDate, endDate)
        totalCount = collected.length
        revision = revision + 1
    }

    onStartDateChanged: scheduleRebuild()
    onEndDateChanged: scheduleRebuild()

    Timer {
        id: rebuildTimer
        interval: 35
        repeat: false
        onTriggered: indexRoot.rebuildNow()
    }

    AgendaModel {
        id: rangeModel
        startDate: indexRoot.startDate
        endDate: indexRoot.endDate
        onUpdated: indexRoot.scheduleRebuild()
        onCountChanged: indexRoot.scheduleRebuild()
    }
}
