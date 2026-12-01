import Foundation

/// A country whose Apple online store the app can check.
struct Country: Identifiable, Hashable {
    let id: String            // setting value; also the country's path on instockradar.com
    let name: String
    let applePath: String     // "" for the US, "/de" for Germany, …
    let usesKm: Bool
    let postalExample: String

    var unit: String { usesKm ? "km" : "mi" }
    var buyPage: URL { URL(string: "https://www.apple.com\(applePath)/shop/buy-iphone/iphone-duo")! }
    var trackerPage: URL { URL(string: "https://instockradar.com/\(id)/iphone-duo")! }

    static let all: [Country] = [
        Country(id: "us", name: "United States", applePath: "", usesKm: false, postalExample: "10001"),
        Country(id: "au", name: "Australia", applePath: "/au", usesKm: true, postalExample: "2000"),
        Country(id: "at", name: "Austria", applePath: "/at", usesKm: true, postalExample: "1010"),
        Country(id: "be", name: "Belgium", applePath: "/be-nl", usesKm: true, postalExample: "1000"),
        Country(id: "ca", name: "Canada", applePath: "/ca", usesKm: true, postalExample: "M5H 2N2"),
        Country(id: "fr", name: "France", applePath: "/fr", usesKm: true, postalExample: "75001"),
        Country(id: "de", name: "Germany", applePath: "/de", usesKm: true, postalExample: "10117"),
        Country(id: "hk", name: "Hong Kong", applePath: "/hk", usesKm: true, postalExample: "Central"),
        Country(id: "in", name: "India", applePath: "/in", usesKm: true, postalExample: "400051"),
        Country(id: "it", name: "Italy", applePath: "/it", usesKm: true, postalExample: "00187"),
        Country(id: "jp", name: "Japan", applePath: "/jp", usesKm: true, postalExample: "100-0005"),
        Country(id: "my", name: "Malaysia", applePath: "/my", usesKm: true, postalExample: "55100"),
        Country(id: "mx", name: "Mexico", applePath: "/mx", usesKm: true, postalExample: "11520"),
        Country(id: "nl", name: "Netherlands", applePath: "/nl", usesKm: true, postalExample: "1017 PS"),
        Country(id: "sg", name: "Singapore", applePath: "/sg", usesKm: true, postalExample: "238801"),
        Country(id: "kr", name: "South Korea", applePath: "/kr", usesKm: true, postalExample: "06028"),
        Country(id: "es", name: "Spain", applePath: "/es", usesKm: true, postalExample: "28013"),
        Country(id: "se", name: "Sweden", applePath: "/se", usesKm: true, postalExample: "111 47"),
        Country(id: "ch", name: "Switzerland", applePath: "/ch-de", usesKm: true, postalExample: "8001"),
        Country(id: "tw", name: "Taiwan", applePath: "/tw", usesKm: true, postalExample: "110"),
        Country(id: "th", name: "Thailand", applePath: "/th", usesKm: true, postalExample: "10330"),
        Country(id: "tr", name: "Türkiye", applePath: "/tr", usesKm: true, postalExample: "34330"),
        Country(id: "ae", name: "United Arab Emirates", applePath: "/ae", usesKm: true, postalExample: "Dubai"),
        Country(id: "uk", name: "United Kingdom", applePath: "/uk", usesKm: false, postalExample: "W1B 2EL"),
    ]

    static func find(_ id: String?) -> Country { all.first { $0.id == id } ?? all[0] }
}
