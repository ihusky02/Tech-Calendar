.pragma library

function startOfDay(d) {
    var dt = d ? new Date(d.getTime()) : new Date();
    return new Date(dt.getFullYear(), dt.getMonth(), dt.getDate(), 0, 0, 0, 0);
}

function addDays(d, days) {
    var dt = startOfDay(d);
    dt.setDate(dt.getDate() + days);
    return dt;
}

function sameDay(a, b) {
    if (!a || !b) return false;
    return a.getFullYear() === b.getFullYear() &&
           a.getMonth() === b.getMonth() &&
           a.getDate() === b.getDate();
}

function dateKey(d) {
    var dt = startOfDay(d);
    var y = dt.getFullYear();
    var m = dt.getMonth() + 1;
    var day = dt.getDate();
    return y + "-" + (m < 10 ? "0" + m : "" + m) + "-" + (day < 10 ? "0" + day : "" + day);
}

function startOfWeek(d, firstDayOfWeek) {
    var dt = startOfDay(d);
    var first = (firstDayOfWeek === 0) ? 0 : 1;
    var diff = (dt.getDay() - first + 7) % 7;
    dt.setDate(dt.getDate() - diff);
    return dt;
}

function isoWeekNumber(d) {
    var dt = startOfDay(d);
    var dayNum = (dt.getDay() + 6) % 7; // Mon=0 .. Sun=6
    dt.setDate(dt.getDate() - dayNum + 3); // Thursday of this week
    var firstThursday = new Date(dt.getFullYear(), 0, 4);
    var firstDayNum = (firstThursday.getDay() + 6) % 7;
    firstThursday.setDate(firstThursday.getDate() - firstDayNum + 3);
    var diffDays = Math.round((dt.getTime() - firstThursday.getTime()) / 86400000);
    return 1 + Math.floor(diffDays / 7);
}

function buildMonthGrid(anchorDate, firstDayOfWeek) {
    var dt = startOfDay(anchorDate);
    var year = dt.getFullYear();
    var month = dt.getMonth();
    var firstOfMonth = new Date(year, month, 1);
    var lastOfMonth = new Date(year, month + 1, 0);

    var gridStart = startOfWeek(firstOfMonth, firstDayOfWeek);
    var lastWeekStart = startOfWeek(lastOfMonth, firstDayOfWeek);
    var gridEnd = addDays(lastWeekStart, 6);

    var days = [];
    var weeks = [];
    var cur = new Date(gridStart.getTime());
    while (cur.getTime() <= gridEnd.getTime()) {
        if (days.length % 7 === 0) {
            weeks.push(isoWeekNumber(cur));
        }
        days.push({
            date: new Date(cur.getTime()),
            key: dateKey(cur),
            dayNumber: cur.getDate(),
            inCurrentMonth: cur.getMonth() === month
        });
        cur = addDays(cur, 1);
    }

    return {
        year: year,
        month: month,
        startDate: gridStart,
        endDate: gridEnd,
        rowCount: weeks.length,
        weekNumbers: weeks,
        days: days
    };
}

function buildVisibleDays(anchorDate, dayCount, firstDayOfWeek) {
    var base;
    if (dayCount === 7) {
        base = startOfWeek(anchorDate, firstDayOfWeek);
    } else {
        base = startOfDay(anchorDate);
    }
    var list = [];
    for (var i = 0; i < dayCount; i++) {
        var d = addDays(base, i);
        list.push({
            date: d,
            key: dateKey(d),
            dayNumber: d.getDate()
        });
    }
    return list;
}

