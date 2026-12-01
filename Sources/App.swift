import SwiftUI
import AppKit

enum Links {
    static let appleBuyPage = URL(string: "https://www.apple.com/shop/buy-iphone/iphone-duo")!

    /// Retailers that sell the Duo but don't publish stock an app can read.
    static let otherStores: [(name: String, url: URL)] = [
        ("Apple", appleBuyPage),
        ("Best Buy", URL(string: "https://www.bestbuy.com/site/searchpage.jsp?st=iphone+duo")!),
        ("T-Mobile", URL(string: "https://www.t-mobile.com/cell-phone/apple-iphone-duo")!),
        ("Verizon", URL(string: "https://www.verizon.com/smartphones/apple/")!),
        ("AT&T", URL(string: "https://www.att.com/buy/phones/browse/apple/")!),
    ]

    /// "Buy me a coffee" page. The button only appears once a link is set here.
    static let coffee: URL? = URL(string: "https://buymeacoffee.com/b2fhmmps6yc")

    @MainActor static func open(_ url: URL) { NSWorkspace.shared.open(url) }
}

/// Menu bar icon with a red count badge, like an app's notification badge.
enum MenuIcon {
    static func badged(count: Int) -> NSImage {
        let text = count > 9 ? "9+" : "\(count)"
        let image = NSImage(size: NSSize(width: 24, height: 18), flipped: false) { rect in
            // Phone glyph in the menu bar's own text colour (drawn at display time, so it follows light/dark).
            let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
            guard let symbol = NSImage(systemSymbolName: "iphone", accessibilityDescription: nil)?
                .withSymbolConfiguration(config) else { return false }
            let glyph = NSRect(x: 4, y: (rect.height - symbol.size.height) / 2, width: symbol.size.width, height: symbol.size.height)
            symbol.draw(in: glyph)
            NSColor.labelColor.set()
            glyph.fill(using: .sourceAtop)

            let height: CGFloat = 11, width: CGFloat = text.count > 1 ? 15 : 11
            let badge = NSRect(x: rect.width - width, y: rect.height - height, width: width, height: height)
            NSColor.systemRed.setFill()
            NSBezierPath(roundedRect: badge, xRadius: height / 2, yRadius: height / 2).fill()
            let label = NSAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: 8.5, weight: .bold), .foregroundColor: NSColor.white])
            let size = label.size()
            label.draw(at: NSPoint(x: badge.midX - size.width / 2, y: badge.midY - size.height / 2))
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = "iPhone Duo in stock at \(count) local stores"
        return image
    }

    /// Writes a magnified light and dark preview of the badge (for checking the drawing).
    static func writePreview(to path: String) {
        let scale: CGFloat = 8, cell = NSSize(width: 24 * scale, height: 18 * scale)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(cell.width) * 3, pixelsHigh: Int(cell.height) * 2,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        for (row, name) in [NSAppearance.Name.aqua, .darkAqua].enumerated() {
            NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
                (row == 0 ? NSColor(white: 0.92, alpha: 1) : NSColor(white: 0.15, alpha: 1)).setFill()
                NSRect(x: 0, y: CGFloat(row) * cell.height, width: cell.width * 3, height: cell.height).fill()
                for (column, count) in [1, 3, 12].enumerated() {
                    badged(count: count).draw(in: NSRect(x: CGFloat(column) * cell.width, y: CGFloat(row) * cell.height,
                                                         width: cell.width, height: cell.height))
                }
            }
        }
        NSGraphicsContext.current = nil
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}

