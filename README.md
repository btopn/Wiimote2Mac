<p align="center">
  <img src="docs/images/banner.png" alt="GuitarLink: your Wii guitar, on your Mac" width="760">
</p>

<p align="center">
  <a href="https://www.buymeacoffee.com/btopn"><img src="https://img.shields.io/badge/Buy%20me%20a%20coffee-FFDD00?logo=buymeacoffee&logoColor=black" alt="Buy me a coffee"></a>
  <img src="https://img.shields.io/badge/macOS-Apple%20Silicon-black?logo=apple" alt="macOS on Apple Silicon">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
</p>

# GuitarLink

**Dust off your Wii Guitar Hero guitar and play Clone Hero on your Mac.**

GuitarLink is a tiny app that sits in your menu bar. It connects your Wiimote to your Mac, which macOS
won't do on its own, and turns the guitar into something Clone Hero understands. No drivers, no
Terminal, and nothing to set up inside Clone Hero.

<p align="center">
  <img src="docs/images/panel-not-connected.png" alt="Step-by-step pairing screen" width="250">
  <img src="docs/images/panel-wiimote.png" alt="Wiimote connected, buttons light up as you press them" width="250">
  <img src="docs/images/panel-guitar.png" alt="Guitar connected, frets and strum light up live" width="250">
</p>

## Is it absolutely perfect? No.

It's built for **casual play**: picking up the guitar, playing some songs, having a good time. For
that it works well.

It is not as tight as a wired controller. Your Mac shares its Bluetooth radio with other things, and
a few times a second the guitar's signal waits a few hundredths of a second for its turn. You won't
notice on most songs. On very fast, tricky passages you may drop the odd note that you'd have hit on
a wired guitar. If you're chasing full combos on Expert, a USB adapter for the guitar is the better tool.

## What you need

