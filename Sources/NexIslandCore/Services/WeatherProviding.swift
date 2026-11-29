import Foundation

/// Weather port. Implemented over Open-Meteo in `NexIslandWeatherService`.
public protocol WeatherProviding: Sendable {
    func searchLocations(matching query: String) async throws -> [WeatherLocation]
    func report(for location: WeatherLocation, unit: TemperatureUnit) async throws -> WeatherReport
}
