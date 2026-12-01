import Foundation
import CoreLocation
import UserNotifications
import ServiceManagement

enum Options {
    static let storages = ["256GB", "512GB", "1TB", "2TB"]
    static let colors = ["Star White", "Night Sky"]
    static let intervals = [5, 10, 15, 30]          // minutes
    static let radii = [0, 25, 50, 100, 250]        // in the country's unit; 0 = anywhere in the country
}

enum Keys {
    static let zip = "zip", radius = "radius", interval = "interval", notify = "notify"
    static let storages = "storages", colors = "colors"
    static let bestBuyKey = "bestBuyKey", carrier = "carrier", country = "country"
}

/// A store that currently has at least one configuration the user wants.
struct Match: Identifiable {
    let store: StoreStock
    let configs: [StockConfig]
    let miles: Double?
    var id: String { store.id }
}

@MainActor
final class Tracker: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published var snapshot: Snapshot?
    @Published var lastChecked: Date?
    @Published var errorText: String?
    @Published var isLoading = false
    @Published var zipStatus: String?
    @Published var showSettings = false
    @Published var loginError: String?
    @Published var localStores: [StoreStock]?   // Apple's own answer for the ZIP, nearest first
    @Published var localError: String?
    @Published var delivery: [String: String] = [:]   // Apple part number → delivery estimate for ordering online
    @Published var bestBuyStores: [StoreStock]?  // Best Buy stores with stock near the ZIP
    @Published var bestBuyError: String?
    @Published var bestBuyOnline: String?        // e.g. "0 of 16 models orderable online"
    @Published private(set) var home: CLLocation?

    private let defaults = UserDefaults.standard
    private var loop: Task<Void, Never>?
    private var alreadyNotified: Set<String> = []
    private var geocodedZip = ""
    private var localZip = ""          // "country|postal code" the local list belongs to
    private var appleModels: [ApplePickup.Model] = []
    private var appleModelsCountry = ""
    private var appleModelsDate = Date.distantPast
    private var snapshotCountry = ""
    private var bestBuyCatalog: [BestBuy.Product] = []
    private var bestBuyCatalogDate = Date.distantPast
    private var bestBuyScope = ""

    private let quiet: Bool

    /// `quiet` is for the command-line self-check: one manual refresh, no timer, no notifications.
    init(quiet: Bool = false) {
        self.quiet = quiet
        super.init()
        defaults.register(defaults: [
            Keys.radius: 50, Keys.interval: 5, Keys.notify: true, Keys.carrier: "att", Keys.country: "us",
            Keys.storages: Options.storages.joined(separator: ","),
            Keys.colors: Options.colors.joined(separator: ","),
        ])
        guard !quiet else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        // Turn on start-at-login once, the first time the app runs from Applications.
        if !defaults.bool(forKey: "loginConfigured"), Bundle.main.bundlePath.hasPrefix("/Applications/") {
            defaults.set(true, forKey: "loginConfigured")
            setStartAtLogin(true)
        }
        restart()
        // Welcome splash, the first time the app is ever opened.
        if !defaults.bool(forKey: "welcomeShown") {
            defaults.set(true, forKey: "welcomeShown")
            DispatchQueue.main.async { [weak self] in
                Welcome.show { self?.showSettings = true }
            }
        }
    }

    // MARK: Settings

    var zip: String { defaults.string(forKey: Keys.zip) ?? "" }
    var radius: Int { defaults.integer(forKey: Keys.radius) }
    var country: Country { Country.find(defaults.string(forKey: Keys.country)) }
    private var radiusMiles: Double { country.usesKm ? Double(radius) / 1.609344 : Double(radius) }
    private var scope: String { "\(country.id)|\(validZip)" }

    /// A distance in the country's own unit, e.g. "4 mi" or "6 km".
    func distanceText(_ miles: Double) -> String {
        String(format: "%.0f %@", country.usesKm ? miles * 1.609344 : miles, country.unit)
    }
    private var wantedStorages: Set<String> { Set((defaults.string(forKey: Keys.storages) ?? "").split(separator: ",").map(String.init)) }
    private var wantedColors: Set<String> { Set((defaults.string(forKey: Keys.colors) ?? "").split(separator: ",").map(String.init)) }

    var startsAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    func setStartAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "Couldn't change the login item: \(error.localizedDescription)"
        }
        objectWillChange.send()
    }

    /// Call after any setting changes.
    func settingsChanged() {
        objectWillChange.send()
        Task {
            if scope != localZip { await refresh() }   // new country or postal code: ask Apple again
            await locateHome(); checkForNewStock()
        }
    }

    func restart() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                let minutes = max(5, UserDefaults.standard.integer(forKey: Keys.interval))
                try? await Task.sleep(nanoseconds: UInt64(minutes) * 60 * 1_000_000_000)
            }
        }
    }

    // MARK: Results

    /// The postal code if it is usable, otherwise "".
    var validZip: String {
        let zip = self.zip.trimmingCharacters(in: .whitespaces)
        if country.id == "us" { return zip.count == 5 && zip.allSatisfy(\.isNumber) ? zip : "" }
        let allowed = zip.allSatisfy { $0.isLetter || $0.isNumber || $0 == " " || $0 == "-" }
        return (2...12).contains(zip.count) && allowed ? zip : ""
    }

    private func match(_ store: StoreStock) -> Match {
        let storages = wantedStorages, colors = wantedColors
        var miles = store.reportedMiles
        if miles == nil, let home, let lat = store.latitude, let lng = store.longitude {
            miles = home.distance(from: CLLocation(latitude: lat, longitude: lng)) / 1609.344
        }
        return Match(store: store, configs: store.configs.filter { storages.contains($0.storage) && colors.contains($0.color) }, miles: miles)
    }

    /// Every Apple Store near the ZIP (inside the radius), straight from Apple, nearest first.
    /// `configs` is empty for stores that have none of the wanted models.
    var local: [Match] {
        (localStores ?? []).map(match).filter { radius == 0 || ($0.miles ?? 0) <= radiusMiles }
    }
    var localInStock: [Match] { local.filter { !$0.configs.isEmpty } }
    var localWithout: [Match] { local.filter { $0.configs.isEmpty } }

    /// Stores anywhere else in the US with a wanted model, per the nationwide tracker page.
    var elsewhere: [Match] {
        let localIDs = Set(local.map(\.id))
        return (snapshot?.inStockStores ?? []).filter { !localIDs.contains($0.id) }.map(match)
            .filter { !$0.configs.isEmpty }
            .sorted { ($0.miles ?? .infinity, $0.store.name) < ($1.miles ?? .infinity, $1.store.name) }
    }

    /// Where a click on a model goes: for Apple, the buy page with storage, colour and the
    /// chosen carrier preselected; for other retailers, their own product page.
    func buyLink(_ config: StockConfig, at store: StoreStock) -> URL {
        if store.retailer == "Apple" {
            let country = self.country
            if country.id == "us" {
                let carrier = defaults.string(forKey: Keys.carrier) ?? "att"
                return ApplePickup.usBuyURL(storage: config.storage, color: config.color, carrier: carrier) ?? country.buyPage
            }
            return config.part.flatMap { ApplePickup.productURL(country: country, part: $0) } ?? config.buyURL ?? country.buyPage
        }
        return config.buyURL ?? Links.otherStores[1].url
    }

    /// Apple's online delivery estimates for the wanted models, grouped: one entry per distinct estimate.
    var deliveryLines: [(models: String, date: String)] {
        let storages = wantedStorages, colors = wantedColors
        let wanted = appleModels.filter { storages.contains($0.storage) && colors.contains($0.color) && delivery[$0.part] != nil }
        let dates = wanted.compactMap { delivery[$0.part] }
        var seen: Set<String> = []
        let unique = dates.filter { seen.insert($0).inserted }
        if unique.count == 1 { return [("", unique[0])] }
        return unique.map { date in
            (wanted.filter { delivery[$0.part] == date }.map { "\($0.storage) \($0.color)" }.joined(separator: ", "), date)
        }
    }

    var bestBuyKey: String { (defaults.string(forKey: Keys.bestBuyKey) ?? "").trimmingCharacters(in: .whitespaces) }

    /// Best Buy stores inside the radius that have a wanted model, nearest first.
    var bestBuy: [Match] {
        (bestBuyStores ?? []).map(match)
            .filter { !$0.configs.isEmpty && (radius == 0 || ($0.miles ?? 0) <= radiusMiles) }
    }

    /// What the menu bar counts and notifications fire for: local Apple and Best Buy stock,
    /// plus the rest of the US when the distance is "anywhere" or no ZIP is set.
    var matches: [Match] {
        localInStock + bestBuy + (validZip.isEmpty || radius == 0 ? elsewhere : [])
    }

    /// The page lists 24 stores at most; if more are in stock than it shows, say so.
    var listMayBeIncomplete: Bool {
        guard let snapshot, let total = snapshot.inStockTotal else { return false }
        return total > snapshot.inStockStores.count
    }

    // MARK: Fetching

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        await locateHome()
        await refreshLocal()
        await refreshBestBuy()
        let country = self.country
        if country.id != snapshotCountry { snapshot = nil; snapshotCountry = country.id }
        do {
            let data = try await fetch(country.trackerPage, from: "The nationwide stock page")
            snapshot = try TrackerParser.parse(html: String(decoding: data, as: UTF8.self))
            errorText = nil
        } catch {
            errorText = error.localizedDescription
        }
        lastChecked = Date()
        checkForNewStock()
    }

    /// Asks Apple directly about the stores nearest the postal code.
    private func refreshLocal() async {
        let country = self.country, zip = validZip
        if scope != localZip { localStores = nil; delivery = [:]; localZip = scope }
        guard !zip.isEmpty else { localError = nil; return }
        do {
            // Part numbers differ by country; read them from that country's buy page (rarely changes).
            if appleModelsCountry != country.id || Date().timeIntervalSince(appleModelsDate) > 6 * 3600 {
                let page = try await fetch(country.buyPage, from: "Apple")
                let models = ApplePickup.parseCatalog(html: String(decoding: page, as: UTF8.self))
                guard !models.isEmpty else {
                    throw ApplePickup.Failure(message: "Apple's \(country.name) store page lists no iPhone Duo models.")
                }
                appleModels = models; appleModelsCountry = country.id; appleModelsDate = Date()
            }
            guard let url = ApplePickup.requestURL(country: country, postal: zip, models: appleModels) else {
                throw ApplePickup.Failure(message: "That postal code can't be used.")
            }
            localStores = try ApplePickup.parse(data: try await fetch(url, from: "Apple"), models: appleModels)
            localError = nil
            // Delivery estimate for ordering online; if this one request fails, keep the last answer.
            if let url = ApplePickup.deliveryURL(country: country, postal: zip, models: appleModels),
               let data = try? await fetch(url, from: "Apple"), let dates = try? ApplePickup.parseDelivery(data: data), !dates.isEmpty {
                delivery = dates
            }
        } catch {
            // Keep the previous list; a failed check says nothing about stock.
            localError = "Local check failed: \(error.localizedDescription)" + (localStores == nil ? "" : " Showing the last good result.")
        }
    }

    /// Asks Best Buy's official API which nearby stores have each iPhone Duo SKU.
    private func refreshBestBuy() async {
        let key = bestBuyKey, zip = validZip
        if "\(key)|\(zip)" != bestBuyScope {
            bestBuyStores = nil; bestBuyOnline = nil; bestBuyScope = "\(key)|\(zip)"; bestBuyCatalogDate = .distantPast
        }
        guard country.id == "us" else { bestBuyStores = nil; bestBuyError = nil; return }   // Best Buy's API is US only
        guard !key.isEmpty, !zip.isEmpty, key.allSatisfy({ $0.isLetter || $0.isNumber }) else {
            bestBuyError = key.isEmpty || zip.isEmpty ? nil : "That doesn't look like a Best Buy API key."
            return
        }
        do {
            if Date().timeIntervalSince(bestBuyCatalogDate) > 6 * 3600 {   // SKU list rarely changes
                bestBuyCatalog = try BestBuy.parseCatalog(data: try await fetch(BestBuy.catalogURL(key: key), from: "Best Buy"))
                bestBuyCatalogDate = Date()
            }
            var results: [(product: BestBuy.Product, stores: [BestBuy.StoreHit])] = []
            for product in bestBuyCatalog.prefix(40) {
                try await Task.sleep(nanoseconds: 300_000_000)   // stay under 5 calls a second
                let data = try await fetch(BestBuy.storesURL(sku: product.sku, zip: zip, key: key), from: "Best Buy")
                results.append((product, try BestBuy.parseStores(data: data)))
            }
            bestBuyStores = BestBuy.combine(results)
            let online = bestBuyCatalog.filter(\.onlineAvailable).count
            bestBuyOnline = bestBuyCatalog.isEmpty ? "Best Buy's catalog lists no iPhone Duo models."
                                                   : "\(online) of \(bestBuyCatalog.count) models orderable online"
            bestBuyError = nil
        } catch {
            let hint = error.localizedDescription.contains("HTTP 403") ? " Check the API key (or the daily limit was reached)." : ""
            bestBuyError = "Best Buy check failed: \(error.localizedDescription)\(hint)"
        }
    }

    private func fetch(_ url: URL, from source: String) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("DuoTracker/1.0 (personal macOS menu bar app)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "\(source) answered with HTTP \(status)."])
        }
        return data
    }

    private func locateHome() async {
        let zip = self.zip.trimmingCharacters(in: .whitespaces)
        let country = self.country, key = "\(country.id)|\(zip)"
        guard key != geocodedZip else { return }
        guard !validZip.isEmpty else {
            home = nil; geocodedZip = key
            zipStatus = zip.isEmpty ? nil : (country.id == "us" ? "Enter a 5-digit ZIP" : "Enter a postal code")
            return
        }
        do {
            let places = try await CLGeocoder().geocodeAddressString("\(zip), \(country.name)")
            guard let place = places.first, let location = place.location else { throw CLError(.geocodeFoundNoResult) }
            home = location
            geocodedZip = key
            zipStatus = [place.locality, place.administrativeArea].compactMap { $0 }.joined(separator: ", ")
        } catch {
            home = nil
            zipStatus = "Couldn't place that code on a map"   // geocodedZip stays unset so the next refresh retries
        }
    }

    // MARK: Notifications

    private func checkForNewStock() {
        let current = matches
        var keys: Set<String> = []
        for match in current {
            let fresh = match.configs.filter { !alreadyNotified.contains("\(match.id)|\($0.label)") }
            match.configs.forEach { keys.insert("\(match.id)|\($0.label)") }
            guard !fresh.isEmpty, !quiet, defaults.bool(forKey: Keys.notify) else { continue }
            let content = UNMutableNotificationContent()
            content.title = "iPhone Duo at \(match.store.retailer) \(match.store.name)"
            let distance = match.miles.map { " · " + distanceText($0) } ?? ""
            content.body = fresh.map(\.label).joined(separator: ", ") + " — \(match.store.city)\(distance)"
            content.sound = .default
            if let config = fresh.first { content.userInfo = ["url": buyLink(config, at: match.store).absoluteString] }
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
        alreadyNotified = keys   // a store that sells out and restocks alerts again
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let link = response.notification.request.content.userInfo["url"] as? String
        await MainActor.run { Links.open(link.flatMap(URL.init(string:)) ?? Links.appleBuyPage) }
    }
}
