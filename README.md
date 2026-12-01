# Duo Tracker

A free macOS menu bar app that tells you when an Apple Store near you has the iPhone Duo in stock for pickup.

- Lists every Apple Store near your postal code with its stock status, nearest first
- Notifies you and shows a red badge on the menu bar icon when a local store gets a model you want
- One click opens the exact model on apple.com (storage, color and, in the US, carrier preselected)
- Shows Apple's current delivery estimate for ordering online
- Works in 24 countries
- Optional: Best Buy store stock in the US, using your own free Best Buy API key

## Install

1. Download [DuoTracker.dmg](https://github.com/filmjeff/DuoTracker/releases/latest/download/DuoTracker.dmg).
2. Open it and drag Duo Tracker to Applications.
3. Open Duo Tracker. It lives in the menu bar: look for the phone icon, then pick your country and postal code.

Requires macOS 14 or later. The app is signed and notarized.

## Where the data comes from

Duo Tracker is unofficial and is not affiliated with or endorsed by Apple or Best Buy.

| What | Source |
|---|---|
| Local Apple Store stock and delivery estimates | Requests to apple.com from your own Mac, using the same lookups Apple's store pages use. These are undocumented and can change or stop working at any time. |
| Stores elsewhere in your country | The public iPhone Duo page of instockradar.com, an independent tracker. |
| Best Buy stores (optional, US) | Best Buy's official developer API, with a key you supply. |

The app checks every 5 minutes by default (never more often) and sends nothing anywhere else. Your postal code is only sent to Apple, and to Best Buy if you add a key. A failed check is shown as a failed check, never as "no stock".

## Build it yourself

You need the Xcode Command Line Tools.

```bash
./build.sh
```

This builds the app, installs it in `/Applications` and launches it. `./package.sh` makes a dmg in `dist/`; see the comments at the top of that file for signing and notarization.

`Duo Tracker --check` (run the binary inside the app bundle) prints what the panel would show, for example:

```bash
"/Applications/Duo Tracker.app/Contents/MacOS/DuoTracker" --check -country de -zip 10117
```

## Support

If this helped you get your phone: [buy me a coffee](https://buymeacoffee.com/b2fhmmps6yc).

## License

[MIT](LICENSE)