function indexOccurrences(items, rangeStart, rangeEnd) {
    var byDate = {};
    var rStart = startOfDay(rangeStart);
    var rEnd = startOfDay(rangeEnd);
    var rStartMs = rStart.getTime();
    var rEndMs = rEnd.getTime();

    for (var i = 0; i < items.length; i++) {
        var entry = items[i];
        if (!entry || !entry.event || !entry.occurrence) continue;
        var ev = entry.event;
        var occ = entry.occurrence;
        var sTime = occ.startTime ? new Date(occ.startTime.getTime()) : null;
        if (!sTime) continue;
        var eTime = occ.endTime ? new Date(occ.endTime.getTime()) : new Date(sTime.getTime() + 3600000);
        if (eTime.getTime() < sTime.getTime()) {
            eTime = new Date(sTime.getTime() + 1800000);
        }

        var sDay = startOfDay(sTime);
        var effectiveEnd = new Date(eTime.getTime());
        // If endTime is exactly 00:00 on a later day, treat previous day as last occupied day
        if (effectiveEnd.getTime() > sTime.getTime() &&
            effectiveEnd.getHours() === 0 &&
            effectiveEnd.getMinutes() === 0 &&
            effectiveEnd.getSeconds() === 0) {
            effectiveEnd = new Date(effectiveEnd.getTime() - 60000);
        }
        var eDay = startOfDay(effectiveEnd);
        if (eDay.getTime() < sDay.getTime()) {
            eDay = sDay;
        }

        var spanMs = eTime.getTime() - sTime.getTime();
        var isAllDay = !!ev.allDay || spanMs >= 24 * 3600000;

        var cur = sDay.getTime() < rStartMs ? new Date(rStartMs) : new Date(sDay.getTime());
        var lastMs = eDay.getTime() > rEndMs ? rEndMs : eDay.getTime();

        var guard = 0;
        while (cur.getTime() <= lastMs && guard < 62) {
            guard++;
            var key = dateKey(cur);
            if (!byDate[key]) byDate[key] = [];

            var dayStartMs = cur.getTime();
            var dayEndMs = addDays(cur, 1).getTime();
            var startMin = 0;
            var endMin = 1440;

            if (!isAllDay) {
                var clippedStart = Math.max(dayStartMs, sTime.getTime());
                var clippedEnd = Math.min(dayEndMs, eTime.getTime());
                startMin = Math.floor((clippedStart - dayStartMs) / 60000);
                endMin = Math.ceil((clippedEnd - dayStartMs) / 60000);
                if (endMin <= startMin) {
                    endMin = Math.min(1440, startMin + 30);
                }
            }

            byDate[key].push({
                event: ev,
                occurrence: occ,
                title: ev.displayLabel || "",
                location: ev.location || "",
                color: ev.color || "",
                allDay: isAllDay,
                readOnly: !!ev.readOnly,
                startTime: sTime,
                endTime: eTime,
                startMin: startMin,
                endMin: endMin
            });

            cur = addDays(cur, 1);
        }
    }

    // Sort each day's events: all-day first, then by startMin ascending
    for (var k in byDate) {
        if (byDate.hasOwnProperty(k)) {
            byDate[k].sort(function(a, b) {
                if (a.allDay !== b.allDay) return a.allDay ? -1 : 1;
                if (a.startMin !== b.startMin) return a.startMin - b.startMin;
                return (b.endMin - b.startMin) - (a.endMin - a.startMin);
            });
        }
    }

    return byDate;
}

function layoutTimedEvents(dayEvents) {
    var timed = [];
    for (var i = 0; i < dayEvents.length; i++) {
        if (!dayEvents[i].allDay) {
            timed.push({
                event: dayEvents[i].event,
                occurrence: dayEvents[i].occurrence,
                title: dayEvents[i].title,
                location: dayEvents[i].location,
                color: dayEvents[i].color,
                readOnly: dayEvents[i].readOnly,
                startTime: dayEvents[i].startTime,
                endTime: dayEvents[i].endTime,
                startMin: dayEvents[i].startMin,
                endMin: Math.max(dayEvents[i].startMin + 25, dayEvents[i].endMin),
                colIndex: 0,
                colCount: 1
            });
        }
    }

    timed.sort(function(a, b) {
        if (a.startMin !== b.startMin) return a.startMin - b.startMin;
        return b.endMin - a.endMin;
    });

    // Pack overlapping clusters into side-by-side columns
    var idx = 0;
    while (idx < timed.length) {
        var cluster = [timed[idx]];
        var clusterEnd = timed[idx].endMin;
        idx++;

        while (idx < timed.length && timed[idx].startMin < clusterEnd) {
            cluster.push(timed[idx]);
            if (timed[idx].endMin > clusterEnd) {
                clusterEnd = timed[idx].endMin;
            }
            idx++;
        }

        var colEnds = [];
        for (var c = 0; c < cluster.length; c++) {
            var ev = cluster[c];
            var placed = -1;
            for (var col = 0; col < colEnds.length; col++) {
                if (colEnds[col] <= ev.startMin) {
                    placed = col;
                    colEnds[col] = ev.endMin;
                    break;
                }
            }
            if (placed === -1) {
                placed = colEnds.length;
                colEnds.push(ev.endMin);
            }
            ev.colIndex = placed;
        }

        var totalCols = Math.max(1, colEnds.length);
        for (var j = 0; j < cluster.length; j++) {
            cluster[j].colCount = totalCols;
        }
    }

    return timed;
}

function filterAllDayEvents(dayEvents) {
    var result = [];
    for (var i = 0; i < dayEvents.length; i++) {
        if (dayEvents[i].allDay) result.push(dayEvents[i]);
    }
    return result;
}
