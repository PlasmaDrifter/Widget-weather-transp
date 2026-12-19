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
import QtQuick 2.15
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import QtQuick.Controls
import org.kde.plasma.components 3.0 as PlasmaComponents
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami
import "../code/data-loader.js" as DataLoader
import "../code/config-utils.js" as ConfigUtils
import "../code/icons.js" as IconTools
import "../code/unit-utils.js" as UnitUtils
import "../code/timezoneData.js" as TZ

PlasmoidItem {
    id: main

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    /* Includes */
    WeatherCache {
        id: weatherCache
        cacheId: cacheData.plasmoidCacheId
    }
    Plasma5Support.DataSource {
        id: dataSource
        engine: "time"
        connectedSources: ["Local"]
        interval: 0
    }
    FontLoader {
        source: "../fonts/weathericons-regular-webfont-2.0.11.ttf"
    }
    Loader {
        id: providerLoader
        asynchronous: false
    }
    property string activeProviderId: ""
    property int activeRequestId: 0
    property var activeXhrs: []
    property bool loadingDataComplete: false

    /* GUI layout stuff */
    property Component fr: FullRepresentation { }
    property Component cr: CompactRepresentation { }
    property Component frInTray: FullRepresentationInTray { }
    property Component crInTray: CompactRepresentationInTray { }

    compactRepresentation: inTray ? crInTray : cr
    fullRepresentation: inTray ? frInTray : fr

    // switchWidth: inTray ? 256 : undefined
    // switchHeight: inTray ? 128 : undefined

    preferredRepresentation: inTray ? undefined : onDesktop ? (desktopMode === 1 ? fullRepresentation : compactRepresentation) : compactRepresentation

    property bool vertical: (plasmoid.formFactor === PlasmaCore.Types.Vertical)
    property bool onDesktop: (plasmoid.location === PlasmaCore.Types.Desktop || plasmoid.location === PlasmaCore.Types.Floating)


    toolTipTextFormat: Text.RichText

    // User Preferences
    property int mgAxisFontSize: plasmoid.configuration.mgAxisFontSize
    property int mgPressureFontSize: plasmoid.configuration.mgPressureFontSize
    property int mgHoursFontSize: plasmoid.configuration.mgHoursFontSize
    property int mgTrailingZeroesFontSize: plasmoid.configuration.mgTrailingZeroesFontSize
    // property int tempLabelPosition: plasmoid.configuration.tempLabelPosition
    // property int pressureLabelPosition: plasmoid.configuration.pressureLabelPosition

    property int hourSpanOm: plasmoid.configuration.hourSpanOm
    property int widgetWidth: plasmoid.configuration.widgetWidth
    property int widgetHeight: plasmoid.configuration.widgetHeight
    property int layoutType: plasmoid.configuration.layoutType
    property int widgetOrder: plasmoid.configuration.widgetOrder
    property int desktopMode: plasmoid.configuration.desktopMode
    property int iconSizeMode: plasmoid.configuration.iconSizeMode
    property int textSizeMode: plasmoid.configuration.textSizeMode
    property bool debugLogging: plasmoid.configuration.debugLogging
    property int inTrayActiveTimeoutSec: plasmoid.configuration.inTrayActiveTimeoutSec
    property string widgetFontName: (plasmoid.configuration.widgetFontName === "") ? Kirigami.Theme.defaultFont.family : plasmoid.configuration.widgetFontName
    property int widgetFontSize: plasmoid.configuration.widgetFontSize
    property int temperatureType: plasmoid.configuration.temperatureType
    property int timezoneType: plasmoid.configuration.timezoneType
    property int pressureType: plasmoid.configuration.pressureType
    property int windSpeedType: plasmoid.configuration.windSpeedType
    property int precType: plasmoid.configuration.precType
    property bool twelveHourClockEnabled: Qt.locale().timeFormat(Locale.ShortFormat).toString().indexOf('AP') > -1
    property bool env_QML_XHR_ALLOW_FILE_READ: plasmoid.configuration.qml_XHR_ALLOW_FILE_READ
    property bool inTray: (plasmoid.containment.containmentType === 129) && ((plasmoid.formFactor === 2) || (plasmoid.formFactor === 3))
    readonly property string placesStr: plasmoid.configuration.places

    // Cache, Last Load Time, Widget Status
    property string fullRepresentationAlias
    property string iconNameStr
    property string temperatureStr
    property bool meteogramModelChanged: false
    property int nextDaysCount

    property var loadingData: ({
                                   loadingDatainProgress: false,            // Download Attempt in progress Flag.
                                   loadingDataTimeoutMs: 15000,             // Download Timeout in ms.
                                   loadingXhrs: [],                         // Array of Download Attempt Objects
                                   loadingError: false,                     // Whether the last Download Attempt was successful
                                   lastloadingStartTime: 0,                 // Time download last attempted.
                                   lastloadingSuccessTime: 0,               // Time download last successful.
                                   failedAttemptCount: 0
                               })
    property string lastReloadedText: "⬇ " + i18n("%1 ago", "?? min")

    property var cacheData: ({
                                 plasmoidCacheId: plasmoid.id,
                                 cacheVersion: 2,
                                 cacheKey: "",
                                 cacheMap: ({}),
                                 alreadyLoadedFromCache: false
                             })

    // Current Place Data
    property var currentPlace: ({
                                    alias: "",
                                    identifier: "",
                                    provider: "",
                                    providerId:"",
                                    timezoneID: 0,
                                    timezoneShortName: "",
                                    timezoneOffset: 0,
                                    creditLink: "",
                                    creditLabel: "",
                                    cacheID: "",
                                    nextReload: 0
                                })

    property int placesCount

    readonly property int reloadIntervalMs: Math.max(60000, (plasmoid.configuration.reloadIntervalMin || 30) * 60000)

    property var timerData: ({
                                 reloadIntervalMin: Math.max(1, plasmoid.configuration.reloadIntervalMin || 30),
                                 reloadIntervalMs: reloadIntervalMs,
                                 nextReload: 0
                             })

    onReloadIntervalMsChanged: {
        timerData.reloadIntervalMin = Math.max(1, plasmoid.configuration.reloadIntervalMin || 30)
        timerData.reloadIntervalMs = reloadIntervalMs
        if (!loadingData.loadingDatainProgress && loadingData.lastloadingSuccessTime > 0) {
            var next = loadingData.lastloadingSuccessTime + reloadIntervalMs
            currentPlace.nextReload = next
            loadingData.nextReload = next
            scheduleNextReload(next - dateNow())
        }
    }



    property bool useOnlineWeatherData: true


    /* Data Models */
    property var currentWeatherModel
    ListModel {
        id: nextDaysModel
    }
    ListModel {
        id: meteogramModel
    }



    onLoadingDataCompleteChanged: {
        dbgprint2("loadingDataComplete:" + loadingDataComplete)
    }

    onEnv_QML_XHR_ALLOW_FILE_READChanged: {
        plasmoid.configuration.qml_XHR_ALLOW_FILE_READ = env_QML_XHR_ALLOW_FILE_READ
        dbgprint("QML_XHR_ALLOW_FILE_READ Enabled: " + env_QML_XHR_ALLOW_FILE_READ)
    }

    onPlacesStrChanged: {
        let places = ConfigUtils.getPlacesArray()
        if (places.length === 0) return
        let placesCount = places.length - 1
        let i = Math.min(Math.max(0, plasmoid.configuration.placeIndex), placesCount)
        let targetTzId = (places[i].timezoneID === undefined) ? -1 : parseInt(places[i].timezoneID, 10)
        if (currentPlace.alias !== places[i].placeAlias
                || currentPlace.identifier !== places[i].placeIdentifier
                || currentPlace.providerId !== places[i].providerId
                || currentPlace.timezoneID !== targetTzId) {
            setNextPlace(true)
        }
    }

    function dbgprint(msg) {
        if (!debugLogging) {
            return
        }

        print("[kate weatherWidget] " + msg)
    }
    function dbgprint2(msg) {
        if (!debugLogging) {
            return
        }
        console.log("\n\n")
        console.log("*".repeat(msg.length + 4))
        console.log("* " + msg +" *")
        console.log("*".repeat(msg.length + 4))
    }

    function getLocalTimeZone() {
        var local = dataSource.data && dataSource.data["Local"]
        return (local && local["Timezone Abbreviation"]) ? local["Timezone Abbreviation"] : "Local"
    }
    function getLocalOffsetSec() {
        var local = dataSource.data && dataSource.data["Local"]
        if (local && local["Offset"] !== undefined && !isNaN(parseInt(local["Offset"], 10))) {
            return parseInt(local["Offset"], 10)
        }
        return -new Date().getTimezoneOffset() * 60
    }
    function formatClockTime(dateObj) {
        if (!(dateObj instanceof Date) || isNaN(dateObj.getTime())) {
            return "00:00"
        }
        var h = dateObj.getHours()
        var m = dateObj.getMinutes()
        var mm = m < 10 ? ("0" + m) : String(m)
        if (twelveHourClockEnabled) {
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
    function formatUtcOffsetLabel(offsetSec) {
        if (offsetSec === getLocalOffsetSec()) {
            return getLocalTimeZone()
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
    function refreshSunTimesForTimezone() {
        if (!currentWeatherModel) {
            return
        }
        var offset = (timezoneType === 0) ? getLocalOffsetSec() : (timezoneType === 1 ? 0 : (parseInt(currentPlace.timezoneOffset, 10) || 0))
        if (currentWeatherModel.sunRise instanceof Date && !isNaN(currentWeatherModel.sunRise.getTime())) {
            currentWeatherModel.sunRiseTime = formatClockTime(UnitUtils.convertDate(currentWeatherModel.sunRise, timezoneType, offset))
        }
        if (currentWeatherModel.sunSet instanceof Date && !isNaN(currentWeatherModel.sunSet.getTime())) {
            currentWeatherModel.sunSetTime = formatClockTime(UnitUtils.convertDate(currentWeatherModel.sunSet, timezoneType, offset))
        }
        if (currentPlace.providerId === "owm") {
            if (timezoneType === 0) {
                currentPlace.timezoneShortName = getLocalTimeZone()
            } else if (timezoneType === 1) {
                currentPlace.timezoneShortName = i18n("UTC")
            } else if (timezoneType === 2) {
                currentPlace.timezoneShortName = formatUtcOffsetLabel(parseInt(currentPlace.timezoneOffset, 10) || 0)
            }
        }
    }
    function dateNow() {
        return Date.now()
    }
    function scheduleNextReload(delayMs) {
        var clamped = Math.max(1000, Math.min(2147483647, Math.round(delayMs)))
        reloadTimer.stop()
        reloadTimer.interval = clamped
        reloadTimer.start()
        dbgprint("Scheduled next reload in " + Math.round(clamped / 1000) + "s")
    }
    function abortActiveRequests() {
        activeRequestId++
        var xhrs = activeXhrs || []
        activeXhrs = []
        loadingData.loadingXhrs = []
        for (var i = 0; i < xhrs.length; i++) {
            try {
                if (xhrs[i] && typeof xhrs[i].abort === 'function') {
                    xhrs[i].abort()
                }
            } catch (e) {
            }
        }
        if (providerLoader.item && typeof providerLoader.item.abortRequests === 'function') {
            providerLoader.item.abortRequests()
        }
    }

    function setCurrentProviderAccordingId(providerId) {
        currentPlace.providerId = providerId
        var url = ""
        if (providerId === "owm") {
            dbgprint("setting provider OpenWeatherMap")
            url = Qt.resolvedUrl("providers/OpenWeatherMap.qml")
        } else if (providerId === "metno") {
            dbgprint("setting provider metno")
            url = Qt.resolvedUrl("providers/MetNo.qml")
        } else if (providerId === "om") {
            dbgprint("setting provider OpenMeteo")
            url = Qt.resolvedUrl("providers/OpenMeteo.qml")
        }
        if (url !== "" && (activeProviderId !== providerId || !providerLoader.item)) {
            activeProviderId = providerId
            providerLoader.setSource(url)
        }
        return providerLoader.item
    }
    function emptyWeatherModel() {
        return {
            temperature: -9999,
            iconName: 0,
            windDirection: 0,
            windSpeedMps: 0,
            pressureHpa: 0,
            humidity: 0,
            cloudiness: 0,
            sunRise: new Date("2000-01-01T00:00:00Z"),
            sunSet: new Date("2000-01-01T00:00:00Z"),
            sunRiseTime: "0:00",
            sunSetTime: "0:00",
            isDay: false,
            nearFutureWeather: {
                iconName: null,
                temperature: null
            }
        }
    }
    function setNextPlace(initial, direction) {
        if (direction === undefined) {
            direction = "+"
        }
        abortActiveRequests()
        fetchTimeoutTimer.stop()
        reloadTimer.stop()
        loadingData.loadingDatainProgress = false
        loadingData.failedAttemptCount = 0
        loadingData.lastloadingSuccessTime = 0

        currentWeatherModel = emptyWeatherModel()
        nextDaysModel.clear()
        meteogramModel.clear()

        var places = ConfigUtils.getPlacesArray()
        placesCount = places.length
        if (placesCount === 0) {
            loadingDataComplete = true
            return
        }
        var placeIndex = plasmoid.configuration.placeIndex
        dbgprint("places count=" + placesCount + ", placeIndex=" + plasmoid.configuration.placeIndex)
        if (!initial) {
            (direction === "+") ? placeIndex++ : placeIndex--
        }
        if (placeIndex > places.length - 1) {
            placeIndex = 0
        }
        if (placeIndex < 0) {
            placeIndex = places.length - 1
        }
        plasmoid.configuration.placeIndex = placeIndex
        dbgprint("placeIndex now: " + plasmoid.configuration.placeIndex)
        var placeObject = places[placeIndex]

        currentPlace.identifier = placeObject.placeIdentifier
        currentPlace.alias = placeObject.placeAlias
        currentPlace.providerId = placeObject.providerId
        currentPlace.nextReload = 0
        currentPlace.provider = setCurrentProviderAccordingId(placeObject.providerId)

        if (placeObject.timezoneID === undefined || isNaN(parseInt(placeObject.timezoneID, 10))) {
            currentPlace.timezoneID = -1
        } else {
            currentPlace.timezoneID = parseInt(placeObject.timezoneID, 10)
        }

        let tzData = (currentPlace.timezoneID >= 0 && TZ.TZData) ? TZ.TZData[currentPlace.timezoneID] : null
        currentPlace.timezoneShortName = getLocalTimeZone()
        if ((currentPlace.providerId === "metno" || currentPlace.providerId === "om") && tzData) {
            if (tzData.DSTData && TZ.isDST(tzData.DSTData)) {
                currentPlace.timezoneShortName = tzData.DSTName
                currentPlace.timezoneOffset = parseInt(tzData.DSTOffset, 10)
            } else {
                currentPlace.timezoneShortName = tzData.TZName
                currentPlace.timezoneOffset = parseInt(tzData.Offset, 10)
            }
        }

        fullRepresentationAlias = currentPlace.alias

        cacheData.cacheKey = DataLoader.generateCacheKey(currentPlace.identifier)
        currentPlace.cacheID = cacheData.cacheKey
        dbgprint("cacheKey for " + currentPlace.identifier + " is: " + currentPlace.cacheID)
        cacheData.alreadyLoadedFromCache = false

        var ok = loadFromCache(false)
        dbgprint("CACHE " + ok)
        var now = dateNow()
        if (!ok || !currentPlace.nextReload || now >= currentPlace.nextReload) {
            loadDataFromInternet()
        } else {
            scheduleNextReload(currentPlace.nextReload - now)
        }
    }
    function loadDataFromInternet() {
        dbgprint2("loadDataFromInternet")

        if (!currentPlace.identifier || currentPlace.identifier === "") {
            dbgprint("no place identifier configured")
            return
        }
        if (loadingData.loadingDatainProgress) {
            dbgprint("still loading")
            return
        }
        var provider = setCurrentProviderAccordingId(currentPlace.providerId)
        if (!provider) {
            dbgprint("no provider available for id: " + currentPlace.providerId)
            loadingDataComplete = true
            return
        }
        currentPlace.provider = provider
        var reqId = ++activeRequestId
        reloadTimer.stop()
        loadingDataComplete = false
        loadingData.loadingDatainProgress = true
        loadingData.lastloadingStartTime = dateNow()
        loadingData.nextReload = -1
        currentPlace.creditLink = provider.getCreditLink(currentPlace.identifier)
        currentPlace.creditLabel = provider.getCreditLabel(currentPlace.identifier)

        fetchTimeoutTimer.interval = loadingData.loadingDataTimeoutMs
        fetchTimeoutTimer.restart()

        var xhrs = provider.loadDataFromInternet(
                    function() {
                        if (reqId === main.activeRequestId) {
                            main.dataLoadedFromInternet()
                        }
                    },
                    function() {
                        if (reqId === main.activeRequestId) {
                            main.reloadDataFailureCallback()
                        }
                    },
                    { placeIdentifier: currentPlace.identifier, timezoneID: currentPlace.timezoneID })
        activeXhrs = Array.isArray(xhrs) ? xhrs : []
        loadingData.loadingXhrs = activeXhrs
    }
    function dataLoadedFromInternet() {
        dbgprint2("dataLoadedFromInternet")
        dbgprint("Data Loaded From Internet successfully")

        fetchTimeoutTimer.stop()
        activeXhrs = []
        loadingData.loadingXhrs = []
        var now = dateNow()
        loadingDataComplete = true
        loadingData.loadingError = false
        loadingData.lastloadingSuccessTime = now
        loadingData.loadingDatainProgress = false
        loadingData.nextReload = now + reloadIntervalMs
        loadingData.failedAttemptCount = 0
        currentPlace.nextReload = loadingData.nextReload
        dbgprint(now + " + " + reloadIntervalMs + " = " + loadingData.nextReload)

        nextDaysCount = nextDaysModel.count

        updateLastReloadedText()
        updateCompactItem()
        refreshTooltipSubText()
        dbgprint("meteogramModelChanged:" + meteogramModelChanged)
        meteogramModelChanged = !meteogramModelChanged
        dbgprint("meteogramModelChanged:" + meteogramModelChanged)

        saveToCache()
        scheduleNextReload(reloadIntervalMs)
    }
    function reloadDataFailureCallback() {
        dbgprint("Failed to Load Data successfully")
        fetchTimeoutTimer.stop()
        abortActiveRequests()
        loadingData.loadingDatainProgress = false
        loadingData.loadingError = true
        loadingData.failedAttemptCount++
        let retryMs = Math.min(loadingData.failedAttemptCount, 30) * 30 * 1000
        dbgprint("Error getting weather data. Retrying in " + (retryMs / 1000) + "s...")
        loadingData.nextReload = dateNow() + retryMs
        currentPlace.nextReload = loadingData.nextReload
        if (!cacheData.alreadyLoadedFromCache) {
            loadFromCache(true)
        }
        loadingDataComplete = true
        scheduleNextReload(retryMs)
    }
    function updateLastReloadedText() {
        dbgprint("updateLastReloadedText: " + loadingData.lastloadingSuccessTime)
        if (loadingData.lastloadingSuccessTime > 0) {
            lastReloadedText = '⬇ ' + DataLoader.getLastReloadedTimeText(dateNow() - loadingData.lastloadingSuccessTime)
        }
        plasmoid.status = DataLoader.getPlasmoidStatus(loadingData.lastloadingSuccessTime, inTrayActiveTimeoutSec)
        dbgprint(plasmoid.status)
    }
    function updateCompactItem(){
        dbgprint2("updateCompactItem")
        if (debugLogging) {
            dbgprint(JSON.stringify(currentWeatherModel))
        }
        let icon = currentWeatherModel.iconName
        iconNameStr = (icon > 0) ? IconTools.getIconCode(icon, currentPlace.providerId, currentWeatherModel.isDay) : '\uf07b'
        var temp = Number(currentWeatherModel.temperature)
        temperatureStr = (currentWeatherModel.temperature !== -9999 && !isNaN(temp)) ? UnitUtils.getTemperatureNumberExt(temp, temperatureType) : '--'
    }

    function refreshTooltipSubText() {
        // dbgprint(JSON.stringify(currentWeatherModel))
        dbgprint2("refreshTooltipSubText")
        if (currentWeatherModel === undefined || !currentWeatherModel.nearFutureWeather || currentWeatherModel.nearFutureWeather.iconName === null || currentWeatherModel.temperature === -9999) {
            dbgprint("model not yet ready")
            return
        }
        // for(const [key,value] of Object.entries(currentPlace)) { console.log(`  ${key}: ${value}`) }
        // for(const [key,value] of Object.entries(currentWeatherModel)) { console.log(`  ${key}: ${value}`) }

        var nearFutureWeather = currentWeatherModel.nearFutureWeather
        var futureWeatherIcon = IconTools.getIconCode(nearFutureWeather.iconName, currentPlace.providerId, (currentWeatherModel.isDay ? 1 : 0))
        var windDirNum = Number(currentWeatherModel.windDirection)
        var wind1 = isNaN(windDirNum) ? 0 : Math.round(windDirNum)
        var windDirectionIcon = IconTools.getWindDirectionIconCode(wind1)
        var subText = ""
        subText += "<br /><br /><font size=\"4\" style=\"font-family: weathericons;\">" + windDirectionIcon + "</font><font size=\"4\"> " + wind1 + "\u00B0 &nbsp; @ " + UnitUtils.getWindSpeedText(currentWeatherModel.windSpeedMps, windSpeedType) + "</font>"
        subText += "<br /><font size=\"4\">" + UnitUtils.getPressureText(currentWeatherModel.pressureHpa, pressureType) + "</font>"
        subText += "<br /><table>"
        if ((currentWeatherModel.humidity !== undefined) && (currentWeatherModel.cloudiness !== undefined)) {
            subText += "<tr>"
            subText += "<td><font size=\"4\"><font style=\"font-family: weathericons\">\uf07a</font>&nbsp;" + currentWeatherModel.humidity + "%</font></td>"
            subText += "<td><font size=\"4\"><font style=\"font-family: weathericons\">\uf013</font>&nbsp;" + currentWeatherModel.cloudiness + "%</font></td>"
            subText += "</tr>"
            subText += "<tr><td>&nbsp;</td><td></td></tr>"
        }
        subText += "<tr>"
        let tzName = "GMT"
        if (timezoneType === 0) { tzName = getLocalTimeZone() }
        if (timezoneType === 1) { tzName = "GMT" }
        if (timezoneType === 2) { tzName = currentPlace.timezoneShortName }
        subText += "<td><font size=\"4\"><font style=\"font-family: weathericons\">\uf051</font>&nbsp;" + currentWeatherModel.sunRiseTime + " " + tzName + "&nbsp;&nbsp;&nbsp;</font></td>"
        subText += "</tr>"
        subText += "<tr>"
        subText += "<td><font size=\"4\"><font style=\"font-family: weathericons\">\uf052</font>&nbsp;" + currentWeatherModel.sunSetTime + " " + tzName + "</font></td>"
        subText += "</tr>"
        subText += "</table>"

        subText += "<br /><br />"
        subText += "<font size=\"3\">" + i18n("near future") + ":" + "</font>"
        subText += "<b>"
        var nfTemp = Number(nearFutureWeather.temperature)
        var nfTempStr = (nearFutureWeather.temperature !== null && !isNaN(nfTemp)) ? UnitUtils.getTemperatureNumber(nfTemp, temperatureType) : "--"
        subText += "<font size=\"6\">&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;" + nfTempStr + "°"
        subText += "&nbsp;&nbsp;<font style=\"font-family: weathericons\">" + futureWeatherIcon + "</font></font>"
        subText += "</b>"
        toolTipMainText = currentPlace.alias
        toolTipSubText = lastReloadedText + subText
    }

    Component.onCompleted: {
        dbgprint2("MAIN.QML")
        dbgprint((currentPlace))

        if (plasmoid.configuration.firstRun) {
            let URL =  Qt.resolvedUrl("../code/db/GI.csv")   // DEBUGGING ONLY
            var xhr = new XMLHttpRequest()
            xhr.timeout = loadingData.loadingDataTimeoutMs;
            dbgprint('Test local file opening - url: ' + URL)
            xhr.onload = (event) => {
                dbgprint("env_QML_XHR_ALLOW_FILE_READ = 1. Using Builtin Location databases...")
                env_QML_XHR_ALLOW_FILE_READ = true
            }
            xhr.open('GET', URL)
            xhr.setRequestHeader("User-Agent", "Mozilla/5.0 (X11; Linux x86_64) Gecko/20100101 ")
            xhr.send()

            switch (Qt.locale().measurementSystem) {
            case (Locale.MetricSystem):
                plasmoid.configuration.temperatureType = 0
                plasmoid.configuration.pressureType = 0
                plasmoid.configuration.windSpeedType = 2
                break;
            case (Locale.ImperialUSSystem):
                plasmoid.configuration.temperatureType = 1
                plasmoid.configuration.pressureType = 1
                plasmoid.configuration.windSpeedType = 1
                break;
            case (Locale.ImperialUKSystem):
                plasmoid.configuration.temperatureType = 0
                plasmoid.configuration.pressureType = 0
                plasmoid.configuration.windSpeedType = 1
                break;
            }
            plasmoid.configuration.firstRun = false
        }
        timerData.reloadIntervalMin = Math.max(1, plasmoid.configuration.reloadIntervalMin || 30)
        timerData.reloadIntervalMs = reloadIntervalMs

        dbgprint("plasmoid.formFactor:" + plasmoid.formFactor)
        dbgprint("plasmoid.location:" + plasmoid.location)
        dbgprint("plasmoid.configuration.layoutType:" + plasmoid.configuration.layoutType)
        dbgprint("plasmoid.containment.containmentType:" + plasmoid.containment.containmentType)
        if (inTray) {
            dbgprint("IN TRAY!")
        }

        dbgprint2(" Load Cache")
        var cacheContent = weatherCache.readCache()

        dbgprint("readCache result length: " + cacheContent.length)

        // fill cache
        if (cacheContent) {
            try {
                cacheData.cacheMap = JSON.parse(cacheContent)
                if (debugLogging) {
                    dbgprint("cacheMap initialized - keys:")
                    for (var key in cacheData.cacheMap) {
                        dbgprint("  " + key + ", data: " + cacheData.cacheMap[key])
                    }
                }
            } catch (error) {
                dbgprint("error parsing cacheContent")
            }
        }
        cacheData.cacheMap = cacheData.cacheMap || {}

        dbgprint2("get Default Place")
        setNextPlace(true)

    }

    onTimezoneTypeChanged: {
        if (currentPlace.identifier !== "") {
            dbgprint2('timezoneType changed')
            refreshSunTimesForTimezone()
            meteogramModelChanged = !meteogramModelChanged
            refreshTooltipSubText()
        }
    }

    function loadFromCache(preserveNextReload) {
        dbgprint2("loadFromCache")
        dbgprint('loading from cache, config key: ' + cacheData.cacheKey)

        if (cacheData.alreadyLoadedFromCache) {
            dbgprint('already loaded from cache')
            return true
        }
        if (!cacheData.cacheMap || !cacheData.cacheMap[cacheData.cacheKey]) {
            dbgprint('cache not available')
            return false
        }

        var entry = cacheData.cacheMap[cacheData.cacheKey]
        if (!entry || entry.v !== cacheData.cacheVersion) {
            dbgprint('cache entry version mismatch -> invalidating')
            return false
        }

        try {
            var savedNextReload = currentPlace.nextReload
            var parsedPlace = JSON.parse(entry[1])
            var parsedWeather = entry[2]
            var parsedMeteogram = JSON.parse(entry[3])
            var parsedNextDays = JSON.parse(entry[4])

            currentPlace = parsedPlace
            currentPlace.provider = setCurrentProviderAccordingId(currentPlace.providerId)
            if (preserveNextReload) {
                currentPlace.nextReload = savedNextReload
            }

            currentWeatherModel = parsedWeather
            if (currentWeatherModel) {
                if (typeof currentWeatherModel.sunRise === "string") {
                    currentWeatherModel.sunRise = new Date(Date.parse(currentWeatherModel.sunRise))
                }
                if (typeof currentWeatherModel.sunSet === "string") {
                    currentWeatherModel.sunSet = new Date(Date.parse(currentWeatherModel.sunSet))
                }
                if (typeof currentWeatherModel.updated === "string") {
                    currentWeatherModel.updated = new Date(Date.parse(currentWeatherModel.updated))
                }
            }
            refreshSunTimesForTimezone()

            meteogramModel.clear()
            for (var i = 0; i < parsedMeteogram.length; ++i) {
                parsedMeteogram[i]['from'] = new Date(Date.parse(parsedMeteogram[i]['from']))
                parsedMeteogram[i]['to'] = new Date(Date.parse(parsedMeteogram[i]['to']))
                meteogramModel.append(parsedMeteogram[i])
            }

            nextDaysModel.clear()
            for (var j = 0; j < parsedNextDays.length; ++j) {
                nextDaysModel.append(parsedNextDays[j])
            }
            dbgprint(parsedNextDays.length)
            nextDaysCount = nextDaysModel.count
            loadingData.lastloadingSuccessTime = Number(entry.lastSuccess) || 0
            if (!preserveNextReload && !currentPlace.nextReload) {
                currentPlace.nextReload = (loadingData.lastloadingSuccessTime > 0) ? (loadingData.lastloadingSuccessTime + reloadIntervalMs) : 0
            }
            cacheData.alreadyLoadedFromCache = true
            loadingDataComplete = true

            updateLastReloadedText()
            updateCompactItem()
            refreshTooltipSubText()
            dbgprint("meteogramModelChanged:" + meteogramModelChanged)
            meteogramModelChanged = !meteogramModelChanged
            dbgprint("meteogramModelChanged:" + meteogramModelChanged)
            return true
        } catch (e) {
            dbgprint("failed to load cache entry: " + e)
            return false
        }
    }
    function saveToCache() {
        dbgprint2("saveCache")
        dbgprint(currentPlace.alias)
        let cacheID = currentPlace.cacheID

        var meteogramModelData = []
        for (var i = 0; i < meteogramModel.count; ++i) {
            meteogramModelData.push(meteogramModel.get(i))
        }

        var nextDayModelData = []
        for (i = 0; i < nextDaysModel.count; ++i) {
            nextDayModelData.push(nextDaysModel.get(i))
        }

        var placeSnapshot = Object.assign({}, currentPlace)
        placeSnapshot.provider = ""

        // Prune deleted places from cacheMap before persisting.
        var places = ConfigUtils.getPlacesArray()
        var validKeys = {}
        for (var p = 0; p < places.length; p++) {
            if (places[p] && places[p].placeIdentifier !== undefined) {
                validKeys[DataLoader.generateCacheKey(places[p].placeIdentifier)] = true
            }
        }
        validKeys[cacheID] = true
        for (var existingKey in cacheData.cacheMap) {
            if (cacheData.cacheMap.hasOwnProperty(existingKey) && !validKeys[existingKey]) {
                delete cacheData.cacheMap[existingKey]
            }
        }

        let contentToCache = {
            v: cacheData.cacheVersion,
            lastSuccess: loadingData.lastloadingSuccessTime,
            1: JSON.stringify(placeSnapshot),
            2: currentWeatherModel,
            3: JSON.stringify(meteogramModelData),
            4: JSON.stringify(nextDayModelData)
        }
        cacheData.cacheMap[cacheID] = contentToCache
        weatherCache.writeCache(JSON.stringify(cacheData.cacheMap))
    }

    Timer {
        id: reloadTimer
        interval: 60000
        running: false
        repeat: false
        onTriggered: {
            if (!loadingData.loadingDatainProgress) {
                loadDataFromInternet()
            }
        }
    }

    Timer {
        id: fetchTimeoutTimer
        interval: loadingData.loadingDataTimeoutMs
        running: false
        repeat: false
        onTriggered: {
            if (!loadingData.loadingDatainProgress) {
                return
            }
            var now = dateNow()
            abortActiveRequests()
            loadingData.loadingDatainProgress = false
            loadingData.loadingError = true
            loadingData.failedAttemptCount++
            let retryMs = Math.min(loadingData.failedAttemptCount, 30) * 30 * 1000
            console.log("Timed out downloading weather data - aborting attempt. Retrying in " + (retryMs / 1000) + " seconds.")
            loadingData.nextReload = now + retryMs
            currentPlace.nextReload = loadingData.nextReload
            if (!cacheData.alreadyLoadedFromCache) {
                loadFromCache(true)
            }
            loadingDataComplete = true
            scheduleNextReload(retryMs)
        }
    }


}