@main
enum Main {
    static func main() {
        if let flag = CommandLine.arguments.firstIndex(of: "--badge-preview"), CommandLine.arguments.count > flag + 1 {
            return MenuIcon.writePreview(to: CommandLine.arguments[flag + 1])
        }
        if let flag = CommandLine.arguments.firstIndex(of: "--splash-preview"), CommandLine.arguments.count > flag + 1 {
            // Renders the splash to a PNG file (for checking the layout).
            MainActor.assumeIsolated {
                _ = NSApplication.shared
                for name in ["first"] {
                    let host = NSHostingView(rootView: WelcomeView {})
                    host.frame = NSRect(origin: .zero, size: host.fittingSize)
                    let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
                    window.contentView = host
                    host.layoutSubtreeIfNeeded()
                    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
                    host.cacheDisplay(in: host.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?
                        .write(to: URL(fileURLWithPath: CommandLine.arguments[flag + 1] + "-\(name).png"))
                }
            }
            return
        }
        guard CommandLine.arguments.contains("--check") else { return DuoTrackerApp.main() }
        // Self-check: `DuoTracker --check -zip 10001 -radius 50` prints what the panel would show.
        Task { @MainActor in
            let tracker = Tracker(quiet: true)
            await tracker.refresh()
            let snapshot = tracker.snapshot
            print("US total: \(snapshot?.inStockTotal ?? -1) of \(snapshot?.storeTotal ?? -1) stores; error: \(tracker.errorText ?? "none")")
            print("Country: \(tracker.country.name)")
            print("ZIP \(tracker.zip) -> \(tracker.zipStatus ?? "not set"); radius \(tracker.radius) mi; local error: \(tracker.localError ?? "none")")
            @MainActor func line(_ match: Match) -> String {
                "  \(match.store.retailer) \(match.store.name), \(match.store.city) \(match.miles.map { tracker.distanceText($0) } ?? "") : \(match.configs.isEmpty ? "no stock" : match.configs.map(\.label).joined(separator: ", "))"
            }
            print("LOCAL (from Apple): \(tracker.localInStock.count) with stock, \(tracker.localWithout.count) without")
            tracker.local.forEach { print(line($0)) }
            print("DELIVERY (from Apple): \(tracker.deliveryLines.map { ($0.models.isEmpty ? "all wanted models" : $0.models) + " -> " + $0.date })")
            print("BEST BUY: key \(tracker.bestBuyKey.isEmpty ? "not set" : "set"); error: \(tracker.bestBuyError ?? "none"); \(tracker.bestBuyOnline ?? "-"); stores with stock in range: \(tracker.bestBuy.count)")
            tracker.bestBuy.forEach { print(line($0)) }
            print("ELSEWHERE (tracker page): \(tracker.elsewhere.count)")
            tracker.elsewhere.forEach { print(line($0)) }
            print("Menu bar count / alerts: \(tracker.matches.count)")
            let sample = StockConfig(storage: "256GB", color: "Star White", buyURL: nil)
            let apple = StoreStock(id: "x", name: "x", city: "", inStock: true, configs: [sample], note: "", checkedAt: nil, latitude: nil, longitude: nil)
            print("Sample Apple link: \(tracker.buyLink(sample, at: apple).absoluteString)")
            print("Start at login: \(tracker.startsAtLogin ? "on" : "off") (\(Bundle.main.bundlePath))")
            exit(tracker.errorText == nil && tracker.localError == nil && tracker.bestBuyError == nil ? 0 : 1)
        }
        RunLoop.main.run()
    }
}

struct DuoTrackerApp: App {
    @StateObject private var tracker = Tracker()

    var body: some Scene {
        MenuBarExtra {
            PanelView().environmentObject(tracker)
        } label: {
            // Red badge with the number of local stores that have a wanted model.
            let count = tracker.localInStock.count + tracker.bestBuy.count
            if count > 0 { Image(nsImage: MenuIcon.badged(count: count)) } else { Image(systemName: "iphone") }
        }
        .menuBarExtraStyle(.window)
    }
}

struct PanelView: View {
    @EnvironmentObject var tracker: Tracker

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if let error = tracker.errorText {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            results
            Divider()
            if tracker.showSettings {
                SettingsView()
            } else {
                otherStores
            }
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 360)
        .onAppear { if tracker.zip.isEmpty { tracker.showSettings = true } }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("iPhone Duo").font(.headline)
                Text(summary).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            if tracker.isLoading { ProgressView().controlSize(.small) }
            Button { Task { await tracker.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                .help("Check now").disabled(tracker.isLoading)
            Button { tracker.showSettings.toggle() } label: { Image(systemName: tracker.showSettings ? "xmark" : "gearshape") }
                .help(tracker.showSettings ? "Close settings" : "Settings")
        }
        .buttonStyle(.borderless)
    }

    private var summary: String {
        guard let snapshot = tracker.snapshot else { return tracker.isLoading ? "Checking…" : "No data yet" }
        if let inStock = snapshot.inStockTotal, let total = snapshot.storeTotal {
            return "In stock at \(inStock) of \(total) Apple Stores · \(tracker.country.name)"
        }
        return "In stock at \(snapshot.inStockStores.count)\(snapshot.stores.count >= 24 ? "+" : "") Apple Stores · \(tracker.country.name)"
    }

