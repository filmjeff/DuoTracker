import Foundation

/// One colour/storage combination a store has for pickup.
struct StockConfig: Hashable {
    let storage: String   // "256GB", "1TB"
    let color: String     // "Star White", "Night Sky"
    let buyURL: URL?      // retailer page for this exact configuration
    var variant: String? = nil   // e.g. carrier at Best Buy
    var part: String? = nil      // Apple part number, when known

    var label: String { "\(storage) \(color)" + (variant.map { " (\($0))" } ?? "") }
}

struct StoreStock: Identifiable, Hashable {
    let id: String        // Apple store number, e.g. "R084"
    let name: String
    let city: String
    let inStock: Bool
    let configs: [StockConfig]
    let note: String      // "In stock since 6:02 PM" / "Last restock 7 hr. ago · …"
    let checkedAt: Date?
    let latitude: Double?
    let longitude: Double?
    var reportedMiles: Double? = nil   // distance from the ZIP, when the source gives one
    var retailer = "Apple"
}

struct Snapshot {
    let stores: [StoreStock]
    let inStockTotal: Int?    // stores in stock nationwide, per the page headline
    let storeTotal: Int?      // stores the tracker checks
    let shipDate: String?     // apple.com delivery estimate, e.g. "January 22, 2027"

    var inStockStores: [StoreStock] { stores.filter(\.inStock) }
}

enum ParseError: LocalizedError {
    case noStores
    var errorDescription: String? {
        "The stock page loaded but no stores could be read from it. Its layout has probably changed."
    }
}

/// Reads the public, server-rendered iPhone Duo page of instockradar.com.
enum TrackerParser {

    static func parse(html: String) throws -> Snapshot {
        var stores: [StoreStock] = []
        for card in groups(#"<article class="card( in)?"[^>]*data-id="([^"]+)"[^>]*>(.*?)</article>"#, html) {
            let body = card[3]
            guard let name = groups(#"<h3><a [^>]*>(.*?)</a>"#, body).first?[1] else { continue }
            let city = groups(#"<span class="sub"><bdi>(.*?)</bdi>"#, body).first?[1] ?? ""
            let configs = groups(#"<a class="cfg" href="([^"]+)"[^>]*>.*?<span>(.*?)</span>\s*<bdi>(.*?)</bdi>"#, body).map {
                StockConfig(storage: decode($0[2]).replacingOccurrences(of: " ", with: ""),
                            color: decode($0[3]),
                            buyURL: appleURL(decode($0[1])))
            }
            let note = groups(#"<div class="meta"><span>(.*?)</span>"#, body).first?[1] ?? ""
            let checked = groups(#"data-ck="(\d+)""#, body).first.flatMap { TimeInterval($0[1]) }
            let ll = groups(#"[?&;]ll=(-?[\d.]+),(-?[\d.]+)"#, body).first
            let hasStock = !card[1].isEmpty && !configs.isEmpty
            stores.append(StoreStock(id: card[2], name: decode(name), city: decode(city),
                                     inStock: hasStock, configs: configs, note: decode(note),
                                     checkedAt: checked.map(Date.init(timeIntervalSince1970:)),
                                     latitude: ll.flatMap { Double($0[1]) },
                                     longitude: ll.flatMap { Double($0[2]) }))
        }
        guard !stores.isEmpty else { throw ParseError.noStores }

        let totals = groups(#"in stock at (\d+) of (\d+) Apple Stores"#, html).first
        let ship = groups(#"ships ([A-Z][a-z]+ \d{1,2}, \d{4})"#, html).first?[1]
        return Snapshot(stores: stores,
                        inStockTotal: totals.flatMap { Int($0[1]) },
                        storeTotal: totals.flatMap { Int($0[2]) },
                        shipDate: ship)
    }

    /// Only ever hand back links that really point at apple.com.
    private static func appleURL(_ string: String) -> URL? {
        guard let url = URL(string: string), url.scheme == "https", url.host == "www.apple.com" else { return nil }
        return url
    }

    private static func groups(_ pattern: String, _ text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { match in
            (0..<match.numberOfRanges).map { index in
                let range = match.range(at: index)
                return range.location == NSNotFound ? "" : ns.substring(with: range)
            }
        }
    }

    private static func decode(_ text: String) -> String {
        var out = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (entity, value) in ["&amp;": "&", "&#39;": "'", "&quot;": "\"", "&lt;": "<", "&gt;": ">", "&nbsp;": " "] {
            out = out.replacingOccurrences(of: entity, with: value)
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
