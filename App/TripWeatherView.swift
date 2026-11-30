import SwiftUI

private struct TripWeatherSymbol: View {
    let symbol: String
    var size: CGFloat = 18
    private var snow: Bool { symbol.contains("snow") || symbol.contains("sleet") || symbol.contains("hail") }
    private var tint: Color {
        if snow { return .white }
        if symbol.contains("rain") || symbol.contains("drizzle") || symbol.contains("drop") { return .blue }
        if symbol.contains("bolt") { return .orange }
        if symbol.contains("sun") { return .yellow }
        if symbol.contains("moon") || symbol.contains("star") { return .indigo }
        return .gray
    }
    var body: some View {
        Image(systemName: symbol)
            .symbolRenderingMode(.palette).foregroundStyle(tint, tint.opacity(0.75), tint)
            .font(.system(size: size))
            .padding(snow ? 3 : 0)
            .background { if snow { RoundedRectangle(cornerRadius: 5).fill(Color.blue.opacity(0.65)) } }
            .accessibilityHidden(true)
    }
}

struct TripWeatherCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var weather: TripWeatherStore
    @ObservedObject private var connection = TripConnectionStore.shared
    let home: City?
    let destination: City?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                NavigationLink { TripWeatherSearchView(home: home, destination: destination) } label: {
                    HStack(spacing: 4) {
                        Text("Weather").font(.headline)
                        Text("View forecast").font(.subheadline.weight(.semibold)).foregroundStyle(.blue)
                    }
                }.buttonStyle(.plain).accessibilityLabel("View forecast")
                Spacer(minLength: 4)
            }
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))) { column("Home", city: home); column("Destination", city: destination) }
            HStack { Spacer(); WeatherCreditView() }.padding(.top, 2)
        }.tripPanel()
        .task(id: home?.id) { if let home { await weather.load(city: home) } }
        .task(id: destination?.id) { if let destination { await weather.load(city: destination) } }
    }
    private func column(_ role: String, city: City?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(city?.name ?? "Choose city").font(.headline).lineLimit(1).minimumScaleFactor(0.9)
                Spacer(minLength: 0)
                if let city {
                    Button { Task { await weather.load(city: city, force: true) } } label: {
                        Image(systemName: "arrow.clockwise").font(.subheadline).frame(width: 44, height: 44).contentShape(Rectangle())
                    }.disabled(weather.loading.contains(city.id)).accessibilityLabel("Refresh \(role) weather")
                }
            }
            if let city {
                let place = weather.locations[city.id]
                if let place, let result = weather.cache[place.id] {
                    HStack(spacing: 6) { TripWeatherSymbol(symbol: result.symbol); Text(result.temperatures(result.celsius)) }.font(.subheadline)
                    Text(result.condition).font(.subheadline)
                    TripRefreshStamp(success: weather.lastManualRefresh[place.id], fallback: "Last fetched \(result.fetchedAt.formatted(date: .abbreviated, time: .shortened))").font(.footnote)
                    TripVisibleTimeline(interval: 60) { context in
                        Text(weather.status(for: place, now: context.date, offline: connection.isOffline)).font(.footnote).foregroundStyle(.secondary)
                    }
                } else if weather.loading.contains(city.id) { ProgressView() }
                else { Text(connection.isOffline ? "Offline · no saved weather" : "Unavailable · tap refresh").font(.subheadline).foregroundStyle(.secondary) }
            } else { Text("Select your home city above.").font(.subheadline) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
struct WeatherCreditView: View {
    @EnvironmentObject private var weather: TripWeatherStore
    @ObservedObject private var connection = TripConnectionStore.shared
    var body: some View {
        Link(destination: weather.credit.legalURL) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { brand; Text("Weather data sources").font(.subheadline) }
                VStack(alignment: .leading, spacing: 4) { brand; Text("Weather data sources").font(.subheadline) }
            }.frame(minHeight: 44, alignment: .leading)
        }
        .accessibilityLabel("Apple Weather. Weather data sources")
        .accessibilityHint("Open Apple’s weather attribution and third-party sources")
        .task { await weather.loadAttribution() }
        .onChange(of: connection.isOffline) { _, offline in
            if !offline { Task { await weather.loadAttribution() } }
        }
    }
    private var brand: some View {
        Image("AppleWeatherMark").renderingMode(.original).resizable()
            .scaledToFit().frame(width: 90, height: 20).accessibilityHidden(true)
    }
}