    @ViewBuilder private var results: some View {
        let inStock = tracker.localInStock, without = tracker.localWithout, elsewhere = tracker.elsewhere
        VStack(alignment: .leading, spacing: 8) {
            // Local stores, straight from Apple.
            sectionTitle(localTitle)
            if let error = tracker.localError {
                Text(error).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            if tracker.validZip.isEmpty {
                Text("Set your postal code in settings to see your local stores.").foregroundStyle(.secondary)
            } else if tracker.localStores == nil {
                Text(tracker.localError == nil ? "Asking Apple about stores near you…" : "No local data yet.").foregroundStyle(.secondary)
            } else {
                ForEach(inStock) { MatchRow(match: $0) }
                if inStock.isEmpty {
                    Text(without.isEmpty ? "No Apple Stores in range. Try a larger distance in settings."
                                         : "None of your \(without.count) local stores has your models right now.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                ForEach(without.prefix(6)) { match in
                    HStack {
                        Text("Apple \(match.store.name)")
                        Spacer()
                        Text("No stock" + (match.miles.map { " · " + tracker.distanceText($0) } ?? "")).monospacedDigit()
                    }
                    .font(.caption).foregroundStyle(.secondary)
                }
                if without.count > 6 {
                    Text("+ \(without.count - 6) more local stores without stock").font(.caption).foregroundStyle(.secondary)
                }
            }

            if !tracker.showSettings { moreResults }
        }
    }

    @ViewBuilder private var moreResults: some View {
        let bestBuy = tracker.bestBuy, elsewhere = tracker.elsewhere
        VStack(alignment: .leading, spacing: 8) {
            // Best Buy (optional): only shown once an API key has been added in settings.
            if !tracker.bestBuyKey.isEmpty {
                sectionTitle("Best Buy stores").padding(.top, 4)
                if let error = tracker.bestBuyError {
                    Text(error).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                if tracker.validZip.isEmpty {
                    Text("Set your ZIP to check Best Buy stores.").foregroundStyle(.secondary)
                } else if tracker.bestBuyStores == nil {
                    Text(tracker.bestBuyError == nil ? "Asking Best Buy…" : "No Best Buy data yet.").foregroundStyle(.secondary)
                } else {
                    ForEach(bestBuy.prefix(4)) { MatchRow(match: $0) }
                    if bestBuy.count > 4 {
                        Text("+ \(bestBuy.count - 4) more Best Buy stores").font(.caption).foregroundStyle(.secondary)
                    }
                    if bestBuy.isEmpty {
                        Text("No Best Buy store in range has your models right now.").foregroundStyle(.secondary)
                    }
                    if let online = tracker.bestBuyOnline { Text(online).font(.caption).foregroundStyle(.secondary) }
                }
            }

            // Everywhere else, from the nationwide tracker page.
            sectionTitle("Apple Stores elsewhere in \(tracker.country.name)").padding(.top, 4)
            if tracker.snapshot == nil {
                Text(tracker.errorText == nil ? "Checking…" : "No nationwide data.").foregroundStyle(.secondary)
            } else if elsewhere.isEmpty {
                Text("No other stores have your models right now.").foregroundStyle(.secondary)
            } else {
                ForEach(elsewhere.prefix(4)) { MatchRow(match: $0) }
                if elsewhere.count > 4 {
                    Text("+ \(elsewhere.count - 4) more stores").font(.caption).foregroundStyle(.secondary)
                }
            }
            if tracker.listMayBeIncomplete {
                Text("More stores have stock than this list can show.").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(tracker.deliveryLines, id: \.date) { line in
                Label("Order on apple.com: " + (line.models.isEmpty ? "" : "\(line.models): ") + "delivery \(line.date)", systemImage: "shippingbox")
                    .font(.callout).padding(.top, 2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).textCase(.uppercase)
    }

    private var localTitle: String {
        if tracker.validZip.isEmpty { return "Your local Apple Stores" }
        if tracker.radius == 0 { return "Apple Stores nearest \(tracker.zip)" }
        return "Apple Stores within \(tracker.radius) \(tracker.country.unit) of \(tracker.zip)"
    }

    private var otherStores: some View {
        Button("Open iPhone Duo on apple.com") { Links.open(tracker.country.buyPage) }.controlSize(.small)
    }

    private var footer: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                if let checked = tracker.lastChecked {
                    Text("Checked \(checked.formatted(date: .omitted, time: .shortened))")
                }
                Text(tracker.bestBuyKey.isEmpty ? "Local: apple.com" : "Local: apple.com · Best Buy API")
                Button("Countrywide: instockradar.com (unofficial)") { Links.open(tracker.country.trackerPage) }
                    .buttonStyle(.link)
            }
            .font(.caption).foregroundStyle(.secondary)
            Spacer()
            if let coffee = Links.coffee {
                Button("☕ Buy me a coffee") { Links.open(coffee) }.controlSize(.small)
            }
            Button("Quit") { NSApp.terminate(nil) }.controlSize(.small)
        }
    }
}

struct MatchRow: View {
    @EnvironmentObject var tracker: Tracker
    let match: Match

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                // Clicking the store opens its first in-stock model.
                Button { if let first = match.configs.first { open(first) } } label: {
                    Text("\(match.store.retailer) \(match.store.name)").fontWeight(.medium)
                }
                .buttonStyle(.plain)
                Text(detail).font(.caption).foregroundStyle(.secondary)
                // One button per in-stock model; each opens that exact model, options preselected.
                ForEach(match.configs, id: \.self) { config in
                    Button { open(config) } label: {
                        Label(config.label, systemImage: "arrow.up.forward.square")
                    }
                    .controlSize(.small).tint(.green)
                    .help("Open this exact model on the retailer's site")
                }
                Button("Directions") { Links.open(mapsURL) }
                    .controlSize(.small).buttonStyle(.link).help("Show this store in Maps")
            }
            Spacer()
            if let miles = match.miles {
                Text(tracker.distanceText(miles)).font(.callout).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    private func open(_ config: StockConfig) { Links.open(tracker.buyLink(config, at: match.store)) }

    private var mapsURL: URL {
        var parts = URLComponents(string: "https://maps.apple.com/")!
        parts.queryItems = [URLQueryItem(name: "q", value: "\(match.store.retailer) \(match.store.name) \(match.store.city)")]
        if let lat = match.store.latitude, let lng = match.store.longitude {
            parts.queryItems?.append(URLQueryItem(name: "ll", value: "\(lat),\(lng)"))
        }
        return parts.url ?? Links.appleBuyPage
    }

    private var detail: String {
        var parts = [match.store.city]
        if let checked = match.store.checkedAt, match.store.reportedMiles == nil {
            parts.append("seen \(checked.formatted(.relative(presentation: .numeric)))")
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct SettingsView: View {
    @EnvironmentObject var tracker: Tracker
    @AppStorage(Keys.zip) private var zip = ""
    @AppStorage(Keys.radius) private var radius = 50
    @AppStorage(Keys.interval) private var interval = 5
    @AppStorage(Keys.notify) private var notify = true
    @AppStorage(Keys.storages) private var storages = Options.storages.joined(separator: ",")
    @AppStorage(Keys.colors) private var colors = Options.colors.joined(separator: ",")
    @AppStorage(Keys.bestBuyKey) private var bestBuyKey = ""
    @AppStorage(Keys.carrier) private var carrier = "att"
    @AppStorage(Keys.country) private var country = "us"

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Country", selection: $country) {
                ForEach(Country.all) { Text($0.name).tag($0.id) }
            }
            HStack {
                Text(country == "us" ? "ZIP code" : "Postal code")
                TextField("e.g. \(tracker.country.postalExample)", text: $zip).frame(width: 100).textFieldStyle(.roundedBorder)
                    .onSubmit { tracker.settingsChanged() }
                if let status = tracker.zipStatus { Text(status).font(.caption).foregroundStyle(.secondary) }
            }
            Picker("Distance", selection: $radius) {
                ForEach(Options.radii, id: \.self) { Text($0 == 0 ? "Nearest stores, any distance" : "Within \($0) \(tracker.country.unit)").tag($0) }
            }
            HStack { Text("Storage"); ForEach(Options.storages, id: \.self) { toggle($0, in: $storages) } }
            HStack { Text("Color"); ForEach(Options.colors, id: \.self) { toggle($0, in: $colors) } }
            if country == "us" {
                Picker("Carrier", selection: $carrier) {
                    ForEach(ApplePickup.carriers, id: \.slug) { Text($0.name).tag($0.slug) }
                }
                .help("Preselected when you open a model on apple.com")
            }
            Picker("Check every", selection: $interval) {
                ForEach(Options.intervals, id: \.self) { Text("\($0) minutes").tag($0) }
            }
            if country == "us" { HStack {
                Text("Best Buy key")
                TextField("optional", text: $bestBuyKey).textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await tracker.refresh() } }
                Button("Get one") { Links.open(BestBuy.keyPage) }.controlSize(.small)
                    .help("Sign up for a free key at developer.bestbuy.com, paste it here and press Return")
            } }
            Toggle("Notify me when a matching store gets stock", isOn: $notify)
            Toggle("Start at login", isOn: Binding(get: { tracker.startsAtLogin }, set: { tracker.setStartAtLogin($0) }))
            if let error = tracker.loginError { Text(error).font(.caption).foregroundStyle(.orange) }
        }
        .onChange(of: zip) { if (country == "us" && zip.count == 5) || zip.isEmpty { tracker.settingsChanged() } }
        .onChange(of: country) { zip = ""; tracker.settingsChanged() }
        .onChange(of: radius) { tracker.settingsChanged() }
        .onChange(of: storages) { tracker.settingsChanged() }
        .onChange(of: colors) { tracker.settingsChanged() }
        .onChange(of: interval) { tracker.restart() }
    }

    private func toggle(_ item: String, in list: Binding<String>) -> some View {
        let isOn = Binding<Bool>(
            get: { list.wrappedValue.split(separator: ",").map(String.init).contains(item) },
            set: { on in
                var items = list.wrappedValue.split(separator: ",").map(String.init).filter { $0 != item }
                if on { items.append(item) }
                list.wrappedValue = items.joined(separator: ",")
            })
        return Toggle(item, isOn: isOn).toggleStyle(.button).controlSize(.small)
    }
}
