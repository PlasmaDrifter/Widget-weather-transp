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
import QtQuick.Window
import QtQml.Models
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import QtQuick.Controls
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import "../code/unit-utils.js" as UnitUtils
import "../code/icons.js" as IconTools

Item {
    id: meteogramRoot
    visible: true
    width: imageWidth
    height: imageHeight + labelHeight // Day Label + Time Label

    readonly property bool canDraw: visible && (Window.window ? Window.window.visible : main.expanded)
    property bool dirty: false

    onCanDrawChanged: {
        if (canDraw && dirty) {
            dirty = false
            rebuildMeteogramLocally()
        }
    }

    Component.onCompleted: {
        if (meteogramModel.count > 0) {
            rebuildMeteogramLocally()
        }
    }

    property int widgetWidth: main.widgetWidth
    property int widgetHeight: main.widgetHeight
    property int hourSpanOm: main.hourSpanOm
    property int imageWidth: widgetWidth - (labelWidth * 2) // 800 950
    property int imageHeight: widgetHeight  - (labelHeight * 1.75) - cloudarea - windarea
    property int labelWidth: textMetrics.width
    property int labelHeight: textMetrics.height

    property int mgAxisFontSize: main.mgAxisFontSize
    property int mgPressureFontSize: main.mgPressureFontSize
    property int mgHoursFontSize: main.mgHoursFontSize
    property int mgTrailingZeroesFontSize: main.mgTrailingZeroesFontSize

    // property bool tempLabelVisible: plasmoid.configuration.tempLabelVisible
    // property bool pressureLabelVisible: plasmoid.configuration.pressureLabelVisible
    property int tempLabelPosition: plasmoid.configuration.tempLabelPosition
    property int pressureLabelPosition: plasmoid.configuration.pressureLabelPosition
    // property bool precLabelVisChoice: plasmoid.configuration.precLabelVisChoice

    property int cloudarea: 0
    property int windarea: 28

    property bool meteogramModelChanged: main.meteogramModelChanged

    property int temperatureYGridCount: 21   // Number of vertical grid Temperature elements
    property int temperatureStep: 1          // Degrees C per grid row (scales automatically for wide ranges)
    property double temperatureTopValue: 20  // Top row temperature in degrees C
    property double temperatureIncrementDegrees: 0 // Major Step offset (kept for compatibility)
    property double temperatureIncrementPixels: imageHeight / (temperatureYGridCount - 1)  // Major Step - How much each Temperature grid element rises by in Pixels

    property int pressureSizeY: 101     // Number of virtual grid Pressure Elements
    property int pressureMultiplier: Math.round((pressureSizeY - 1) / (temperatureYGridCount - 1)) // Major Step - How much each Pressure grid element rises by in HPa

    property int pressureOffsetY: -950 // Move Pressure Graph down by 950
    property double pressureMultiplierY: imageHeight / (pressureSizeY - 1)// Major Step - How much each Pressure grid element rises by in Pixels
    // property double topBottomCanvasMargin: (imageHeight / temperatureYGridCount) * 0.5

    property int dataArraySize: 2

    property bool textColorLight: ((Kirigami.Theme.textColor.r + Kirigami.Theme.textColor.g + Kirigami.Theme.textColor.b) / 3) > 0.5
    property color gridColor: textColorLight ? Qt.tint(Kirigami.Theme.textColor, '#80000000') : Qt.tint(Kirigami.Theme.textColor, '#80FFFFFF')
    property color gridColorHighlight: textColorLight ? Qt.tint(Kirigami.Theme.textColor, '#50000000') : Qt.tint(Kirigami.Theme.textColor, '#50FFFFFF')
    property color gridColorBrightHighlight: textColorLight ? Qt.tint(Kirigami.Theme.textColor, '#25000000') : Qt.tint(Kirigami.Theme.textColor, '#25FFFFFF')
    property color pressureColor: Kirigami.Theme.positiveTextColor
    property color temperatureWarmColor: Kirigami.Theme.negativeTextColor
    property color temperatureColdColor: Kirigami.Theme.activeTextColor
    property color rainColor: Kirigami.Theme.linkColor // textColorLight ? Qt.tint(Kirigami.Theme.linkColor, '#25FFFFFF') : Qt.tint(Kirigami.Theme.linkColor, '#50000000')


    property int precipitationFontPixelSize: 8
    property int precipitationHeightMultiplier: 15
    property int precipitationLabelMargin: 8
    // property bool precLabelVisible: counter > 0

    property double sampleWidth: imageWidth / Math.max(1, meteogramModel.count - 1)

    property var tempCurvePoints: []
    property var pressCurvePoints: []

    property int temperatureType: main.temperatureType
    property int timezoneType: main.timezoneType
    property int pressureType: main.pressureType
    property int windSpeedType: main.windSpeedType
    property int precType: main.precType

    function rebuildMeteogramLocally() {
        if (!canDraw) {
            dirty = true
            return
        }
        dirty = false
        if (meteogramModel.count === 0) {
            clearCanvas()
            return
        }
        processMeteogramData()
        buildMetogramData()
        buildCurves()
    }

    onMeteogramModelChangedChanged: {
        dbgprint2('METEOGRAM changed')
        rebuildMeteogramLocally()
    }

    onWidgetWidthChanged: {
        dbgprint2('WIDTH changed')
        if (meteogramModel.count > 0) buildCurves()
    }

    onWidgetHeightChanged: {
        dbgprint2('HEIGHT changed')
        if (meteogramModel.count > 0) buildCurves()
    }

    onHourSpanOmChanged: {
        dbgprint2('Hour Span changed')
        if (main.currentPlace.providerId === 'om' && main.currentPlace.identifier !== '') {
            loadingData.failedAttemptCount = 0
            main.loadDataFromInternet()
        }
    }

    onTemperatureTypeChanged: {
        dbgprint2('TemperatureType changed')
        // Axis labels bind reactively to temperatureType; no curve rebuild required.
    }

    onTimezoneTypeChanged: {
        dbgprint2('TimezoneType changed')
        rebuildMeteogramLocally()
    }

    onPressureTypeChanged: {
        dbgprint2('PressureType changed')
        // Pressure axis labels bind reactively to pressureType.
    }

    onPrecTypeChanged: {
        dbgprint2('PrecType changed')
        rebuildMeteogramLocally()
    }

    onWindSpeedTypeChanged: {
        dbgprint2('WindSpeedType changed')
        // Wind tooltips bind reactively to windSpeedType.
    }


    ListModel {
        id: verticalGridModel
    }
    ListModel {
        id: hourGridModel
    }

    TextMetrics {
        id: textMetrics
        font.family: Kirigami.Theme.defaultFont.family
        font.pixelSize: 11
        text: "999999"
    }

    Item {
        id: meteogram
        width: imageWidth + (labelWidth * 2)
        height: imageHeight + (labelHeight) + cloudarea + windarea
    }

    Rectangle {
        id: bufferArea
        width: imageWidth
        height: imageHeight + 54 //54
        anchors.top: meteogram.top
        anchors.left: meteogram.left
        anchors.leftMargin: labelWidth
        anchors.rightMargin: labelWidth
        anchors.topMargin: labelHeight  + cloudarea
        border.color:gridColor
        color: "transparent"
    }

    Rectangle {
        id: graphArea
        width: imageWidth
        height: imageHeight
        anchors.top: meteogram.top
        anchors.left: meteogram.left
        anchors.leftMargin: labelWidth
        anchors.rightMargin: labelWidth
        anchors.topMargin: labelHeight  + cloudarea + 27
        border.color:gridColor
        color: "transparent"
    }

    ListView {
        id: horizontalLines1
        model: verticalGridModel
        anchors.fill: graphArea
        interactive: false
        delegate: Item {
            height: graphArea.height / (temperatureYGridCount - 1)
            width: imageWidth
            visible:  num % 2 === 0

            Rectangle {
                id: gridLine
                width: parent.width
                height: 1
                color: gridColor
            }
            PlasmaComponents.Label {
                text: UnitUtils.getTemperatureNumberExt(temperatureTopValue - (num * temperatureStep), temperatureType)
                height: labelHeight
                width: labelWidth
                horizontalAlignment: Text.AlignRight
                anchors.left: gridLine.left
                anchors.top: gridLine.top
                anchors.leftMargin: -labelWidth - 6
                anchors.topMargin: -labelHeight / 2
                font.pixelSize: mgAxisFontSize
                font.pointSize: -1
            }
            PlasmaComponents.Label {
                text: String(UnitUtils.getPressureNumber((pressureSizeY - 1 - num * pressureMultiplier) -pressureOffsetY, pressureType))
                height: labelHeight
                width: labelWidth
                anchors.top: gridLine.top
                anchors.topMargin: -labelHeight / 2
                anchors.left: gridLine.right
                anchors.leftMargin: 6
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: mgAxisFontSize
                font.pointSize: -1
                color: pressureColor
            }
        }
    }

    PlasmaComponents.Label {
        text: UnitUtils.getPressureEnding(pressureType)
        height: labelHeight
        width: labelWidth
        horizontalAlignment: Text.AlignLeft //(UnitUtils.getPressureEnding(pressureType).length > 4) ? Text.AlignRight : Text.AlignLeft
        anchors.right: (graphArea.right)
        anchors.rightMargin: pressureType === 2 ? -labelWidth * 1.1 : -labelWidth * 1.15 //textMetrics.width
        visible: pressureLabelPosition === 2 ? false : true
        font.pixelSize: mgAxisFontSize
        font.pointSize: -1
        color: pressureColor
        anchors.bottom: pressureLabelPosition === 0 ? bufferArea.top : bufferArea.bottom //graphArea.top
        anchors.bottomMargin: pressureLabelPosition === 0 ? -labelHeight : 0 //6
    }

    PlasmaComponents.Label {
        text: temperatureType === 0 ? "°C" : temperatureType === 1 ? "°F" : "K"
        height: labelHeight
        width: labelWidth
        horizontalAlignment: Text.AlignRight //(UnitUtils.getPressureEnding(pressureType).length > 4) ? Text.AlignRight : Text.AlignLeft
        anchors.left: graphArea.left
        anchors.leftMargin: -labelWidth * 1.15 //textMetrics.width
        visible: tempLabelPosition === 2 ? false : true
        font.pixelSize: mgAxisFontSize
        font.pointSize: -1
        // color: gridColorBrightHighlight
        // opacity: 0.6
        anchors.top: tempLabelPosition === 1 ? bufferArea.bottom : bufferArea.top //graphArea.top
        anchors.topMargin: tempLabelPosition === 1 ? -labelHeight : 0 //6
        // anchors.bottom: bufferArea.top //graphArea.top
        // anchors.bottomMargin: -labelHeight //6
    }

    ListView {
        id: hourGrid
        model: hourGridModel
        property double hourItemWidth: hourGridModel.count === 0 ? 0 : imageWidth / (hourGridModel.count - 1)
        anchors.fill: bufferArea
        anchors.leftMargin: 1
        anchors.rightMargin : 1
        interactive: false
        orientation: ListView.Horizontal
        delegate: Item {
            height: labelHeight
            width: hourGrid.hourItemWidth

            property int hourFrom: dateFrom.getHours()
            property string hourFromStr: UnitUtils.getHourText(hourFrom, twelveHourClockEnabled)
            property string hourFromEnding: twelveHourClockEnabled ? UnitUtils.getAmOrPm(hourFrom) : '00'
            property bool dayBegins: hourFrom === 0
            property bool hourVisible: hourFrom % 2 === 0
            property bool textVisible: hourVisible && index < hourGridModel.count-1
            property int timePeriod: isDaytime ? 0 : 1

            property double precAvg: parseFloat(precipitationAvg) || 0

            property string precAvgStr: precipitationFormat(precAvg)

            Rectangle {
                id: verticalLine
                width: dayBegins ? 2 : 1
                height: bufferArea.height //imageHeight
                color: dayBegins ? gridColorHighlight : gridColor
                visible: hourVisible
                anchors.leftMargin: labelWidth
                anchors.top: parent.top
            }
            anchors.leftMargin: labelWidth

            PlasmaComponents.Label {
                id: hourText
                text: hourFromStr
                verticalAlignment: Text.AlignBottom
                horizontalAlignment: Text.AlignHCenter
                height: labelHeight
                width: hourGrid.hourItemWidth
                anchors.top: verticalLine.bottom
                anchors.topMargin: 2
//                anchors.horizontalCenter: verticalLine.left
                anchors.horizontalCenter: verticalLine.horizontalCenter
                font.pixelSize: mgHoursFontSize //10 11
                font.pointSize: -1
                // font.family: "Neuropol X Cd Sb"
                visible: textVisible
            }

            PlasmaComponents.Label {
                text: hourFromEnding
                verticalAlignment: Text.AlignTop
                horizontalAlignment: Text.AlignLeft
                anchors.top: hourText.top
                anchors.left: hourText.right
                font.pixelSize: mgTrailingZeroesFontSize //5 6
                font.pointSize: -1
                visible: textVisible
            }
            function windFrom(rotation) {
                rotation = (Math.round( rotation / 22.5 ) * 22.5)
                rotation = (rotation >= 180) ? rotation - 180 : rotation + 180
                return rotation
            }
            function windStrength(windspeed, themecolor) {
                var img = "../images/"
                img += (themecolor) ? "light" : "dark"
                img += Math.min(5, Math.max(1, Math.trunc(windspeed / 5) + 1))
                return img + ".svg"
            }
            function precipitationFormat(precFloat) {
                if (precFloat >= 0.1) {
                    var result = Math.round(precFloat * 10) / 10
                    return String(result)
                }
                return ''
            }

            Item {
                id: windspeedAnchor
                width: parent.width
                height: 32
                anchors.top: hourText.bottom
                anchors.left: hourText.left

                ToolTip{
                    id: windspeedhover
                    text: (index % 2 == 1) ? UnitUtils.getWindSpeedText(windSpeedMps, windSpeedType) : ""
                    padding: 4
                    x: windspeedAnchor.width + 6
                    y: (windspeedAnchor.height / 2)
                    opacity: 1
                    visible: false
                }

                Image {
                    id: wind
                    source: windStrength(windSpeedMps,textColorLight)
                    anchors.horizontalCenter: parent.horizontalCenter
                    rotation: windFrom(windDirection)
                    anchors.top: windspeedAnchor.top
                    width: 16
                    height: 16
                    fillMode: Image.PreserveAspectFit
                    visible: (index % 2 == 1) && (index < hourGridModel.count-1)
                    anchors.leftMargin: -9 //-8
                    anchors.topMargin: 1
                    anchors.left: parent.left
                    //                    visible: ((windDirection > 0) || (windSpeedMps > 0)) && (! textVisible) && (index > 0) && (index < hourGridModel.count-1)
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true

                    onEntered: {
                        windspeedhover.visible = (windspeedhover.text.length > 0)
                    }

                    onExited: {
                        windspeedhover.visible = false
                    }
                }
            }
            PlasmaComponents.Label {
                id: dayTest
                text: Qt.locale().dayName(dateFrom.getDay(), Locale.LongFormat)
                height: labelHeight
                anchors.top: parent.top
                anchors.topMargin: -labelHeight
                anchors.left: parent.left
                anchors.leftMargin: parent.width / 2
                font.pixelSize: 11
                font.pointSize: -1
                visible: dayBegins && canShowDay
            }

            Rectangle {
                id: precipitationMaxRect
                width: parent.width
                height: Math.min((precAvg * precipitationHeightMultiplier) + (precAvg > 0 && index < 2 ? (precipitationLabelLeft.height - 4) : 0), 90)
                // height: ((precMax < precAvg ? precAvg : precMax) * precipitationHeightMultiplier) + (precAvg > 0 || precMax > 0 ? (precipitationLabelLeft.height - 4) : 0)
                color: rainColor
                anchors.left: verticalLine.left
                anchors.bottom: verticalLine.bottom
                anchors.bottomMargin: 1 // precipitationLabelMargin
                visible: index < (hourGridModel.count - 1)
            }

            PlasmaComponents.Label {
                id: precipitationUnits
                width: parent.width
                text: precAvgStr // precType === 1 ? (precMaxInchStr || precAvgInchStr) : (precMaxStr || precAvgStr)
                verticalAlignment: Text.AlignBottom
                horizontalAlignment: Text.AlignHCenter
                anchors.bottom: precipitationMaxRect.top
                anchors.horizontalCenter: precipitationMaxRect.horizontalCenter
                font.pixelSize: precipitationFontPixelSize
                font.pointSize: -1
                //visible: true // precType === 1 ? precVisibleInch : precLabelVisible
            }

            PlasmaComponents.Label {
                font.pixelSize: 14
                font.pointSize: -1
                width: parent.width
                anchors.top: parent.top
                anchors.topMargin: ((temperatureTopValue - temperature) / Math.max(1, temperatureStep)) * temperatureIncrementPixels - font.pixelSize * 2.5 + 32
                anchors.left: verticalLine.left
                // anchors.leftMargin: currentPlace.providerId === 'om' ? (-8 + (Math.abs(currentPlace.timezoneOffset / 3600) * 0.5)) : -8
                anchors.leftMargin: currentPlace.providerId === 'om' ? -4 : -8
                z: 999
                font.family: 'weathericons'
                text: (differenceHours === 1 && textVisible) || index === hourGridModel.count-1 || index === 0 || iconName === '' ? '' : IconTools.getIconCode(iconName, currentPlace.providerId, timePeriod)
                visible: iconName != "\uf07b"
                Component.onCompleted: {
                }
            }
        }

        Item {
            id: precipitationLabelContainer
            anchors.left: hourGrid.left //graphArea.left
            anchors.bottom: hourGrid.bottom //bufferArea.bottom
            anchors.bottomMargin: precType === 1 ? precipitationLabelLeft.height - 1 :  precipitationLabelLeft.height - 2
            // anchors.leftMargin: -1
            visible: false //precLabelVisChoice //&& precLabelVisible


            Rectangle {
                id: precipitationLabelRect
                width: precipitationLabelLeft.width + 4
                height: precType === 1 ? precipitationLabelLeft.height - 1 : precipitationLabelLeft.height - 2 // labelHeight / 1.8
                color: rainColor
                // z: -1
                // anchors.leftMargin: -2
                // anchors.bottomMargin: -2
                // anchors.bottomMargin: -2
            }

            PlasmaComponents.Label {
                id: precipitationLabelLeft
                text: precType === 1 ? "in" : "mm" // precipitationPresent() //"mm"
                anchors.horizontalCenter: precipitationLabelRect.horizontalCenter
                anchors.verticalCenter: precipitationLabelRect.verticalCenter
                // anchors.bottomMargin: 2
                font.pixelSize: precipitationFontPixelSize
                font.pointSize: -1
                // font.bold: true
            }

            Loader {
                anchors.fill: precipitationLabelLeft
                active: precipitationLabelContainer.visible
                sourceComponent: MultiEffect {
                    source: precipitationLabelLeft
                    shadowEnabled: true
                    shadowColor: Kirigami.Theme.backgroundColor
                    shadowBlur: 0.4
                    shadowHorizontalOffset: 0
                    shadowVerticalOffset: 0
                }
            }
        }
    }

    Item {
        z: 1
        id: canvases
        anchors.fill: graphArea
        clip: true

        Canvas {
            id: meteogramCanvas
            anchors.fill: parent
            contextType: '2d'

            function strokeSmoothLine(ctx, pts) {
                if (!pts || pts.length < 2) {
                    return
                }
                ctx.beginPath()
                ctx.moveTo(pts[0].x, pts[0].y)
                if (pts.length === 2) {
                    ctx.lineTo(pts[1].x, pts[1].y)
                } else {
                    for (var i = 1; i < pts.length - 1; i++) {
                        var midX = (pts[i].x + pts[i + 1].x) * 0.5
                        var midY = (pts[i].y + pts[i + 1].y) * 0.5
                        ctx.quadraticCurveTo(pts[i].x, pts[i].y, midX, midY)
                    }
                    var last = pts[pts.length - 1]
                    ctx.lineTo(last.x, last.y)
                }
                ctx.stroke()
            }

            onWidthChanged: if (meteogramRoot.canDraw) requestPaint()
            onHeightChanged: if (meteogramRoot.canDraw) requestPaint()

            onPaint: {
                var ctx = getContext("2d")
                if (ctx === null) {
                    return
                }
                ctx.clearRect(0, 0, width, height)

                if (pressCurvePoints.length >= 2) {
                    ctx.strokeStyle = pressureColor
                    ctx.lineWidth = 1
                    strokeSmoothLine(ctx, pressCurvePoints)
                }

                if (tempCurvePoints.length >= 2) {
                    var rawFreezeY = (temperatureTopValue / Math.max(1, temperatureStep)) * temperatureIncrementPixels
                    var freezeY = Math.max(0, Math.min(height, rawFreezeY))

                    if (freezeY > 0) {
                        ctx.save()
                        ctx.beginPath()
                        ctx.rect(0, 0, width, freezeY)
                        ctx.clip()
                        ctx.strokeStyle = temperatureWarmColor
                        ctx.lineWidth = 2
                        strokeSmoothLine(ctx, tempCurvePoints)
                        ctx.restore()
                    }
                    if (freezeY < height) {
                        ctx.save()
                        ctx.beginPath()
                        ctx.rect(0, freezeY, width, height - freezeY)
                        ctx.clip()
                        ctx.strokeStyle = temperatureColdColor
                        ctx.lineWidth = 2
                        strokeSmoothLine(ctx, tempCurvePoints)
                        ctx.restore()
                    }
                }
            }
        }
    }

    function repaintCanvas() {
        if (canDraw) {
            meteogramCanvas.requestPaint()
        } else {
            dirty = true
        }
    }

    function parseISOString(s) {
        var b = s.split(/\D+/)
        return new Date(Date.UTC(b[0], --b[1], b[2], b[3], b[4], b[5], b[6]))
    }

    function buildMetogramData() {
        dbgprint2("buildMetogramData (meteogram)")
        // var counter = 0
        var i = 0
        var precChecker = 0
        var precSum = 0
        const oneHourMs = 3600000
        hourGridModel.clear()

        let offset = 0
        switch (main.timezoneType) {
            case (0):
                offset = main.getLocalOffsetSec()
                break;
            case (1):
                offset = 0
                break;
            case (2):
                offset = parseInt(currentPlace.timezoneOffset, 10) || 0
                break;
        }

        while (i < meteogramModel.count) {
            var obj = meteogramModel.get(i)
            if (!obj || !obj.from || !obj.to) {
                i++
                continue
            }
            var dateFrom = new Date(obj.from.getTime())
            var dateTo = new Date(obj.to.getTime())
            dateFrom.setMinutes(0)
            dateFrom.setSeconds(0)
            dateFrom.setMilliseconds(0)
            var differenceHours = Math.max(1, Math.floor((dateTo.getTime() - dateFrom.getTime()) / oneHourMs))
            var differenceHoursMid = Math.ceil(differenceHours / 2) - 1
            var wd = obj.windDirection
            var ws = obj.windSpeedMps
            var ap = obj.pressureHpa
            var airtmp = parseFloat(obj.temperature)
            var icon = obj.iconName
            var prec = precType === 1 ? (obj.precipitationAvg / 25.4) : obj.precipitationAvg

            for (var j = 0; j < differenceHours; j++) {
                var preparedDate = new Date(dateFrom.getTime() + (j * oneHourMs))
                hourGridModel.append({
                                         dateFrom: UnitUtils.convertDate(preparedDate, timezoneType, offset),
                                         iconName: j === differenceHoursMid ? icon : '',
                                         isDaytime: obj.isDaytime,
                                         temperature: airtmp,
                                         precipitationAvg: parseFloat(prec / differenceHours).toFixed(1),
                                         precipitationPresent: true,
                                         canShowDay: true,
                                         canShowPrec: true,
                                         windDirection: parseFloat(wd),
                                         windSpeedMps: parseFloat(ws),
                                         pressureHpa: parseFloat(ap),
                                         differenceHours: differenceHours
                                     })
                precChecker = parseFloat(prec.toFixed(1)) > 0 ? precChecker + 1 : precChecker
            }
            i++
        }
        precipitationLabelContainer.visible = precChecker > 0
    }

    function clearCanvas() {
        tempCurvePoints = []
        pressCurvePoints = []
        hourGridModel.clear()
        precipitationLabelContainer.visible = false
        repaintCanvas()
    }

    function buildCurves() {
        dbgprint2("buildCurves")
        if (!canDraw) {
            dirty = true
            return
        }
        if (meteogramModel.count === 0) {
            clearCanvas()
            return
        }
        var newTempPts = []
        var newPressPts = []
        var step = Math.max(1, temperatureStep)

        for (var i = 0; i < meteogramModel.count; i++) {
            var dataObj = meteogramModel.get(i)
            var temperatureY = ((temperatureTopValue - dataObj.temperature) / step) * temperatureIncrementPixels
            var rawPressY = pressureSizeY - (dataObj.pressureHpa + pressureOffsetY)
            var pressureY = rawPressY * pressureMultiplierY
            if (isNaN(temperatureY) || isNaN(pressureY)) continue
            var xPos = i * sampleWidth
            newTempPts.push({ x: xPos, y: temperatureY })
            newPressPts.push({ x: xPos, y: pressureY })
        }
        tempCurvePoints = newTempPts
        pressCurvePoints = newPressPts
        repaintCanvas()
    }

    function processMeteogramData() {
        verticalGridModel.clear()
        for (var i = 0; i <= temperatureYGridCount; i++) {
            verticalGridModel.append({ num: i })
        }

        dataArraySize = meteogramModel.count

        if (dataArraySize === 0) {
            dbgprint('model is empty -> clearing canvas and exiting')
            clearCanvas()
            return
        }

        var minValue = null
        var maxValue = null

        for (i = 0; i < dataArraySize; i++) {
            var obj = meteogramModel.get(i)
            var value = obj.temperature
            if (isNaN(value)) {
                continue
            }
            if (minValue === null) {
                minValue = value
                maxValue = value
                continue
            }
            if (value < minValue) {
                minValue = value
            }
            if (value > maxValue) {
                maxValue = value
            }
        }

        if (minValue === null) {
            clearCanvas()
            return
        }

        var range = maxValue - minValue
        var step = Math.max(1, Math.ceil(range / Math.max(1, temperatureYGridCount - 3)))
        var mid = (maxValue + minValue) / 2
        var halfSpan = ((temperatureYGridCount - 1) / 2) * step

        temperatureStep = step
        temperatureTopValue = Math.ceil((mid + halfSpan) / step) * step
        temperatureIncrementDegrees = temperatureYGridCount - temperatureTopValue
    }
}
