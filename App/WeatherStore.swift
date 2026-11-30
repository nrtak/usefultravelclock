import SwiftUI
import WeatherKit
import MapKit
import CoreLocation

enum WeatherForecastPeriod: String, CaseIterable, Identifiable {
    case hourly = "Hourly", tomorrow = "Tomorrow", fiveDays = "5 days", week = "7 days"
    var id: String { rawValue }
}

struct WeatherLocation: Codable, Identifiable, Equatable {
    var id: String { "\(latitude),\(longitude)" }
    let name: String
    let latitude: Double
    let longitude: Double
    var timeZoneIdentifier: String? = nil
    var region: String? = nil
    var country: String? = nil
    var countryCode: String? = nil
    var subtitle: String {
        let area = countryCode == "US" ? region.map(CitySearch.usStateName(for:)) : region
        return [area, country].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
    var fullLabel: String { subtitle.isEmpty ? name : name + ", " + subtitle }
    var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
}
struct CachedWeather: Codable {
    let fetchedAt: Date
    let observedAt: Date
    let celsius: Double
    let high: Double?
    let low: Double?
    let condition: String
    let symbol: String
    var hourly: [CachedWeatherHour]? = nil
    var daily: [CachedWeatherDay]? = nil
    var timeZoneIdentifier: String? = nil
    func upcomingHours(now: Date = Date()) -> [CachedWeatherHour] {
        var seen = Set<Date>()
        let lower = now.addingTimeInterval(-3600), upper = now.addingTimeInterval(48 * 3600)
        return Array((hourly ?? []).filter { $0.date >= lower && $0.date < upper }
            .sorted { $0.date < $1.date }.filter { seen.insert($0.date).inserted }.prefix(24))
    }
    func upcomingDays(now: Date = Date()) -> [CachedWeatherDay] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneIdentifier ?? "UTC") ?? .gmt
        let start = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: 8, to: start) else { return [] }
        var seen = Set<Date>()
        // Reject corrupt/out-of-range dates before asking Calendar to interpret them.
        return Array((daily ?? []).filter { $0.date >= start && $0.date < end }
            .sorted { $0.date < $1.date }
            .filter { seen.insert(calendar.startOfDay(for: $0.date)).inserted }.prefix(7))
    }
    func forecastDays(for period: WeatherForecastPeriod, now: Date = Date()) -> [CachedWeatherDay] {
        let days = upcomingDays(now: now)
        switch period {
        case .hourly: return []
        case .fiveDays: return Array(days.prefix(5))
        case .week: return days
        case .tomorrow:
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: timeZoneIdentifier ?? "UTC") ?? .gmt
            guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return [] }
            return Array(days.filter { calendar.isDate($0.date, inSameDayAs: tomorrow) }.prefix(1))
        }
    }
    func temperatures(_ value: Double) -> String {
        guard let fahrenheit = Int(exactly: (value * 9 / 5 + 32).rounded()),
              let celsius = Int(exactly: value.rounded()) else { return "Unavailable" }
        return "\(fahrenheit)°F / \(celsius)°C"
    }
    static func precipitationPercent(_ chance: Double) -> Int? {
        guard chance.isFinite else { return nil }
        return Int((min(1, max(0, chance)) * 100).rounded())
    }
}
@MainActor final class TripWeatherStore: ObservableObject {
    @Published private(set) var cache: [String: CachedWeather] = [:]
    @Published private(set) var locations: [String: WeatherLocation] = [:]
    @Published private(set) var errors: [String: String] = [:]
    @Published private(set) var loading = Set<String>()
    @Published private(set) var attribution: WeatherAttribution?
    @Published private(set) var credit = WeatherCredit.fallback
    private var cityLoads: [String: Task<Void, Never>] = [:]
    private var attributionLoading = false
    private var attributionAttempt: Date?
    @Published private(set) var lastManualRefresh: [String: Date] = [:]
    @Published private(set) var cacheWriteFailures = Set<String>()
    private let service = WeatherService.shared
    private let directory: URL
    private let isOffline: @MainActor () -> Bool
    private let locationSearch: (@MainActor (String) async throws -> [WeatherLocation])?
    private let forecastFetch: (@MainActor (WeatherLocation) async throws -> CachedWeather)?
    @Published private(set) var locationCacheWriteFailed = false
    init(directory: URL? = nil,
         isOffline: @escaping @MainActor () -> Bool = { TripConnectionStore.shared.isOffline },
         locationSearch: (@MainActor (String) async throws -> [WeatherLocation])? = nil,
         forecastFetch: (@MainActor (WeatherLocation) async throws -> CachedWeather)? = nil) {
        self.isOffline = isOffline
        self.locationSearch = locationSearch
        self.forecastFetch = forecastFetch
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("TripNotes/Weather")
        if let data = try? Data(contentsOf: self.directory.appendingPathComponent("forecasts.json")), let saved = try? JSONDecoder().decode([String: CachedWeather].self, from: data) { cache = saved }
        if let data = try? Data(contentsOf: self.directory.appendingPathComponent("locations.json")), let saved = try? JSONDecoder().decode([String: WeatherLocation].self, from: data) { locations = saved }
        if let data = try? Data(contentsOf: self.directory.appendingPathComponent("attribution.json")), let saved = try? JSONDecoder().decode(WeatherCredit.self, from: data) { credit = saved }
    }
    func loadAttribution() async {
        guard !attributionLoading, !isOffline() else { return }
        if let attempt = attributionAttempt, Date().timeIntervalSince(attempt) >= 0,
           Date().timeIntervalSince(attempt) < (attribution == nil ? 60 : 1800) { return }
        attributionLoading = true; attributionAttempt = Date()
        defer { attributionLoading = false }
        do {
            let value = try await service.attribution
            attribution = value
            credit = WeatherCredit(legalURL: value.legalPageURL)
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if let data = try? JSONEncoder().encode(credit) {
                try? data.write(to: directory.appendingPathComponent("attribution.json"), options: [.atomic, .completeFileProtection])
            }
        } catch {
            // Never remove attribution or the source link on an offline/error path.
        }
    }
    func load(city: City, force: Bool = false) async {
        if let pending = cityLoads[city.id] { await pending.value; return }
        let pending = Task { @MainActor in await self.performLoad(city: city, force: force) }
        cityLoads[city.id] = pending
        await pending.value
        cityLoads[city.id] = nil
    }
    private func performLoad(city: City, force: Bool) async {
        guard !loading.contains(city.id) else { return }
        if isOffline() && locations[city.id] == nil { errors[city.id] = "Offline · no saved weather location. Choose and refresh this city before traveling."; return }
        errors[city.id] = nil
        loading.insert(city.id); defer { loading.remove(city.id) }
        let previous = locations[city.id]
        do {
            let location: WeatherLocation
            if var saved = previous, saved.country != nil || isOffline() {
                saved.timeZoneIdentifier = saved.timeZoneIdentifier ?? city.timeZoneID
                location = saved
                locations[city.id] = saved
            }
            else {
                let matches = try await catalogLocations(for: city)
                guard var named = Self.bestMatch(for: city, in: matches) else { throw CocoaError(.fileReadUnknown) }
                named.timeZoneIdentifier = named.timeZoneIdentifier ?? city.timeZoneID
                named.country = named.country ?? city.country
                named.region = named.region ?? city.region
                location = named; locations[city.id] = named
            }
            if location != previous || locationCacheWriteFailed { persistLocations() }
            await refresh(location, force: force)
        } catch {
            if let previous, cache[previous.id] != nil {
                var saved = previous
                saved.timeZoneIdentifier = saved.timeZoneIdentifier ?? city.timeZoneID
                await refresh(saved, force: force)
            } else {
                errors[city.id] = "Couldn’t confirm this city. Search for it and select the matching location."
            }
        }
    }
    // The clock catalog uses English city names. Ask for the same language
    // when matching automatically; typed searches keep the device's language.
    private func catalogLocations(for city: City) async throws -> [WeatherLocation] {
        if let locationSearch { return try await locationSearch(city.label) }
        let english = Locale(identifier: "en_US")
        let places: [CLPlacemark]
        if #available(iOS 26.0, *), let request = MKGeocodingRequest(addressString: city.label) {
            request.preferredLocale = english
            let items = try await request.mapItems
            places = items.map(\.placemark)
        } else {
            places = try await CLGeocoder().geocodeAddressString(city.label, in: nil, preferredLocale: english)
        }
        return places.compactMap { place in
            guard let coordinate = place.location?.coordinate, let name = place.locality ?? place.name else { return nil }
            return WeatherLocation(name: name, latitude: coordinate.latitude, longitude: coordinate.longitude,
                                   timeZoneIdentifier: place.timeZone?.identifier, region: place.administrativeArea,
                                   country: place.country, countryCode: place.isoCountryCode)
        }
    }
    func search(_ query: String) async throws -> [WeatherLocation] {
        if isOffline() {
            return Self.savedLocations(matching: query, in: Array(locations.values))
        }
        let results: [WeatherLocation]
        if let locationSearch { results = try await locationSearch(query) }
        else {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            request.resultTypes = .address
            let response = try await MKLocalSearch(request: request).start()
            results = response.mapItems.prefix(8).map { item in
                let place = item.placemark
                return WeatherLocation(name: place.locality ?? item.name ?? query,
                                       latitude: place.coordinate.latitude, longitude: place.coordinate.longitude,
                                       timeZoneIdentifier: place.timeZone?.identifier, region: place.administrativeArea,
                                       country: place.country, countryCode: place.isoCountryCode)
            }
        }
        var seen = Set<String>()
        let unique = results.filter { seen.insert($0.id).inserted }
        for place in unique { locations[place.id] = place }
        persistLocations()
        return unique
    }
    func refresh(_ place: WeatherLocation, force: Bool = false) async {
        guard !loading.contains(place.id) else { return }
        loading.insert(place.id); defer { loading.remove(place.id) }
        if force { lastManualRefresh[place.id] = nil }
        if !force, let saved = cache[place.id], saved.hourly != nil, saved.daily != nil, (0..<1800).contains(Date().timeIntervalSince(saved.fetchedAt)), errors[place.id] == nil { return }
        guard !isOffline() else { errors[place.id] = "Offline · fresh weather needs internet."; return }
        do {
            let next = try await fetchForecast(place)
            storeForecast(next, for: place, manuallyRefreshed: force)
        } catch { errors[place.id] = "Weather update failed. Check internet and WeatherKit access." }
    }
    private func fetchForecast(_ place: WeatherLocation) async throws -> CachedWeather {
        if let forecastFetch { return try await forecastFetch(place) }
        let weather = try await service.weather(for: place.location)
        let current = weather.currentWeather
        let day = weather.dailyForecast.forecast.first
        return CachedWeather(fetchedAt: Date(), observedAt: current.date, celsius: current.temperature.converted(to: .celsius).value, high: day?.highTemperature.converted(to: .celsius).value, low: day?.lowTemperature.converted(to: .celsius).value, condition: current.condition.description, symbol: current.symbolName,
            hourly: Array(weather.hourlyForecast.forecast.filter { $0.date >= Date().addingTimeInterval(-3600) }.prefix(24)).map {
                CachedWeatherHour(date: $0.date, celsius: $0.temperature.converted(to: .celsius).value, symbol: $0.symbolName, condition: $0.condition.description, precipitationChance: $0.precipitationChance)
            },
            daily: Array(weather.dailyForecast.forecast.prefix(7)).map {
                CachedWeatherDay(date: $0.date, high: $0.highTemperature.converted(to: .celsius).value, low: $0.lowTemperature.converted(to: .celsius).value, symbol: $0.symbolName, condition: $0.condition.description, precipitationChance: $0.precipitationChance)
            }, timeZoneIdentifier: place.timeZoneIdentifier)
    }
    func storeForecast(_ forecast: CachedWeather, for place: WeatherLocation, manuallyRefreshed: Bool) {
        cache[place.id] = forecast; errors[place.id] = nil
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(cache).write(to: directory.appendingPathComponent("forecasts.json"), options: [.atomic, .completeFileProtection])
            cacheWriteFailures.removeAll()
        } catch { cacheWriteFailures.insert(place.id) }
        if manuallyRefreshed { lastManualRefresh[place.id] = forecast.fetchedAt }
    }
    func isSavedForOffline(_ place: WeatherLocation) -> Bool {
        cache[place.id] != nil && !locationCacheWriteFailed && !cacheWriteFailures.contains(place.id)
    }
    func status(for place: WeatherLocation, now: Date = Date(), offline: Bool) -> String {
        guard let saved = cache[place.id] else { return offline ? "Offline · no saved forecast" : "No saved forecast · refresh while connected" }
        if !isSavedForOffline(place) { return "Updated for this session · could not save for offline use" }
        if offline { return now.timeIntervalSince(saved.fetchedAt) < 0 || now.timeIntervalSince(saved.fetchedAt) >= 1800 ? "Offline · older forecast; refresh when connected" : "Offline · recently saved forecast" }
        if errors[place.id] != nil { return "Refresh failed · cached forecast" }
        if now.timeIntervalSince(saved.fetchedAt) < 0 || now.timeIntervalSince(saved.fetchedAt) >= 1800 { return "Cached forecast · refresh for current weather" }
        return "Recently updated forecast"
    }
    private static let regionCodes: [String: String] = {
        let english = Locale(identifier: "en_US")
        var codes = ["usa": "US", "uk": "GB", "uae": "AE", "turkey": "TR"]
        for region in Locale.Region.isoRegions {
            if let name = english.localizedString(forRegionCode: region.identifier) {
                codes[name.lowercased()] = region.identifier
            }
        }
        return codes
    }()

    static func bestMatch(for city: City, in matches: [WeatherLocation]) -> WeatherLocation? {
        let expectedCode = regionCodes[city.country.lowercased()] ?? city.country.uppercased()
        let names = [city.name] + (city.aliases ?? [])
        var best: WeatherLocation?
        var highest = 0
        for place in matches {
            let sameZone = place.timeZoneIdentifier == city.timeZoneID
            let code = place.countryCode ?? place.country.flatMap { regionCodes[$0.lowercased()] }
            if let code, code != expectedCode,
               !(city.cityState == true && sameZone) { continue }
            guard names.contains(where: {
                $0.compare(place.name, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]) == .orderedSame
            }) else { continue }
            var score = sameZone ? 2 : 1
            if expectedCode == "US", let state = city.region, let candidate = place.region {
                guard CitySearch.usStateName(for: state).caseInsensitiveCompare(CitySearch.usStateName(for: candidate)) == .orderedSame else { continue }
                score += 2
            }
            if code == expectedCode { score += 1 }
            if score > highest { highest = score; best = place }
        }
        return best
    }

    static func savedLocations(matching query: String, in values: [WeatherLocation]) -> [WeatherLocation] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var seen = Set<String>()
        return values.filter {
            (query.isEmpty || $0.fullLabel.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil) && seen.insert($0.id).inserted
        }.sorted { $0.fullLabel.localizedStandardCompare($1.fullLabel) == .orderedAscending }
    }
    private func persistLocations() {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try JSONEncoder().encode(locations).write(to: directory.appendingPathComponent("locations.json"), options: [.atomic, .completeFileProtection])
            locationCacheWriteFailed = false
        } catch {
            // Live results remain usable even when storage is full or protected.
            locationCacheWriteFailed = true
        }
    }
}

struct CachedWeatherHour: Codable, Identifiable {
    var id: Date { date }
    let date: Date
    let celsius: Double
    let symbol: String
    let condition: String
    let precipitationChance: Double
}
struct CachedWeatherDay: Codable, Identifiable {
    var id: Date { date }
    let date: Date
    let high: Double
    let low: Double
    let symbol: String
    let condition: String
    let precipitationChance: Double
}


#if DEBUG
extension TripWeatherStore {
    func installTutorialWeather(for city: City, celsius: Double) {
        let place = WeatherLocation(name: city.name, latitude: city.name == "Tokyo" ? 35.68 : 34.05, longitude: city.name == "Tokyo" ? 139.69 : -118.24, timeZoneIdentifier: city.timeZoneID)
        locations[city.id] = place
        cache[place.id] = CachedWeather(fetchedAt: Date(), observedAt: Date(), celsius: celsius, high: celsius + 3, low: celsius - 5, condition: "Clear", symbol: "sun.max.fill", hourly: [], daily: [], timeZoneIdentifier: city.timeZoneID)
    }
}
#endif