struct CompactHomeWeather: View {
    @ScaledMetric(relativeTo: .largeTitle) private var temperatureSize: CGFloat = 38
    @EnvironmentObject private var weather: TripWeatherStore
    @ObservedObject private var connection = TripConnectionStore.shared
    var active = true
    let home: City?
    let destination: City?
    let open: () -> Void
    // A single destination forecast keeps attribution readable without crowding Home.
    private var city: City? { destination ?? home }
    var body: some View {
        ViewThatFits(in: .vertical) {
            card(compact: false).fixedSize(horizontal: false, vertical: true)
            card(compact: true)
        }
        // Keep loading outside the size alternatives so a layout change cannot
        // replace the forecast with a shortcut or cancel its only load task.
        .task(id: requestID) {
            guard active, let city else { return }
            await weather.load(city: city)
        }
    }
    private var requestID: String { "\(city?.id ?? "none")|\(active)|\(connection.isOffline)" }
    private func card(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 4) {
            Button(action: open) {
                VStack(alignment: .leading, spacing: compact ? 2 : 4) {
                    HStack {
                        Text("Weather").font(.headline)
                        Spacer(minLength: 8)
                        Text("View forecast").font(.subheadline.weight(.semibold)).foregroundStyle(.blue)
                    }
                    if let city, let place = weather.locations[city.id], let forecast = weather.cache[place.id] {
                        HStack(spacing: 8) {
                            Text(city.name).font(compact ? .headline : .title2.weight(.bold)).lineLimit(1)
                            Spacer(minLength: 0)
                            TripWeatherSymbol(symbol: forecast.symbol, size: compact ? 22 : 28)
                        }
                        Text(forecast.temperatures(forecast.celsius))
                            .font(.system(size: compact ? min(temperatureSize, 32) : temperatureSize, weight: .bold))
                            .monospacedDigit().fixedSize(horizontal: false, vertical: true)
                        TripVisibleTimeline(interval: 60, enabled: active) { context in
                            Text(forecast.condition + " · " + weather.status(for: place, now: context.date, offline: connection.isOffline))
                                .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                                .accessibilityLabel(forecast.condition + ". " + weather.status(for: place, now: context.date, offline: connection.isOffline) + ". Fetched " + forecast.fetchedAt.formatted(date: .abbreviated, time: .shortened))
                        }
                    } else {
                        if let city { Text(city.name).font(.title2.weight(.bold)).lineLimit(1) }
                        if isLoading { ProgressView("Loading weather…").font(.subheadline) }
                        else {
                            Text(emptyMessage).font(.subheadline).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }.buttonStyle(.plain).accessibilityHint("View hourly and daily forecasts")
            WeatherCreditView()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private var isLoading: Bool {
        guard let city else { return false }
        return weather.loading.contains(city.id) || weather.locations[city.id].map { weather.loading.contains($0.id) } == true
    }
    private var emptyMessage: String {
        guard let city else { return "Choose a city to see weather." }
        if connection.isOffline { return "Offline · no saved forecast" }
        if weather.errors[city.id] != nil || weather.locations[city.id].map({ weather.errors[$0.id] != nil }) == true {
            return "Weather unavailable · open forecast to retry"
        }
        return "Open forecast to load weather"
    }

}

struct TripWeatherSearchView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @EnvironmentObject private var weather: TripWeatherStore
    @ObservedObject private var connection = TripConnectionStore.shared
    var home: City? = nil
    var destination: City? = nil
    @State private var query = ""
    @State private var matches: [WeatherLocation] = []
    @State private var selected: WeatherLocation?
    @State private var message = ""
    @State private var busy = false
    @State private var period: WeatherForecastPeriod = .hourly
    @StateObject private var request = TripRequestScope()
    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    TextField(connection.isOffline ? "Search saved locations" : "Search any city", text: $query).textFieldStyle(.roundedBorder).onSubmit { search() }
                    Button { search() } label: { Image(systemName: "magnifyingglass").frame(width: 44, height: 44) }
                        .buttonStyle(.bordered).disabled(query.trimmingCharacters(in: .whitespaces).isEmpty || busy).accessibilityLabel("Search weather locations")
                }
                if home != nil || destination != nil {
                    HStack {
                        if let home { cityButton(home) }
                        if let destination, destination.id != home?.id { cityButton(destination) }
                    }
                }
                if busy { ProgressView("Finding city…") }
                if let selected {
                    TripVisibleTimeline(interval: 60) { context in forecast(selected, now: context.date) }
                }
                else {
                    ForEach(matches) { place in
                        Button { choose(place) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(place.name)
                                    if !place.subtitle.isEmpty { Text(place.subtitle).font(.subheadline).foregroundStyle(.secondary) }
                                }
                                Spacer()
                                Image(systemName: "chevron.right").accessibilityHidden(true)
                            }.frame(minHeight: 44)
                        }.buttonStyle(.plain)
                    }
                }
                if !message.isEmpty { Text(message).font(.subheadline).foregroundStyle(.secondary) }
            }.padding(12)
        }.scrollBounceBehavior(.basedOnSize).navigationTitle("Weather").navigationBarTitleDisplayMode(.inline)
        .task {
            if selected == nil, matches.isEmpty, query.isEmpty, let city = destination ?? home { loadCity(city) }
        }
        .onDisappear { request.cancel(); busy = false }
    }
    private func cityButton(_ city: City) -> some View {
        let isSelected = selected != nil && selected?.id == weather.locations[city.id]?.id
        let sameName = home != nil && destination != nil && home?.name == destination?.name && home?.id != destination?.id
        return Button { loadCity(city) } label: {
            Text(sameName ? city.shortLabel : city.name).frame(maxWidth: .infinity, minHeight: 44)
        }.buttonStyle(.bordered).tint(isSelected ? .blue : .gray)
            .accessibilityLabel(city.label)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
    private func forecast(_ place: WeatherLocation, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(place.name).font(.title3.weight(.bold))
                    if !place.subtitle.isEmpty { Text(place.subtitle).font(.subheadline).foregroundStyle(.secondary) }
                }
                Spacer()
                Button { refreshSelected(place) } label: {
                    if weather.loading.contains(place.id) { ProgressView().frame(width: 44, height: 44) }
                    else { Image(systemName: "arrow.clockwise").frame(width: 44, height: 44) }
                }.disabled(weather.loading.contains(place.id)).accessibilityLabel("Refresh weather")
            }
            WeatherCreditView()
            if let result = weather.cache[place.id] {
                HStack {
                    TripWeatherSymbol(symbol: result.symbol, size: 32)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(result.temperatures(result.celsius)).font(.title2.weight(.semibold))
                        Text(result.condition).font(.subheadline)
                    }
                    Spacer()
                }
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        TripRefreshStamp(success: weather.lastManualRefresh[place.id], fallback: "Last fetched " + result.fetchedAt.formatted(date: .abbreviated, time: .shortened))
                        Text(weather.status(for: place, now: now, offline: connection.isOffline))
                    }.font(.footnote).foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                }
                forecastPicker
                Text(result.timeZoneIdentifier.flatMap(TimeZone.init(identifier:)) != nil ? "\(place.name) local time" : "Forecast times shown in UTC")
                    .font(.footnote).foregroundStyle(.secondary)
                if period == .hourly { hourly(result, now: now) } else { daily(result, now: now) }
            } else if weather.loading.contains(place.id) { ProgressView("Loading forecast…") }
            else { Text(connection.isOffline ? "Offline · no saved forecast for this city" : "Forecast unavailable. Try refresh.").font(.subheadline) }
        }.tripPanel()
    }
    @ViewBuilder
    private var forecastPicker: some View {
        if typeSize >= .xxxLarge {
            Picker("Forecast period", selection: $period) {
                ForEach(WeatherForecastPeriod.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.menu).font(.body)
        } else {
            ViewThatFits(in: .horizontal) {
                Picker("Forecast period", selection: $period) {
                    ForEach(WeatherForecastPeriod.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).fixedSize(horizontal: true, vertical: false)
                Picker("Forecast period", selection: $period) {
                    ForEach(WeatherForecastPeriod.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.menu).font(.body)
            }
        }
    }
    private func hourly(_ result: CachedWeather, now: Date) -> some View {
        let hours = result.upcomingHours(now: now)
        return LazyVStack(spacing: 10) {
            if !hours.isEmpty { precipitationHeading }
            ForEach(hours) { hour in
                Group {
                    if typeSize.isAccessibilitySize { hourlyRow(hour, result: result, stacked: true) }
                    else {
                        ViewThatFits(in: .horizontal) {
                            hourlyRow(hour, result: result, stacked: false).fixedSize(horizontal: true, vertical: true)
                            hourlyRow(hour, result: result, stacked: true)
                        }
                    }
                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            if hours.isEmpty { Text("No upcoming hourly forecast saved. Refresh when connected.").font(.subheadline).foregroundStyle(.secondary) }
        }
    }
    private func hourlyRow(_ hour: CachedWeatherHour, result: CachedWeather, stacked: Bool) -> some View {
        let chance = CachedWeather.precipitationPercent(hour.precipitationChance)
        let time = hour.date.formatted(forecastDateStyle(result).weekday(.abbreviated).hour().minute())
        return (stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 10))) {
            Text(time).font(.body).frame(minWidth: 75, alignment: .leading)
            TripWeatherSymbol(symbol: hour.symbol).frame(width: 30)
            Text(result.temperatures(hour.celsius)).font(.body).monospacedDigit()
            Text(chance.map { "\($0)%" } ?? "—")
                .font(.subheadline).foregroundStyle(.secondary)
        }.accessibilityElement(children: .ignore)
            .accessibilityLabel([time, hour.condition, result.temperatures(hour.celsius),
                                 chance.map { "\($0) percent chance of precipitation" } ?? "Chance of precipitation unavailable"].joined(separator: ", "))
    }
    private var precipitationHeading: some View {
        Text("Precipitation").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }
    private func daily(_ result: CachedWeather, now: Date) -> some View {
        let days = result.forecastDays(for: period, now: now)
        return VStack(spacing: 2) {
            if !days.isEmpty { precipitationHeading }
            ForEach(days) { day in
                Group {
                    if typeSize.isAccessibilitySize { dailyRow(day, result: result, stacked: true) }
                    else {
                        ViewThatFits(in: .horizontal) {
                            dailyRow(day, result: result, stacked: false).fixedSize(horizontal: true, vertical: true)
                            dailyRow(day, result: result, stacked: true)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            if days.isEmpty { Text("No forecast saved for this period. Refresh when connected.").font(.subheadline).foregroundStyle(.secondary) }
        }
    }
    private func dailyRow(_ day: CachedWeatherDay, result: CachedWeather, stacked: Bool) -> some View {
        let chance = CachedWeather.precipitationPercent(day.precipitationChance)
        let style = forecastDateStyle(result)
        let label = [day.date.formatted(style.weekday(.wide).month(.wide).day()), day.condition,
                     "high " + result.temperatures(day.high), "low " + result.temperatures(day.low),
                     chance.map { "precipitation chance \($0) percent" } ?? "precipitation chance unavailable"].joined(separator: ", ")
        return (stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))) {
                    Text(day.date.formatted(style.weekday(.abbreviated).day())).font(.subheadline).frame(minWidth: 55, alignment: .leading)
                    TripWeatherSymbol(symbol: day.symbol).frame(width: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("H " + result.temperatures(day.high))
                        Text("L " + result.temperatures(day.low)).foregroundStyle(.secondary)
                    }.font(.subheadline).monospacedDigit()
                    Text(chance.map { "\($0)%" } ?? "—").font(.subheadline).foregroundStyle(.secondary)
                }.frame(minHeight: 32).accessibilityElement(children: .combine)
                    .accessibilityLabel(label)
    }
    private func forecastDateStyle(_ result: CachedWeather) -> Date.FormatStyle {
        Date.FormatStyle(timeZone: result.timeZoneIdentifier.flatMap(TimeZone.init(identifier:)) ?? .gmt)
    }
    private func refreshSelected(_ place: WeatherLocation) {
        guard !weather.loading.contains(place.id) else { return }
        message = ""
        request.run { revision in
            await weather.refresh(place, force: true)
            guard request.accepts(revision), selected?.id == place.id else { return }
            message = weather.errors[place.id] ?? ""
        }
    }
    private func loadCity(_ city: City) {
        selected = nil; matches = []; message = ""; busy = true
        request.run { revision in
            await weather.load(city: city)
            guard request.accepts(revision) else { return }
            busy = false
            if let place = weather.locations[city.id], weather.errors[city.id] == nil { selected = place }
            else { message = weather.errors[city.id] ?? "Couldn’t find this city." }
        }
    }
    private func choose(_ place: WeatherLocation) {
        selected = place; message = ""; busy = false
        request.run { revision in
            await weather.refresh(place)
            guard request.accepts(revision) else { return }
            message = weather.errors[place.id] ?? ""
        }
    }
    private func search() {
        let requested = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !requested.isEmpty else { return }
        selected = nil; matches = []; busy = true; message = ""
        request.run { revision in
            do {
                let found = try await weather.search(requested)
                guard request.accepts(revision) else { return }
                matches = found
                if found.isEmpty { message = connection.isOffline ? "Offline · no saved locations match. Search new cities while connected." : "No locations found." }
            } catch {
                guard request.accepts(revision) else { return }
                message = "Location search needs an internet connection."
            }
            busy = false
        }
    }
}
