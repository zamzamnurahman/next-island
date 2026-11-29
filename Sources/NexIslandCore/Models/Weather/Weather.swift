import Foundation

/// A place the user picked for weather.
public struct WeatherLocation: Identifiable, Equatable, Hashable, Codable, Sendable {
    public let id: Int
    public var name: String
    public var region: String
    public var country: String
    public var latitude: Double
    public var longitude: Double

    public init(id: Int, name: String, region: String = "", country: String = "", latitude: Double, longitude: Double) {
        self.id = id
        self.name = name
        self.region = region
        self.country = country
        self.latitude = latitude
        self.longitude = longitude
    }

    /// "Bandung, West Java, Indonesia", skipping blanks and repeats.
    public var displayName: String {
        var parts: [String] = []
        for part in [name, region, country] where !part.isEmpty && !parts.contains(part) {
            parts.append(part)
        }
        return parts.joined(separator: ", ")
    }
}

public enum TemperatureUnit: String, CaseIterable, Codable, Sendable {
    case celsius
    case fahrenheit

    public var symbol: String { self == .celsius ? "°C" : "°F" }

    /// What the user's region uses.
    public static func preferred(for locale: Locale = .current) -> TemperatureUnit {
        locale.measurementSystem == .us ? .fahrenheit : .celsius
    }
}

/// Broad conditions, from the WMO weather interpretation codes Open-Meteo and
/// most other services report.
public enum WeatherCondition: String, Codable, Sendable {
    case clear, mainlyClear, partlyCloudy, overcast, fog
    case drizzle, freezingDrizzle, rain, heavyRain, freezingRain
    case snow, showers, snowShowers, thunderstorm, unknown

    public init(wmoCode: Int) {
        switch wmoCode {
        case 0: self = .clear
        case 1: self = .mainlyClear
        case 2: self = .partlyCloudy
        case 3: self = .overcast
        case 45, 48: self = .fog
        case 51, 53, 55: self = .drizzle
        case 56, 57: self = .freezingDrizzle
        case 61, 63: self = .rain
        case 65: self = .heavyRain
        case 66, 67: self = .freezingRain
        case 71, 73, 75, 77: self = .snow
        case 80, 81, 82: self = .showers
        case 85, 86: self = .snowShowers
        case 95, 96, 99: self = .thunderstorm
        default: self = .unknown
        }
    }

    public var title: String {
        switch self {
        case .clear: "Clear"
        case .mainlyClear: "Mostly clear"
        case .partlyCloudy: "Partly cloudy"
        case .overcast: "Overcast"
        case .fog: "Fog"
        case .drizzle: "Drizzle"
        case .freezingDrizzle: "Freezing drizzle"
        case .rain: "Rain"
        case .heavyRain: "Heavy rain"
        case .freezingRain: "Freezing rain"
        case .snow: "Snow"
        case .showers: "Showers"
        case .snowShowers: "Snow showers"
        case .thunderstorm: "Thunderstorm"
        case .unknown: "—"
        }
    }

    public func systemImage(isDay: Bool) -> String {
        switch self {
        case .clear: isDay ? "sun.max.fill" : "moon.stars.fill"
        case .mainlyClear, .partlyCloudy: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case .overcast: "cloud.fill"
        case .fog: "cloud.fog.fill"
        case .drizzle: "cloud.drizzle.fill"
        case .freezingDrizzle, .freezingRain: "cloud.sleet.fill"
        case .rain, .showers: "cloud.rain.fill"
        case .heavyRain: "cloud.heavyrain.fill"
        case .snow, .snowShowers: "cloud.snow.fill"
        case .thunderstorm: "cloud.bolt.rain.fill"
        case .unknown: "questionmark"
        }
    }
}

public struct HourlyForecast: Equatable, Codable, Sendable, Identifiable {
    public var time: Date
    public var temperature: Double
    public var condition: WeatherCondition
    public var id: Date { time }

    public init(time: Date, temperature: Double, condition: WeatherCondition) {
        self.time = time
        self.temperature = temperature
        self.condition = condition
    }
}

public struct DailyForecast: Equatable, Codable, Sendable, Identifiable {
    public var date: Date
    public var high: Double
    public var low: Double
    public var condition: WeatherCondition
    public var precipitationChance: Int?
    public var id: Date { date }

    public init(date: Date, high: Double, low: Double, condition: WeatherCondition, precipitationChance: Int? = nil) {
        self.date = date
        self.high = high
        self.low = low
        self.condition = condition
        self.precipitationChance = precipitationChance
    }
}

/// Current conditions plus a short forecast.
public struct WeatherReport: Equatable, Codable, Sendable {
    public var location: WeatherLocation
    public var unit: TemperatureUnit
    public var fetchedAt: Date
    public var temperature: Double
    public var apparentTemperature: Double?
    public var condition: WeatherCondition
    public var isDay: Bool
    public var humidity: Int?
    public var windSpeed: Double?
    public var hourly: [HourlyForecast]
    public var daily: [DailyForecast]
    /// Seconds east of UTC at the location, so times read in *its* clock.
    public var utcOffsetSeconds: Int

    public init(
        location: WeatherLocation, unit: TemperatureUnit, fetchedAt: Date,
        temperature: Double, apparentTemperature: Double? = nil, condition: WeatherCondition,
        isDay: Bool, humidity: Int? = nil, windSpeed: Double? = nil,
        hourly: [HourlyForecast] = [], daily: [DailyForecast] = [], utcOffsetSeconds: Int = 0
    ) {
        self.location = location
        self.unit = unit
        self.fetchedAt = fetchedAt
        self.temperature = temperature
        self.apparentTemperature = apparentTemperature
        self.condition = condition
        self.isDay = isDay
        self.humidity = humidity
        self.windSpeed = windSpeed
        self.hourly = hourly
        self.daily = daily
        self.utcOffsetSeconds = utcOffsetSeconds
    }

    /// Weather goes stale fast; past this the island refetches.
    public static let freshness: TimeInterval = 30 * 60

    public func isStale(at now: Date) -> Bool {
        now.timeIntervalSince(fetchedAt) > Self.freshness
    }

    /// The next hours from `now`, never including an hour already gone.
    public func upcomingHours(from now: Date, count: Int = 8) -> [HourlyForecast] {
        let cutoff = now.addingTimeInterval(-60 * 60)
        return Array(hourly.filter { $0.time > cutoff }.prefix(count))
    }

    public var today: DailyForecast? { daily.first }

    public var locationTimeZone: TimeZone {
        TimeZone(secondsFromGMT: utcOffsetSeconds) ?? .current
    }

    public static func format(_ value: Double) -> String {
        "\(Int(value.rounded()))°"
    }
}
