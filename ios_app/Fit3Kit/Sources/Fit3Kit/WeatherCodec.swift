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
    /// Note: 16-bit temperatures use LE `int16`; 32-bit timestamps use BE `uint32`.
    public static func encodeWeatherInfo(_ snapshot: Snapshot) -> [UInt8] {
        var params: [(id: UInt8, value: [UInt8])] = []
        params.append((6, [snapshot.useFahrenheit ? 1 : 0]))                 // TEMP_SCALE
        params.append((10, [1]))                                             // LOCATION_ON
        params.append((11, [1]))                                             // total locations
        params.append((12, [0]))                                             // location index
        params.append((18, [1]))                                             // isCurrentLocation

        let cityBytes = Array(snapshot.locationName.utf8.prefix(64))
        params.append((13, [UInt8(cityBytes.count)] + cityBytes))            // CITY_NAME
        params.append((16, [UInt8(clamping: snapshot.conditionCode)]))       // ICON_NUM_CONVERTED
        params.append((19, beUInt32(UInt32(max(0, Int64(snapshot.updatedAt.timeIntervalSince1970))))))
        params.append((20, leInt16(Int16(clamping: snapshot.temperatureCelsius))))

        if let high = snapshot.highCelsius {
            params.append((21, leInt16(Int16(clamping: high))))
        }
        if let low = snapshot.lowCelsius {
            params.append((22, leInt16(Int16(clamping: low))))
        }
        if let feels = snapshot.feelsLikeCelsius {
            params.append((23, leInt16(Int16(clamping: feels))))
        }
        if let humidity = snapshot.humidityPercent {
            params.append((54, leInt16(Int16(clamping: humidity))))
        }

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
