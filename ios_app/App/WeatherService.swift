import Foundation
import Fit3Kit
import CoreLocation

/// Fetches free live weather from Open-Meteo and encodes it for SAP Service 5 (`SAWeatherAgent`).
@MainActor
final class WeatherService: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = WeatherService()

    @Published private(set) var lastWeatherSummary: String = "Not synced yet"
    @Published private(set) var isFetching: Bool = false

    private let locationManager = CLLocationManager()
    private var lastLocation: CLLocation?
    private var lastCityName: String = "Tehran"

    private override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func requestLocationIfNeeded() {
        if locationManager.authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        } else if locationManager.authorizationStatus == .authorizedWhenInUse || locationManager.authorizationStatus == .authorizedAlways {
            locationManager.requestLocation()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            self.lastLocation = loc
            let geocoder = CLGeocoder()
            if let placemarks = try? await geocoder.reverseGeocodeLocation(loc),
               let city = placemarks.first?.locality ?? placemarks.first?.administrativeArea {
                self.lastCityName = city
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    func fetchAndPush(send: @escaping ([UInt8]) -> Void) {
        guard !isFetching else { return }
        isFetching = true
        requestLocationIfNeeded()

        let lat = lastLocation?.coordinate.latitude ?? 35.6892
        let lon = lastLocation?.coordinate.longitude ?? 51.3890
        let city = lastCityName

        Task {
            defer { self.isFetching = false }
            let urlStr = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,relative_humidity_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min&timezone=auto"
            guard let url = URL(string: urlStr) else { return }
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                let decoded = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
                let snap = WeatherCodec.Snapshot(
                    locationName: city,
                    temperatureCelsius: Int(decoded.current.temperature_2m.rounded()),
                    conditionCode: Self.mapWMOToSamsungIcon(decoded.current.weather_code, isDay: decoded.current.is_day == 1),
                    highCelsius: Int((decoded.daily.temperature_2m_max.first ?? decoded.current.temperature_2m).rounded()),
                    lowCelsius: Int((decoded.daily.temperature_2m_min.first ?? decoded.current.temperature_2m).rounded()),
                    humidityPercent: Int(decoded.current.relative_humidity_2m.rounded()),
                    isDay: decoded.current.is_day == 1,
                    timestamp: Date()
                )
                let packet = WeatherCodec.encodeWeatherInfo(snap)
                send(packet)
                self.lastWeatherSummary = "\(city): \(snap.temperatureCelsius)°C (H:\(snap.highCelsius)° L:\(snap.lowCelsius)°)"
                Logbook.shared.add("Weather pushed: \(self.lastWeatherSummary)")
            } catch {
                self.lastWeatherSummary = "Weather error: \(error.localizedDescription)"
                Logbook.shared.add("Weather fetch failed: \(error.localizedDescription)")
            }
        }
    }

    private static func mapWMOToSamsungIcon(_ code: Int, isDay: Bool) -> Int {
        switch code {
        case 0: return isDay ? 1 : 33 // Clear
        case 1, 2: return isDay ? 3 : 35 // Partly cloudy
        case 3: return 7 // Cloudy
        case 45, 48: return 11 // Fog
        case 51...67, 80...82: return 12 // Rain
        case 71...77, 85, 86: return 22 // Snow
        case 95...99: return 15 // Thunderstorm
        default: return 1
        }
    }
}

private struct OpenMeteoResponse: Decodable {
    struct Current: Decodable {
        let temperature_2m: Double
        let relative_humidity_2m: Double
        let weather_code: Int
        let is_day: Int
    }
    struct Daily: Decodable {
        let temperature_2m_max: [Double]
        let temperature_2m_min: [Double]
    }
    let current: Current
    let daily: Daily
}
