/*
 * Copyright 2015  Martin Kotelnik <clearmartin@seznam.cz>
 *
 * This program is free software; you can redistribute it and/or
 * modify it under the terms of the GNU General Public License as
 * published by the Free Software Foundation; either version 2 of
 * the License, or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <http: //www.gnu.org/licenses/>.
 */
import QtQuick
import "../../code/data-loader.js" as DataLoader
import "../../code/unit-utils.js" as UnitUtils

Item {
    id: owm

    property string providerId: 'owm'
    property string urlPrefix: 'https://api.openweathermap.org/data/2.5'
    property string appIdAndModeSuffix: '&units=metric&appid=5819a34c58f8f07bc282820ca08948f1'
    property var activeXhrs: []
    property var activeLoadState: null

    function abortRequests() {
        if (activeLoadState) {
            activeLoadState.aborted = true
        }
        var xhrs = activeXhrs || []
        activeXhrs = []
        for (var i = 0; i < xhrs.length; i++) {
            try {
                if (xhrs[i] && typeof xhrs[i].abort === 'function') {
                    xhrs[i].abort()
                }
            } catch (e) {
            }
        }
    }

    function getDisplayOffsetSec() {
        switch (main.timezoneType) {
        case 0:
            return main.getLocalOffsetSec()
        case 1:
            return 0
        case 2:
            return parseInt(currentPlace.timezoneOffset, 10) || 0
        default:
            return main.getLocalOffsetSec()
        }
    }

    function formatUtcOffsetName(offsetSec) {
        if (offsetSec === main.getLocalOffsetSec()) {
            return main.getLocalTimeZone()
        }
        var sign = offsetSec >= 0 ? "+" : "-"
        var absSec = Math.abs(offsetSec)
        var hrs = Math.floor(absSec / 3600)
        var mins = Math.floor((absSec % 3600) / 60)
        if (mins === 0) {
            return "UTC" + sign + hrs
        }
        return "UTC" + sign + hrs + ":" + (mins < 10 ? "0" + mins : mins)
    }

    function formatClockTime(dateObj) {
        if (!(dateObj instanceof Date) || isNaN(dateObj.getTime())) {
            return "00:00"
        }
        var h = dateObj.getHours()
        var m = dateObj.getMinutes()
        var mm = m < 10 ? ("0" + m) : String(m)
        if (main.twelveHourClockEnabled) {
            var ampm = h >= 12 ? "PM" : "AM"
            var h12 = h % 12
            if (h12 === 0) {
                h12 = 12
            }
            return h12 + ":" + mm + " " + ampm
        }
        var hh = h < 10 ? ("0" + h) : String(h)
        return hh + ":" + mm
    }

    function computeIsDaytime(utcMs, sunriseMs, sunsetMs) {
        if (!sunriseMs || !sunsetMs || isNaN(sunriseMs) || isNaN(sunsetMs)) {
            return true
        }
        var dayMs = 86400000
        var sr = sunriseMs
        var ss = sunsetMs
        if (ss <= sr) {
            ss += dayMs
        }
        var dayMidMs = (sr + ss) / 2
        var dayShift = dayMs * Math.round((utcMs - dayMidMs) / dayMs)
        return (utcMs >= sr + dayShift) && (utcMs < ss + dayShift)
    }

    function toFiniteNumber(val, fallback) {
        var n = Number(val)
        return (val !== undefined && val !== null && !isNaN(n) && isFinite(n)) ? n : fallback
    }

    function extractPrecipMm(item) {
        var total = 0
        if (item && item.rain) {
            if (typeof item.rain["3h"] === "number" && !isNaN(item.rain["3h"])) {
                total += item.rain["3h"]
            } else if (typeof item.rain["1h"] === "number" && !isNaN(item.rain["1h"])) {
                total += item.rain["1h"]
            }
        }
        if (item && item.snow) {
            if (typeof item.snow["3h"] === "number" && !isNaN(item.snow["3h"])) {
                total += item.snow["3h"]
            } else if (typeof item.snow["1h"] === "number" && !isNaN(item.snow["1h"])) {
                total += item.snow["1h"]
            }
        }
        return total
    }

    function loadDataFromInternet(successCallback, failureCallback, locationObject) {
        dbgprint2("OWM loadDataFromInternet")
        abortRequests()

        var state = {
            current: null,
            daily: null,
            forecast: null,
            failed: false,
            done: false,
            aborted: false
        }
        activeLoadState = state

        var placeIdentifier = locationObject.placeIdentifier
        var versionParam = '&v=' + Date.now()
        var url1 = ""
        var url2 = ""
        var url3 = ""

        if (!useOnlineWeatherData) {
            url1 = Qt.resolvedUrl('../../code/weather/current.' + placeIdentifier + '.json')
            url2 = Qt.resolvedUrl('../../code/weather/daily.' + placeIdentifier + '.json')
            url3 = Qt.resolvedUrl('../../code/weather/forecast.' + placeIdentifier + '.json')
        } else {
            url1 = urlPrefix + '/weather?id=' + placeIdentifier + appIdAndModeSuffix + versionParam
            url2 = urlPrefix + '/forecast/daily?id=' + placeIdentifier + '&cnt=9' + appIdAndModeSuffix + versionParam
            url3 = urlPrefix + '/forecast?id=' + placeIdentifier + appIdAndModeSuffix + versionParam
        }

        function handleFailure(reason) {
            if (state.aborted || state.failed || state.done) {
                return
            }
            state.failed = true
            dbgprint("OWM fetch failed: " + reason)
            abortRequests()
            if (typeof failureCallback === 'function') {
                failureCallback()
            }
        }

        function tryFinalize() {
            if (state.aborted || state.failed || state.done) {
                return
            }
            if (!state.current || !state.daily || !state.forecast) {
                return
            }
            if (!state.current.main || !Array.isArray(state.forecast.list) || state.forecast.list.length === 0) {
                handleFailure("Incomplete OWM response payload")
                return
            }
            state.done = true
            activeXhrs = []

            updateCurrentWeather(state.current, state.forecast)
            getTimeZoneName()
            updateNextDaysModel(state.current, state.daily, state.forecast)
            buildMeteogramData(state.current, state.forecast)
            main.loadingDataComplete = true
            if (typeof successCallback === 'function') {
                successCallback()
            }
        }

        function makeSuccessHandler(slotName) {
            return function(jsonString) {
                if (state.aborted || state.failed || state.done) {
                    return
                }
                var parsed = null
                try {
                    parsed = JSON.parse(jsonString)
                } catch (e) {
                    handleFailure("JSON parse error for " + slotName + ": " + e)
                    return
                }
                if (!parsed || (parsed.cod !== undefined && Number(parsed.cod) !== 200)) {
                    handleFailure("API error for " + slotName)
                    return
                }
                state[slotName] = parsed
                tryFinalize()
            }
        }

        var timeoutMs = (main.loadingData && main.loadingData.loadingDataTimeoutMs) ? main.loadingData.loadingDataTimeoutMs : 15000
        var xhr1 = DataLoader.fetchJsonFromInternet(url1, makeSuccessHandler('current'), function() { handleFailure('current') }, timeoutMs)
        var xhr2 = DataLoader.fetchJsonFromInternet(url2, makeSuccessHandler('daily'), function() { handleFailure('daily') }, timeoutMs)
        var xhr3 = DataLoader.fetchJsonFromInternet(url3, makeSuccessHandler('forecast'), function() { handleFailure('forecast') }, timeoutMs)

        activeXhrs = [xhr1, xhr2, xhr3]
        return activeXhrs
    }

    function updateCurrentWeather(current, forecast) {
        dbgprint2('updateCurrentWeather (OWM)')
        var weatherArr = Array.isArray(current.weather) ? current.weather : []
        var firstWeather = weatherArr.length > 0 ? weatherArr[0] : {}
        var wind = current.wind || {}
        var clouds = current.clouds || {}
        var sys = current.sys || {}

        var tzOffsetSec = Math.round(toFiniteNumber(current.timezone, 0))
        currentPlace.timezoneOffset = tzOffsetSec

        var updatedSec = toFiniteNumber(current.dt, Math.floor(Date.now() / 1000))
        var sunRiseSec = toFiniteNumber(sys.sunrise, 0)
        var sunSetSec = toFiniteNumber(sys.sunset, 0)

        var updatedDate = new Date(updatedSec * 1000)
        var sunRiseDate = sunRiseSec > 0 ? new Date(sunRiseSec * 1000) : new Date("2000-01-01T00:00:00Z")
        var sunSetDate = sunSetSec > 0 ? new Date(sunSetSec * 1000) : new Date("2000-01-01T00:00:00Z")

        var displayOffset = getDisplayOffsetSec()
        currentWeatherModel.temperature = toFiniteNumber(current.main.temp, -9999)
        currentWeatherModel.iconName = firstWeather.id !== undefined ? String(firstWeather.id) : ""
        currentWeatherModel.humidity = Math.round(toFiniteNumber(current.main.humidity, 0))
        currentWeatherModel.pressureHpa = toFiniteNumber(current.main.pressure, 0)
        currentWeatherModel.windSpeedMps = toFiniteNumber(wind.speed, 0)
        currentWeatherModel.windDirection = toFiniteNumber(wind.deg, 0)
        currentWeatherModel.cloudiness = Math.round(toFiniteNumber(clouds.all, 0))
        currentWeatherModel.updated = updatedDate
        currentWeatherModel.sunRise = sunRiseDate
        currentWeatherModel.sunSet = sunSetDate
        currentWeatherModel.sunRiseTime = formatClockTime(UnitUtils.convertDate(sunRiseDate, main.timezoneType, displayOffset))
        currentWeatherModel.sunSetTime = formatClockTime(UnitUtils.convertDate(sunSetDate, main.timezoneType, displayOffset))
        currentWeatherModel.isDay = computeIsDaytime(updatedDate.getTime(), sunRiseDate.getTime(), sunSetDate.getTime()) ? 0 : 1

        var list = Array.isArray(forecast.list) ? forecast.list : []
        var nfItem = list.length > 1 ? list[1] : (list.length > 0 ? list[0] : null)
        if (nfItem && nfItem.main) {
            var nfWeatherArr = Array.isArray(nfItem.weather) ? nfItem.weather : []
            var nfWeather = nfWeatherArr.length > 0 ? nfWeatherArr[0] : {}
            currentWeatherModel.nearFutureWeather = {
                iconName: nfWeather.id !== undefined ? String(nfWeather.id) : null,
                temperature: toFiniteNumber(nfItem.main.temp, null)
            }
        }
    }

    function dayKeyFromDate(d) {
        var y = d.getFullYear()
        var m = d.getMonth() + 1
        var day = d.getDate()
        return y + "-" + (m < 10 ? "0" + m : m) + "-" + (day < 10 ? "0" + day : day)
    }

    function updateNextDaysModel(current, daily, forecast) {
        function blankObject(title) {
            var o = { dayTitle: title || "" }
            for (var f = 0; f < 4; f++) {
                o["temperature" + f] = -999
                o["iconName" + f] = ""
                o["hidden" + f] = true
                o["partOfDay" + f] = (f === 1 || f === 2) ? 0 : 1
            }
            return o
        }

        dbgprint2("updateNextDaysModel (OWM)")
        nextDaysModel.clear()

        var offsetSec = getDisplayOffsetSec()
        var currentSec = toFiniteNumber(current.dt, Math.floor(Date.now() / 1000))
        var hideBeforeMs = (currentSec - 3 * 3600) * 1000
        var slotHours = [3, 9, 15, 21]
        var localOffsetFromUtcMs = new Date().getTimezoneOffset() * 60000

        var dailyList = (daily && Array.isArray(daily.list)) ? daily.list : []
        var dayBuckets = []
        var bucketMap = {}

        for (var i = 0; i < dailyList.length; i++) {
            var dItem = dailyList[i]
            if (!dItem || !dItem.temp || dItem.dt === undefined) {
                continue
            }
            var dUtcDate = new Date(dItem.dt * 1000)
            var dDisplay = UnitUtils.convertDate(dUtcDate, main.timezoneType, offsetSec)
            var key = dayKeyFromDate(dDisplay)
            if (bucketMap[key] !== undefined) {
                continue
            }
            var bucket = blankObject(composeNextDayTitle(dDisplay))
            var dWeatherArr = Array.isArray(dItem.weather) ? dItem.weather : []
            var dIcon = (dWeatherArr.length > 0 && dWeatherArr[0].id !== undefined) ? String(dWeatherArr[0].id) : ""
            var srMs = dItem.sunrise ? dItem.sunrise * 1000 : 0
            var ssMs = dItem.sunset ? dItem.sunset * 1000 : 0
            var temps = [
                toFiniteNumber(dItem.temp.morn, -999),
                toFiniteNumber(dItem.temp.day, -999),
                toFiniteNumber(dItem.temp.eve, -999),
                toFiniteNumber(dItem.temp.night, -999)
            ]

            for (var s = 0; s < 4; s++) {
                // Convert target wall-clock slot (03/09/15/21 in display TZ) back to true UTC ms.
                var wallSlot = new Date(dDisplay.getFullYear(), dDisplay.getMonth(), dDisplay.getDate(), slotHours[s], 0, 0, 0)
                var slotUtcMs = (main.timezoneType === 0)
                    ? wallSlot.getTime()
                    : (main.timezoneType === 1)
                        ? (wallSlot.getTime() - localOffsetFromUtcMs)
                        : (wallSlot.getTime() - localOffsetFromUtcMs - (offsetSec * 1000))
                if (slotUtcMs >= hideBeforeMs && temps[s] !== -999) {
                    bucket["temperature" + s] = Math.round(temps[s])
                    bucket["iconName" + s] = dIcon
                    bucket["hidden" + s] = false
                    if (srMs > 0 && ssMs > 0) {
                        bucket["partOfDay" + s] = computeIsDaytime(slotUtcMs, srMs, ssMs) ? 0 : 1
                    }
                }
            }
            bucketMap[key] = bucket
            dayBuckets.push(bucket)
        }

        // Overlay 3-hour forecast slots where available for higher accuracy.
        var forecastList = (forecast && Array.isArray(forecast.list)) ? forecast.list : []
        var bestDist = {}
        var fallbackSrMs = currentWeatherModel.sunRise ? currentWeatherModel.sunRise.getTime() : 0
        var fallbackSsMs = currentWeatherModel.sunSet ? currentWeatherModel.sunSet.getTime() : 0

        for (var j = 0; j < forecastList.length; j++) {
            var fItem = forecastList[j]
            if (!fItem || !fItem.main || fItem.dt === undefined) {
                continue
            }
            var fUtcMs = fItem.dt * 1000
            var fDisplay = UnitUtils.convertDate(new Date(fUtcMs), main.timezoneType, offsetSec)
            var fKey = dayKeyFromDate(fDisplay)
            var targetBucket = bucketMap[fKey]
            if (!targetBucket) {
                continue
            }
            var hour = fDisplay.getHours()
            var slotIdx = Math.floor(hour / 6)
            if (slotIdx < 0 || slotIdx > 3) {
                continue
            }
            var dist = Math.abs(hour - slotHours[slotIdx])
            var distKey = fKey + "_" + slotIdx
            if (bestDist[distKey] !== undefined && dist >= bestDist[distKey]) {
                continue
            }
            bestDist[distKey] = dist

            var fWeatherArr = Array.isArray(fItem.weather) ? fItem.weather : []
            var fIcon = (fWeatherArr.length > 0 && fWeatherArr[0].id !== undefined) ? String(fWeatherArr[0].id) : ""
            var isDaytime = (fItem.sys && (fItem.sys.pod === "d" || fItem.sys.pod === "n"))
                ? (fItem.sys.pod === "d")
                : computeIsDaytime(fUtcMs, fallbackSrMs, fallbackSsMs)

            targetBucket["temperature" + slotIdx] = Math.round(toFiniteNumber(fItem.main.temp, -999))
            targetBucket["iconName" + slotIdx] = fIcon
            targetBucket["hidden" + slotIdx] = false
            targetBucket["partOfDay" + slotIdx] = isDaytime ? 0 : 1
        }

        for (var k = 0; k < dayBuckets.length; k++) {
            var row = dayBuckets[k]
            if (!row.hidden0 || !row.hidden1 || !row.hidden2 || !row.hidden3) {
                nextDaysModel.append(row)
            }
        }
        dbgprint("nextDaysModel Count: " + nextDaysModel.count)
    }

    function buildMeteogramData(current, forecast) {
        dbgprint2("buildMeteogramData (OWM) " + currentPlace.identifier)
        meteogramModel.clear()

        var list = (forecast && Array.isArray(forecast.list)) ? forecast.list : []
        if (list.length === 0) {
            return
        }

        var limitMsDifference = 1000 * 60 * 60 * 54 // 2.25 days
        var firstFromMs = list[0].dt * 1000
        var sunriseMs = currentWeatherModel.sunRise ? currentWeatherModel.sunRise.getTime() : 0
        var sunsetMs = currentWeatherModel.sunSet ? currentWeatherModel.sunSet.getTime() : 0

        for (var i = 0; i < list.length; i++) {
            var item = list[i]
            if (!item || !item.main || item.dt === undefined) {
                continue
            }
            var fromMs = item.dt * 1000
            var toMs = (item.dt + 3 * 3600) * 1000
            var dateFrom = new Date(fromMs)
            var dateTo = new Date(toMs)
            var isDaytime = (item.sys && (item.sys.pod === "d" || item.sys.pod === "n"))
                ? (item.sys.pod === "d")
                : computeIsDaytime(fromMs, sunriseMs, sunsetMs)

            var prec = extractPrecipMm(item)
            var wind = item.wind || {}
            var weatherArr = Array.isArray(item.weather) ? item.weather : []
            var iconName = (weatherArr.length > 0 && weatherArr[0].id !== undefined) ? String(weatherArr[0].id) : ""

            meteogramModel.append({
                from: dateFrom,
                to: dateTo,
                isDaytime: isDaytime,
                temperature: toFiniteNumber(item.main.temp, 0),
                precipitationAvg: prec,
                precipitationLabel: "",
                windDirection: toFiniteNumber(wind.deg, 0),
                windSpeedMps: toFiniteNumber(wind.speed, 0),
                pressureHpa: toFiniteNumber(item.main.pressure, 0),
                iconName: iconName
            })

            if (toMs - firstFromMs > limitMsDifference) {
                break
            }
        }
        dbgprint('meteogramModel.count = ' + meteogramModel.count)
    }

    function composeNextDayTitle(date) {
        return Qt.locale().dayName(date.getDay(), Locale.ShortFormat) + ' ' + date.getDate() + '/' + (date.getMonth() + 1)
    }

    function getCreditLabel(placeIdentifier) {
        return i18n("Forecast data provided by OpenWeather")
    }

    function getCreditLink(placeIdentifier) {
        return 'https://openweathermap.org/city/' + placeIdentifier
    }

    function getTimeZoneName() {
        switch (timezoneType) {
        case 0:
            currentPlace.timezoneShortName = main.getLocalTimeZone()
            break
        case 1:
            currentPlace.timezoneShortName = i18n("UTC")
            break
        case 2:
            currentPlace.timezoneShortName = formatUtcOffsetName(parseInt(currentPlace.timezoneOffset, 10) || 0)
            break
        }
        dbgprint("timezoneName changed to: " + currentPlace.timezoneShortName)
    }
}
