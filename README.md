# GuitarLink

Play Clone Hero on an Apple Silicon Mac with a Wii Guitar Hero guitar and a Wiimote.

GuitarLink lives in the menu bar. It pairs the Wiimote (which macOS can't do on its own), shows what
you're pressing on a drawing of the guitar, and sends it to the game as key presses. No drivers, no
terminal, and nothing to bind in Clone Hero.

Tested on macOS 27.2 with an original Wiimote (RVL-CNT-01) and a Wii Guitar Hero Les Paul. Other
macOS versions, newer Wiimotes and other guitars are untested.

## Using it

1. Open GuitarLink. An icon appears in the menu bar: a red Wiimote with a slash while nothing is connected.
2. Plug the Wiimote into the guitar. Open the Wiimote's battery cover and press the red **sync** button.
3. Click the menu-bar icon, then **Pair**. Allow Bluetooth when macOS asks.
4. Allow GuitarLink under Privacy & Security → Accessibility (the panel has a button for it). It needs
   this to send key presses.
5. Open Clone Hero and play. The icon turns into a green guitar.

Next time, press the sync button and click **Pair** again; it reconnects without pairing from scratch.

Keys are paused while the panel is open, so you can check the guitar there without typing into
whatever app is behind it.

## Keys it sends

These are Clone Hero's default keyboard controls. If you have changed them, reset them in
Clone Hero's Settings → Controls.

| Control | Key | Control | Key |
|---|---|---|---|
| Green | A | Strum up | ↑ |
| Red | S | Strum down | ↓ |
| Yellow | J | Plus (start) | Return |
| Blue | K | Minus (star power) | H |
| Orange | L | Whammy | ; |
| | | Raise the neck (star power) | Space |

## Known limits

- **Pairing relies on an undocumented part of macOS.** A macOS update can break it; the app says so if it does.
- **Pair with the red sync button**, not by holding 1+2.
- **Only the Guitar Hero guitar sends keys.** A bare Wiimote is shown in the panel but does nothing in games.
- **Whammy is on/off**, not analog.
- **Timing has a ceiling.** macOS scans for Bluetooth LE devices in the background, and the Wiimote's
  input pauses for 35–50 ms about three times a second while it does. Ordinary play is fine; very tight
  passages can drop a note. Turning VSync off in Clone Hero helps a little.
- **Pairing trusts what a device says it is.** While you pair, GuitarLink connects to the first nearby
  device that identifies as a Wiimote. Pair somewhere you trust the devices around you.

## Building

Requires Xcode's command-line tools on an Apple Silicon Mac.

```bash
swift test                          # 110 tests, including replays of real hardware recordings
scripts/build-app.sh GuitarLink     # build/GuitarLink.app, signed for local use
```

`scripts/build-app.sh` signs with your Apple Development identity if you have one. That matters:
with ad hoc signing, macOS forgets the Accessibility and Bluetooth permissions on every rebuild.

`scripts/release.sh` produces a Developer ID–signed, notarized DMG; the script's header lists what it needs.

Tools for working on it:

| Command | What it does |
|---|---|
| `scripts/measure-stalls.sh` | Measures how evenly the Wiimote's input arrives |
| `swift run Recorder guitar out.txt` | Records real input as a test fixture, with spoken prompts |
| `swift run EventEcho` | Shows what an app receives when synthetic keys are held and strummed |
| `defaults write dev.guitarlink.app Trace -bool YES` | Makes the app keep a rolling trace in `~/Library/Logs/GuitarLink/` |

[docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) explains the pairing trick, why Bluetooth scans wreck
input, and the rest of what was learned about Wiimotes on current macOS.

## Not affiliated

GuitarLink is an independent project. It is not affiliated with or endorsed by Nintendo, Activision,
Gibson, or the Clone Hero team. Wii, Wiimote, Guitar Hero and Les Paul are trademarks of their owners.

## License

MIT. See [LICENSE](LICENSE).
