import Foundation
import NexIslandCore
import XCTest
@testable import NexIslandWeatherService

final class OpenMeteoParserTests: XCTestCase {

    private let bandung = WeatherLocation(id: 1650357, name: "Bandung", region: "West Java", country: "Indonesia", latitude: -6.9222, longitude: 107.6069)

    func testParsesGeocodingResults() throws {
        let json = Data("""
        {"results":[
          {"id":1650357,"name":"Bandung","latitude":-6.92222,"longitude":107.60694,"country":"Indonesia","admin1":"West Java"},
          {"id":99,"name":"Bandung","latitude":-7.0,"longitude":110.0,"country":"Indonesia"}
        ]}
        """.utf8)

        let places = try OpenMeteoParser.locations(from: json)
        XCTAssertEqual(places.count, 2)
        XCTAssertEqual(places[0].displayName, "Bandung, West Java, Indonesia")
        XCTAssertEqual(places[1].displayName, "Bandung, Indonesia")
    }

    func testNoResultsIsAnEmptyListNotAnError() throws {
        XCTAssertEqual(try OpenMeteoParser.locations(from: Data(#"{"generationtime_ms":0.2}"#.utf8)), [])
    }

    func testParsesAForecast() throws {
        let json = Data("""
        {"utc_offset_seconds":25200,
         "current":{"time":1764460800,"temperature_2m":24.6,"apparent_temperature":26.1,"weather_code":2,"is_day":1,"relative_humidity_2m":78,"wind_speed_10m":7.4},
         "hourly":{"time":[1764460800,1764464400,1764468000],"temperature_2m":[24.6,null,25.4],"weather_code":[2,3,61]},
         "daily":{"time":[1764435600,1764522000],"weather_code":[61,95],"temperature_2m_max":[28.1,27.0],"temperature_2m_min":[19.2,18.7],"precipitation_probability_max":[80,null]}}
        """.utf8)

        let report = try OpenMeteoParser.report(from: json, location: bandung, unit: .celsius, fetchedAt: Date(timeIntervalSince1970: 1764460800))

        XCTAssertEqual(report.temperature, 24.6, accuracy: 0.001)
        XCTAssertEqual(report.apparentTemperature ?? 0, 26.1, accuracy: 0.001)
        XCTAssertEqual(report.condition, .partlyCloudy)
        XCTAssertTrue(report.isDay)
        XCTAssertEqual(report.humidity, 78)
        XCTAssertEqual(report.utcOffsetSeconds, 25200)
        XCTAssertEqual(report.hourly.count, 2, "A null slot is dropped, not shifted into the next hour")
        XCTAssertEqual(report.hourly.last?.condition, .rain)
        XCTAssertEqual(report.daily.count, 2)
        XCTAssertEqual(report.daily[0].precipitationChance, 80)
        XCTAssertNil(report.daily[1].precipitationChance)
        XCTAssertEqual(report.daily[1].condition, .thunderstorm)
    }

    func testMissingOptionalBlocksStillParse() throws {
        let json = Data(#"{"current":{"temperature_2m":5,"weather_code":71}}"#.utf8)
        let report = try OpenMeteoParser.report(from: json, location: bandung, unit: .fahrenheit, fetchedAt: Date())
        XCTAssertEqual(report.condition, .snow)
        XCTAssertTrue(report.hourly.isEmpty)
        XCTAssertTrue(report.isDay)
    }

    func testGarbageIsRejected() {
        XCTAssertThrowsError(try OpenMeteoParser.report(from: Data("<html>".utf8), location: bandung, unit: .celsius, fetchedAt: Date()))
        XCTAssertThrowsError(try OpenMeteoParser.locations(from: Data("nope".utf8)))
    }

    func testTheForecastRequestAsksForUnixTimesAndTheChosenUnit() throws {
        let url = OpenMeteoWeatherProvider.forecastURL(for: bandung, unit: .fahrenheit)
        let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

        XCTAssertEqual(url.host, "api.open-meteo.com")
        XCTAssertEqual(value("timeformat"), "unixtime")
        XCTAssertEqual(value("temperature_unit"), "fahrenheit")
        XCTAssertEqual(value("latitude"), "-6.9222")
        XCTAssertNil(value("apikey"), "Open-Meteo needs no key, and none is embedded")
    }
}
