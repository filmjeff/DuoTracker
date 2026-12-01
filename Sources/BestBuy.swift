import Foundation

/// Best Buy's official Products/Stores API (developer.bestbuy.com). Needs the user's own free API key.
/// Limits: 5 calls per second, 50,000 per day.
enum BestBuy {
    static let keyPage = URL(string: "https://developer.bestbuy.com/")!

    struct Product {
        let sku: Int
        let storage: String
        let color: String
        let carrier: String?
        let onlineAvailable: Bool
        let url: URL?
    }

    /// Finds every iPhone Duo phone Best Buy lists (one SKU per storage, colour and carrier).
    static func catalogURL(key: String) -> URL {
        URL(string: "https://api.bestbuy.com/v1/products(manufacturer=Apple&search=iPhone&search=Duo)"
            + "?format=json&pageSize=100&show=sku,name,onlineAvailability,url&apiKey=\(key)")!
    }

    /// Stores near a ZIP that have this SKU in stock (Best Buy returns only stores with stock, within 250 miles).
    static func storesURL(sku: Int, zip: String, key: String) -> URL {
        URL(string: "https://api.bestbuy.com/v1/products/\(sku)/stores.json?postalCode=\(zip)&apiKey=\(key)")!
    }

    struct BadResponse: LocalizedError {
        var errorDescription: String? { "Best Buy's reply wasn't in the expected format." }
    }

    static func parseCatalog(data: Data) throws -> [Product] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let products = root["products"] as? [[String: Any]] else { throw BadResponse() }
        return products.compactMap { item -> Product? in
            // e.g. "Apple - iPhone Duo 256GB - Star White (AT&T)". Cases and accessories have no storage size.
            guard let sku = (item["sku"] as? NSNumber)?.intValue, let name = item["name"] as? String,
                  name.localizedCaseInsensitiveContains("iPhone Duo"),
                  let storage = name.range(of: #"\b\d+\s?(GB|TB)\b"#, options: .regularExpression).map({ String(name[$0]) }),
                  let color = Options.colors.first(where: { name.localizedCaseInsensitiveContains($0) }) else { return nil }
            let carrier = name.range(of: #"\(([^)]+)\)\s*$"#, options: .regularExpression)
                .map { name[$0].trimmingCharacters(in: CharacterSet(charactersIn: "() ")) }
            var link = (item["url"] as? String).flatMap(URL.init(string:))
            if link?.scheme != "https" || !(link?.host?.hasSuffix("bestbuy.com") ?? false) { link = nil }
            return Product(sku: sku, storage: storage.replacingOccurrences(of: " ", with: "").uppercased(), color: color,
                           carrier: carrier, onlineAvailable: (item["onlineAvailability"] as? Bool) ?? false, url: link)
        }
    }

    struct StoreHit {
        let id: String, name: String, city: String
        let miles: Double?
        let lowStock: Bool
    }

    static func parseStores(data: Data) throws -> [StoreHit] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let stores = root["stores"] as? [[String: Any]] else { throw BadResponse() }
        return stores.compactMap { store -> StoreHit? in
            let id = (store["storeID"] as? String) ?? (store["storeID"] as? NSNumber)?.stringValue
            guard let id, let name = store["name"] as? String else { return nil }
            let city = [store["city"] as? String, store["state"] as? String].compactMap { $0 }.joined(separator: ", ")
            return StoreHit(id: id, name: name, city: city,
                            miles: (store["distance"] as? NSNumber)?.doubleValue,
                            lowStock: (store["lowStock"] as? Bool) ?? false)
        }
    }

    /// Folds per-SKU answers into one entry per store, nearest first.
    static func combine(_ results: [(product: Product, stores: [StoreHit])]) -> [StoreStock] {
        var byStore: [String: (hit: StoreHit, configs: [StockConfig])] = [:]
        for (product, stores) in results {
            for hit in stores {
                let variant = [product.carrier, hit.lowStock ? "low stock" : nil].compactMap { $0 }.joined(separator: ", ")
                let config = StockConfig(storage: product.storage, color: product.color,
                                         buyURL: product.url, variant: variant.isEmpty ? nil : variant)
                byStore[hit.id, default: (hit, [])].configs.append(config)
            }
        }
        return byStore.values.map { entry in
            StoreStock(id: "BBY-\(entry.hit.id)", name: entry.hit.name, city: entry.hit.city, inStock: true,
                       configs: entry.configs, note: "", checkedAt: Date(), latitude: nil, longitude: nil,
                       reportedMiles: entry.hit.miles, retailer: "Best Buy")
        }
        .sorted { ($0.reportedMiles ?? .infinity) < ($1.reportedMiles ?? .infinity) }
    }
}
