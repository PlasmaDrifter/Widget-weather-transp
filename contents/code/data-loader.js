
function _log(msg) {
    if (typeof dbgprint === 'function') {
        dbgprint(msg)
    }
}

function _log2(msg) {
    if (typeof dbgprint2 === 'function') {
        dbgprint2(msg)
    }
}

function getLastReloadedTimeText(lastReloaded) {
    var mins = lastReloaded / 60000
    if (mins <= 180) {
        return i18n("%1 min ago", Math.round(mins))
    }

    var hours = mins / 60
    if (hours <= 48) {
        return i18n("%1 hrs ago", Math.round(hours))
    }

    var days = hours / 24
    if (days <= 14) {
        return i18n("%1 days ago", Math.round(days))
    }

    return i18n("long ago")
}

function getReloadedAgoMs(lastReloaded) {
    if (!lastReloaded) {
        return Date.now()
    }
    return Date.now() - lastReloaded
}

function getPlasmoidStatus(lastReloaded, inTrayActiveTimeoutSec) {
    _log2("getPlasmoidStatus")
    _log("lastReloaded=" + lastReloaded)
    _log("inTrayActiveTimeoutSec=" + inTrayActiveTimeoutSec)
    var reloadedAgoMs = getReloadedAgoMs(lastReloaded)
    _log("reloadedAgoMs=" + reloadedAgoMs)
    if (reloadedAgoMs < inTrayActiveTimeoutSec * 1000) {
        return PlasmaCore.Types.ActiveStatus
    } else {
        return PlasmaCore.Types.PassiveStatus
    }
}

function generateCacheKey(placeIdentifier) {
    return 'cache_' + Qt.md5(placeIdentifier)
}

function fetchJsonFromInternet(getUrl, successCallback, failureCallback, timeoutMs) {
    _log2("fetchJsonFromInternet")
    var xhr = new XMLHttpRequest()
    var settled = false

    function failOnce() {
        if (settled) {
            return
        }
        settled = true
        if (typeof failureCallback === 'function') {
            failureCallback()
        }
    }

    xhr.timeout = (timeoutMs !== undefined && timeoutMs > 0)
        ? timeoutMs
        : ((typeof loadingData !== 'undefined' && loadingData && loadingData.loadingDataTimeoutMs) ? loadingData.loadingDataTimeoutMs : 15000)

    xhr.ontimeout = () => {
        _log('ERROR - timeout: ' + xhr.status)
        failOnce()
    }

    xhr.onerror = () => {
        _log('ERROR - status: ' + xhr.status)
        _log('ERROR - responseText: ' + xhr.responseText)
        failOnce()
    }

    xhr.onload = () => {
        if (settled) {
            return
        }
        _log('status: ' + xhr.status)
        if (xhr.status !== 200) {
            _log('ERROR - HTTP status: ' + xhr.status)
            failOnce()
            return
        }

        var jsonString = xhr.responseText
        if (!isJsonString(jsonString)) {
            _log('incoming jsonString is not valid: ' + jsonString)
            failOnce()
            return
        }
        _log('incoming text seems to be valid')
        settled = true
        if (typeof successCallback === 'function') {
            successCallback(jsonString)
        }
    }

    _log('GET url opening: ' + getUrl)
    xhr.open('GET', getUrl)
    xhr.setRequestHeader("User-Agent", "Mozilla/5.0 (X11; Linux x86_64) Gecko/20100101 ")
    _log('GET url sending: ' + getUrl)
    xhr.send()
    _log('GET called for url: ' + getUrl)
    return xhr
}

function isJsonString(str) {
    try {
        JSON.parse(str)
    } catch (e) {
        return false
    }
    return true
}
