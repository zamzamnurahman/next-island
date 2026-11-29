import Foundation
import NexIslandCore

public enum WeatherServiceError: LocalizedError, Equatable {
    case badResponse(Int)
    case malformed

    public var errorDescription: String? {
        switch self {
        case .badResponse(let code): "The weather service answered with an error (\(code))."
        case .malformed: "The weather service sent something unreadable."
        }
    }
}

/// `WeatherProviding` over Open-Meteo.
///
/// Chosen because it needs **no API key and no account** — nothing to embed in
/// the binary, nothing for the user to sign up for — and it sends no cookies.
/// The only thing that leaves the Mac is the city name typed into search and
/// the coordinates of the chosen place.
public final class OpenMeteoWeatherProvider: WeatherProviding {

    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func searchLocations(matching query: String) async throws -> [WeatherLocation] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }

        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        components.queryItems = [
            URLQueryItem(name: "name", value: trimmed),
            URLQueryItem(name: "count", value: "6"),
            URLQueryItem(name: "language", value: Locale.current.language.languageCode?.identifier ?? "en"),
            URLQueryItem(name: "format", value: "json")
        ]
        return try OpenMeteoParser.locations(from: try await fetch(components.url!))
    }

    public func report(for location: WeatherLocation, unit: TemperatureUnit) async throws -> WeatherReport {
        try OpenMeteoParser.report(
            from: try await fetch(Self.forecastURL(for: location, unit: unit)),
            location: location,
            unit: unit,
            fetchedAt: Date()
        )
    }

    static func forecastURL(for location: WeatherLocation, unit: TemperatureUnit) -> URL {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", location.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", location.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,is_day,relative_humidity_2m,wind_speed_10m"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            URLQueryItem(name: "temperature_unit", value: unit.rawValue),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
            URLQueryItem(name: "forecast_days", value: "5")
        ]
        return components.url!
    }

    private func fetch(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpShouldHandleCookies = false
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw WeatherServiceError.badResponse(http.statusCode)
        }
        return data
    }
}

/// Open-Meteo's JSON, decoded. Pure, so it is tested against fixtures.
enum OpenMeteoParser {

    private struct GeocodingResponse: Decodable {
        struct Result: Decodable {
            let id: Int
            let name: String
            let latitude: Double
            let longitude: Double
            let country: String?
            let admin1: String?
        }
        let results: [Result]?
    }

    private struct ForecastResponse: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double
            let apparent_temperature: Double?
            let weather_code: Int
            let is_day: Int?
            let relative_humidity_2m: Double?
            let wind_speed_10m: Double?
        }
        struct Hourly: Decodable {
            let time: [Double]
            let temperature_2m: [Double?]
            let weather_code: [Int?]
        }
        struct Daily: Decodable {
            let time: [Double]
            let weather_code: [Int?]
            let temperature_2m_max: [Double?]
            let temperature_2m_min: [Double?]
            let precipitation_probability_max: [Int?]?
        }
        let utc_offset_seconds: Int?
        let current: Current
        let hourly: Hourly?
        let daily: Daily?
    }

    static func locations(from data: Data) throws -> [WeatherLocation] {
        guard let decoded = try? JSONDecoder().decode(GeocodingResponse.self, from: data) else {
            throw WeatherServiceError.malformed
        }
        return (decoded.results ?? []).map {
            WeatherLocation(
                id: $0.id, name: $0.name, region: $0.admin1 ?? "", country: $0.country ?? "",
                latitude: $0.latitude, longitude: $0.longitude
            )
        }
    }

    static func report(
        from data: Data,
        location: WeatherLocation,
        unit: TemperatureUnit,
        fetchedAt: Date
    ) throws -> WeatherReport {
        guard let decoded = try? JSONDecoder().decode(ForecastResponse.self, from: data) else {
            throw WeatherServiceError.malformed
        }

        // Arrays are parallel; a missing value drops that slot rather than
        // shifting every later one.
        var hourly: [HourlyForecast] = []
        if let h = decoded.hourly {
            for index in h.time.indices where index < h.temperature_2m.count && index < h.weather_code.count {
                guard let temperature = h.temperature_2m[index], let code = h.weather_code[index] else { continue }
                hourly.append(HourlyForecast(
                    time: Date(timeIntervalSince1970: h.time[index]),
                    temperature: temperature,
                    condition: WeatherCondition(wmoCode: code)
                ))
            }
        }

        var daily: [DailyForecast] = []
        if let d = decoded.daily {
            for index in d.time.indices
            where index < d.weather_code.count && index < d.temperature_2m_max.count && index < d.temperature_2m_min.count {
                guard let high = d.temperature_2m_max[index], let low = d.temperature_2m_min[index] else { continue }
                let chance = d.precipitation_probability_max.flatMap { index < $0.count ? $0[index] : nil }
                daily.append(DailyForecast(
                    date: Date(timeIntervalSince1970: d.time[index]),
                    high: high,
                    low: low,
                    condition: WeatherCondition(wmoCode: d.weather_code[index] ?? -1),
                    precipitationChance: chance
                ))
            }
        }

        let current = decoded.current
        return WeatherReport(
            location: location,
            unit: unit,
            fetchedAt: fetchedAt,
            temperature: current.temperature_2m,
            apparentTemperature: current.apparent_temperature,
            condition: WeatherCondition(wmoCode: current.weather_code),
            isDay: (current.is_day ?? 1) == 1,
            humidity: current.relative_humidity_2m.map { Int($0.rounded()) },
            windSpeed: current.wind_speed_10m,
            hourly: hourly,
            daily: daily,
            utcOffsetSeconds: decoded.utc_offset_seconds ?? 0
        )
    }
}
