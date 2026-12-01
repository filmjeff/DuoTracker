import Foundation

// Usage: parse-test <saved-html-file>
// Prints what the parser reads from a saved copy of the stock page.
let path = CommandLine.arguments.dropFirst().first ?? ""
guard let html = try? String(contentsOfFile: path, encoding: .utf8) else {
    print("cannot read \(path)"); exit(2)
}
do {
    let snap = try TrackerParser.parse(html: html)
    print("stores parsed: \(snap.stores.count), in stock: \(snap.inStockStores.count)")
    print("headline totals: \(snap.inStockTotal.map(String.init) ?? "-") of \(snap.storeTotal.map(String.init) ?? "-")")
    print("ship date: \(snap.shipDate ?? "-")")
    for store in snap.stores.prefix(4) {
        print("\(store.id) \(store.name), \(store.city) inStock=\(store.inStock) ll=\(store.latitude ?? 0),\(store.longitude ?? 0) checked=\(store.checkedAt?.description ?? "-")")
        print("   note: \(store.note)")
        for config in store.configs { print("   \(config.label) -> \(config.buyURL?.host ?? "no url")\(config.buyURL?.path ?? "")") }
    }
} catch {
    print("parse failed: \(error.localizedDescription)"); exit(1)
}
