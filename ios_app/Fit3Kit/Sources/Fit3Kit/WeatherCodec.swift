import Foundation

/// Weather Push codec for SAP Service 5 (`SAWeatherAgent`).
public enum WeatherCodec {
    public static let maxPacketSize = 980
    public static let msgAddCurrentLocation = 0
    public static let msgWeatherInfo = 1
    public static let msgWeatherError = 3

    public enum Request: Equatable, Sendable {
        case addCurrentLocation
        case refreshWeatherInfo
    }

    public struct Snapshot: Equatable, Sendable {
        public let locationName: String
        public let temperatureCelsius: Int
        public let conditionCode: Int
        public let highCelsius: Int?
        public let lowCelsius: Int?
        public let feelsLikeCelsius: Int?
        public let humidityPercent: Int?
        public let useFahrenheit: Bool
        public let updatedAt: Date

        public init(
            locationName: String,
            temperatureCelsius: Int,
            conditionCode: Int,
            highCelsius: Int? = nil,
            lowCelsius: Int? = nil,
            feelsLikeCelsius: Int? = nil,
            humidityPercent: Int? = nil,
            useFahrenheit: Bool = false,
            updatedAt: Date = Date()
        ) {
            self.locationName = locationName
            self.temperatureCelsius = temperatureCelsius
            self.conditionCode = conditionCode
            self.highCelsius = highCelsius
            self.lowCelsius = lowCelsius
            self.feelsLikeCelsius = feelsLikeCelsius
            self.humidityPercent = humidityPercent
            self.useFahrenheit = useFahrenheit
            self.updatedAt = updatedAt
        }
    }

    /// Parses Band -> Phone requests on SapService.weather (`0x00` or `0x01`).
    public static func parseRequest(_ message: [UInt8]) -> Request? {
        guard let h = SAMessage.parseHeader(message), h.type == SAMessage.typeRequest else { return nil }
        switch h.id {
        case msgAddCurrentLocation: return .addCurrentLocation
        case msgWeatherInfo: return .refreshWeatherInfo
        default: return nil
        }
    }

    /// Encodes Phone -> Band `WEATHER_INFO` (`0xC1` + 2-byte BE param count, `<= 980` bytes).
    /// Matches Samsung `SAWeatherMessageData.buildMSGData(WEATHER_INFO)` / `Fit3WeatherCodec.kt` field order.
    /// Note: 16-bit temperatures/values use LE `int16`; 32-bit timestamps use BE `uint32`.
    public static func encodeWeatherInfo(_ snapshot: Snapshot) -> [UInt8] {
        var params: [(id: UInt8, value: [UInt8])] = []
        let nowSec = UInt32(max(0, Int64(snapshot.updatedAt.timeIntervalSince1970)))
        let temp = Int16(clamping: snapshot.temperatureCelsius)
        let high = Int16(clamping: snapshot.highCelsius ?? snapshot.temperatureCelsius)
        let low = Int16(clamping: snapshot.lowCelsius ?? snapshot.temperatureCelsius)
        let feels = Int16(clamping: snapshot.feelsLikeCelsius ?? snapshot.temperatureCelsius)
        let humidity = Int16(clamping: min(100, max(0, snapshot.humidityPercent ?? 50)))

        func textParam(_ id: UInt8, _ s: String) {
            let b = Array(s.utf8.prefix(80))
            params.append((id, [UInt8(b.count)] + b))
        }

        params.append((8, [0]))                                              // CP_TYPE (TWC)
        params.append((6, [snapshot.useFahrenheit ? 1 : 0]))                 // TEMP_SCALE
        params.append((9, [0]))                                              // SHOW_USE_LOCATION_POPUP
        params.append((10, [1]))                                             // LOCATION_ON
        params.append((7, [1]))                                              // AUTO_REFRESH_DURATION
        params.append((11, [1]))                                             // total cities
        params.append((12, [0]))                                             // city index
        params.append((18, [1]))                                             // isCurrentLocation

        textParam(13, snapshot.locationName)                                 // CITY_NAME
        textParam(14, "")                                                    // CITY_STATE
        textParam(15, "")                                                    // CITY_COUNTRY
        params.append((16, [UInt8(clamping: snapshot.conditionCode)]))       // ICON_NUM_CONVERTED
        params.append((19, beUInt32(nowSec)))                                // UPDATE_DATE
        params.append((20, leInt16(temp)))                                   // TEMP
        params.append((21, leInt16(high)))                                   // HIGH_TEMP
        params.append((22, leInt16(low)))                                    // LOW_TEMP
        params.append((23, leInt16(feels)))                                  // FEEL_LIKE_TEMP
        params.append((24, leInt16(high)))                                   // YESTERDAY_HIGH
        params.append((25, leInt16(low)))                                    // YESTERDAY_LOW
        params.append((26, beUInt32(nowSec)))                                // SUNRISE_TIME
        params.append((27, beUInt32(nowSec + 43200)))                        // SUNSET_TIME
        textParam(28, TimeZone.current.identifier)                           // TIME_ZONE
        params.append((17, [1]))                                             // IS_DAY
        params.append((29, [0]))                                             // HOURLY count = 0
        params.append((36, [0]))                                             // DAILY count = 0
        for id in UInt8(44)...UInt8(49) {
            params.append((id, leInt16(0)))                                  // AQI / PM fields
        }
        params.append((50, leInt16(1)))                                      // UV_VALUE
        textParam(51, "Low")                                                 // UV_INDEX
        params.append((52, leInt16(5)))                                      // WIND_VALUE
        textParam(53, "")                                                    // WIND_INDEX
        params.append((54, leInt16(humidity)))                               // HUM_VALUE

        let count = UInt16(params.count)
        var out: [UInt8] = [
            SAMessage.header(format: SAMessage.formatVariable, type: SAMessage.typeResponse, id: msgWeatherInfo),
            UInt8((count >> 8) & 0xff),
            UInt8(count & 0xff),
        ]
        for p in params {
            out.append(p.id)
            out.append(contentsOf: p.value)
        }
        return out
    }

    public static func errorResponse(code: UInt8) -> [UInt8] {
        [
            SAMessage.header(format: SAMessage.formatFixed, type: SAMessage.typeResponse, id: msgWeatherError),
            0x02,
            code,
        ]
    }

    private static func leInt16(_ v: Int16) -> [UInt8] {
        let u = UInt16(bitPattern: v)
        return [UInt8(u & 0xff), UInt8((u >> 8) & 0xff)]
    }

    private static func beUInt32(_ v: UInt32) -> [UInt8] {
        [
            UInt8((v >> 24) & 0xff),
            UInt8((v >> 16) & 0xff),
            UInt8((v >> 8) & 0xff),
            UInt8(v & 0xff),
        ]
    }
}
