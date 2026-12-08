import Foundation

// Persist the legal URL separately from WeatherAttribution so a cached forecast has
// its legal link even before WeatherKit is contacted on a later launch.
struct WeatherCredit: Codable {
    let legalURL: URL
    static let fallback = WeatherCredit(
        legalURL: URL(string: "https://developer.apple.com/weatherkit/data-source-attribution/")!)
}
