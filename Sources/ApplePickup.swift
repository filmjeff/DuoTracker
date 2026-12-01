import Foundation

/// Apple's own pickup lookup: one plain request returns the Apple Stores nearest a postal code
/// with pickup status for each part number. Undocumented, so it may change without notice.
enum ApplePickup {
    /// One iPhone Duo model as sold in a given country (part numbers differ by country).
    struct Model: Hashable {
        let part: String      // e.g. "MK1E4LL/A" (US), "MK2D4ZD/A" (Germany)
        let storage: String
        let color: String
    }

    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// Reads the country's models out of its iPhone Duo buy page. Apple embeds each one as
    /// {"partNumber":"…","price":{…},"category":"iphone","name":"iPhone Duo 256GB Star White"}, in English everywhere.
    static func parseCatalog(html: String) -> [Model] {
        let pattern = #""partNumber":"([A-Z0-9]+/[A-Z])","price":\{[^{}]*\},"category":"iphone","name":"iPhone.Duo.(\d+).?(GB|TB).([^"]+)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = html as NSString
        var seen: Set<String> = [], models: [Model] = []
        for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let part = ns.substring(with: match.range(at: 1))
            guard seen.insert(part).inserted else { continue }
            let color = ns.substring(with: match.range(at: 4)).replacingOccurrences(of: "\u{00a0}", with: " ")
            models.append(Model(part: part, storage: ns.substring(with: match.range(at: 2)) + ns.substring(with: match.range(at: 3)),
                                color: Options.colors.first { $0.caseInsensitiveCompare(color) == .orderedSame } ?? color))
        }
        return models
    }

    static func requestURL(country: Country, postal: String, models: [Model]) -> URL? {
        var parts = URLComponents(string: "https://www.apple.com\(country.applePath)/shop/retail/pickup-message")
        parts?.queryItems = [URLQueryItem(name: "pl", value: "true"), URLQueryItem(name: "location", value: postal)]
            + models.enumerated().map { URLQueryItem(name: "parts.\($0.offset)", value: $0.element.part) }
        return parts?.url
    }

    /// Apple's own delivery estimate for ordering online, per model.
    static func deliveryURL(country: Country, postal: String, models: [Model]) -> URL? {
        var parts = URLComponents(string: "https://www.apple.com\(country.applePath)/shop/delivery-message")
        parts?.queryItems = [URLQueryItem(name: "mt", value: "regular"), URLQueryItem(name: "location", value: postal)]
            + models.enumerated().map { URLQueryItem(name: "parts.\($0.offset)", value: $0.element.part) }
        return parts?.url
    }

    /// Part number → Apple's delivery wording, e.g. "Dec 15 – Dec 22" (in the store's own language).
    static func parseDelivery(data: Data) throws -> [String: String] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let body = root["body"] as? [String: Any], let content = body["content"] as? [String: Any],
              let message = content["deliveryMessage"] as? [String: Any] else {
            throw Failure(message: "Apple's delivery reply wasn't in the expected format.")
        }
        var result: [String: String] = [:]
        for (part, value) in message {
            guard let regular = (value as? [String: Any])?["regular"] as? [String: Any],
                  let options = regular["deliveryOptions"] as? [[String: Any]],
                  let date = options.first?["date"] as? String, !date.isEmpty else { continue }
            result[part] = date
        }
        return result
    }

    /// Carrier choices on Apple's US buy page, as (name shown, URL ending).
    static let carriers: [(name: String, slug: String)] = [
        ("AT&T", "att"), ("Verizon", "verizon"), ("T-Mobile", "t-mobile"), ("Unlocked", "unlocked"),
    ]

    /// US only: Apple's page for one exact model with storage, colour and carrier already selected.
    static func usBuyURL(storage: String, color: String, carrier: String) -> URL? {
        let carrier = carriers.contains { $0.slug == carrier } ? carrier : "unlocked"
        let slug = "7.6-inch-display-\(storage.lowercased())-\(color.lowercased().replacingOccurrences(of: " ", with: "-"))-\(carrier)"
        return URL(string: "https://www.apple.com/shop/buy-iphone/iphone-duo/\(slug)")
    }

    /// Any country: Apple redirects this to the buy page with that model selected.
    static func productURL(country: Country, part: String) -> URL? {
        URL(string: "https://www.apple.com\(country.applePath)/shop/product/\(part)")
    }

    /// Stores come back nearest first.
    static func parse(data: Data, models: [Model]) throws -> [StoreStock] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let body = root["body"] as? [String: Any],
              let stores = body["stores"] as? [[String: Any]] else {
            throw Failure(message: "Apple's reply wasn't in the expected format.")
        }
        let now = Date()
        return stores.compactMap { store -> StoreStock? in
            guard let number = store["storeNumber"] as? String, let name = store["storeName"] as? String else { return nil }
            let availability = store["partsAvailability"] as? [String: [String: Any]] ?? [:]
            let configs = models.compactMap { model -> StockConfig? in
                guard (availability[model.part]?["pickupDisplay"] as? String) == "available" else { return nil }
                return StockConfig(storage: model.storage, color: model.color, buyURL: nil, part: model.part)
            }
            let city = [store["city"] as? String, store["state"] as? String].compactMap { $0 }.joined(separator: ", ")
            // Apple reports distance in the country's own unit; keep miles internally.
            var miles = (store["storedistance"] as? NSNumber)?.doubleValue
            if let value = miles, (store["storeDistanceWithUnit"] as? String)?.hasSuffix("km") == true { miles = value / 1.609344 }
            return StoreStock(id: number, name: name, city: city, inStock: !configs.isEmpty, configs: configs,
                              note: "", checkedAt: now,
                              latitude: (store["storelatitude"] as? NSNumber)?.doubleValue,
                              longitude: (store["storelongitude"] as? NSNumber)?.doubleValue,
                              reportedMiles: miles)
        }
    }
}