- A Mac with Apple Silicon (M1 or newer)
- A Wiimote, and a Wii Guitar Hero guitar that the Wiimote plugs into
- [Clone Hero](https://clonehero.net)

Built and tested on macOS 27 with an original Wiimote and the Guitar Hero Les Paul. Other guitars
and older macOS versions haven't been tried yet.

## Install

> **The one-click installer is on its way.** The signed download is being prepared. Until it's posted
> under [Releases](https://github.com/btopn/Wiimote2Mac/releases), you can build GuitarLink yourself
> with the two commands under [For developers](#for-developers).

Once you have the download:

1. Open **GuitarLink.dmg**.
2. Drag **GuitarLink** into **Applications**.
3. Open it. A small icon appears at the top of your screen, in the menu bar.

## Get playing

1. **Plug the Wiimote into the guitar.**
2. **Press the red sync button.** It's on the back of the Wiimote, under the battery cover. The lights start blinking.
3. **Click the GuitarLink icon, then click Pair.** The first time, your Mac asks to allow Bluetooth. Say yes.
4. **Allow key presses.** GuitarLink shows an "Open settings" button the first time. Switch GuitarLink
   on under Accessibility. This is how it sends the guitar's buttons to the game.
5. **Open Clone Hero and play.** That's it. There's nothing to bind.

The menu-bar icon tells you where things stand at a glance:

| Icon | Meaning |
|---|---|
| Green guitar | Wiimote and guitar connected. Ready to play. |
| Green Wiimote | Wiimote connected, but it isn't plugged into the guitar. |
| Red Wiimote with a slash | Nothing connected. |

Next time you play, press the sync button and click **Pair** again. It reconnects without setting anything up again.

### Two settings worth changing in Clone Hero

- **Turn VSync off** (Settings → Video). This makes Clone Hero read the guitar more often and is the
  single biggest improvement you can make.
- **Leave the keyboard controls on their defaults.** GuitarLink sends exactly those keys. If you've
  changed them before, reset them under Settings → Controls.

## What works

| On the guitar | In Clone Hero |
|---|---|
| The five fret buttons | Frets (including chords) |
| Strum bar, up and down | Strum |
| Plus | Start / pause |
| Minus | Star power |
| Raising the neck | Star power |
| Whammy bar | Whammy (on or off, not gradual) |

Click the icon any time to see a drawing of your guitar that lights up as you press things. It's a
quick way to check everything is working. Keys are paused while that window is open, so you won't
type into whatever is behind it.

## If something isn't working

**The Pair button can't find my Wiimote.**
Press the red sync button again, right before you click Pair. The Wiimote only listens for about 20 seconds.

**The guitar shows up in GuitarLink but nothing happens in Clone Hero.**
Check that GuitarLink is switched on under System Settings → Privacy & Security → Accessibility, and
that the GuitarLink window is closed while you play.

**Notes feel late or get missed.**
Turn VSync off in Clone Hero, and run its calibration (Settings → Calibration). If it's still off,
that's the Bluetooth limit described above.

**Star power goes off by itself, or won't trigger when I raise the neck.**
GuitarLink learns how you hold the guitar over the first few seconds. Hold it the way you play, then
raise the neck sharply. The Minus button always works too.

**It stopped working after a macOS update.**
See the next section. Please [open an issue](https://github.com/btopn/Wiimote2Mac/issues) and say which macOS version you're on.

## How this was figured out

Wiimotes are easy to connect on Windows. On a modern Mac they simply won't pair, and for a long time
the usual answer was "it can't be done anymore."

It turns out the Wiimote was never the problem. When a Wiimote pairs, it expects a password, like any
Bluetooth device. But its password isn't something you can type: it's your Mac's own Bluetooth
address, written backwards, as raw data. macOS shows you a box to type a code into, and there's no
code you could type that would be right.

Working it out took an afternoon with a real Wiimote, a guitar, and the Mac's own Bluetooth logs:

1. **The Mac could see the Wiimote.** It just refused to talk to it without that password.
2. **Apps are allowed to answer the password question** instead of you. That was the opening.
3. **The answer kept getting mangled.** macOS passed the password through a step that only
   understands text, and scrambled it. Reading how macOS handles it internally showed the exact spot
   where the real data could be slipped in.
4. **Then it just worked.** Once paired properly, the Mac treats the Wiimote like any other game
   accessory, and GuitarLink reads the guitar from there.

The rest was chasing down everything that made it feel wrong in a real song: a background Bluetooth
search that was quietly slowing the guitar to a third of its speed, and the app's own drawing getting
in the way of sending notes on time. Each of those was found by measuring, not guessing.

One honest caveat: step 3 relies on a part of macOS that Apple doesn't document. A future macOS update
could change it. If that happens, GuitarLink will tell you plainly instead of failing silently.

The full technical write-up is in [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md).

## Good to know

- Pair with the red **sync** button. Holding 1+2 isn't supported.
- A Wiimote on its own shows up in GuitarLink but doesn't do anything in games yet. Only the guitar does.
- While you're pairing, GuitarLink connects to the first nearby device that says it's a Wiimote. Pair
  at home, not somewhere full of strangers' gadgets.

## For developers

You need Xcode's command-line tools on an Apple Silicon Mac.

```bash
swift test                          # 110 tests, including replays of real hardware recordings
scripts/build-app.sh GuitarLink     # makes build/GuitarLink.app, signed for use on your own Mac
```

`scripts/build-app.sh` signs with your Apple Development identity if you have one. That matters: with
ad hoc signing, macOS forgets the Accessibility and Bluetooth permissions every time you rebuild.

`scripts/release.sh` produces the Developer ID–signed, notarized DMG; its header lists what it needs.

| Command | What it does |
|---|---|
| `scripts/measure-stalls.sh` | Measures how evenly the Wiimote's input arrives |
| `swift run Recorder guitar out.txt` | Records real input as a test fixture, with spoken prompts |
| `swift run EventEcho` | Shows what an app receives when synthetic keys are held and strummed |
| `defaults write dev.guitarlink.app Trace -bool YES` | Makes the app keep a rolling trace in `~/Library/Logs/GuitarLink/` |
| `GuitarLink -RenderPreviews <folder>` | Renders the panel, icons and banner to PNGs |

## Support

If GuitarLink got your old guitar off the shelf, you can say thanks here:

<a href="https://www.buymeacoffee.com/btopn"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="48"></a>

## Not affiliated

GuitarLink is an independent project. It is not affiliated with or endorsed by Nintendo, Activision,
Gibson, or the Clone Hero team. Wii, Wiimote, Guitar Hero and Les Paul are trademarks of their owners.

## License

MIT. See [LICENSE](LICENSE).
