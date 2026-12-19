<p align="center">
  <img src="docs/images/banner.png" alt="Wiimote2Mac: your Wii guitar, on your Mac" width="760">
</p>

<p align="center">
  <a href="https://www.buymeacoffee.com/btopn"><img src="https://img.shields.io/badge/Buy%20me%20a%20coffee-FFDD00?logo=buymeacoffee&logoColor=black" alt="Buy me a coffee"></a>
  <img src="https://img.shields.io/badge/macOS-Apple%20Silicon-black?logo=apple" alt="macOS on Apple Silicon">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license"></a>
  <a href="https://github.com/btopn/Wiimote2Mac/releases/latest"><img src="https://img.shields.io/github/v/release/btopn/Wiimote2Mac?label=download" alt="Latest version"></a>
  <a href="https://github.com/btopn/Wiimote2Mac/releases"><img src="https://img.shields.io/github/downloads/btopn/Wiimote2Mac/total" alt="Downloads"></a>
</p>

# Wiimote2Mac

**Dust off your Wii Guitar Hero guitar and play Clone Hero on your Mac.**

Wiimote2Mac is a tiny app that sits in your menu bar. It connects your Wiimote to your Mac, which macOS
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

1. **[Download Wiimote2Mac.dmg](https://github.com/btopn/Wiimote2Mac/releases/latest/download/Wiimote2Mac.dmg)**
2. Open it and drag **Wiimote2Mac** into **Applications**.
3. Open Wiimote2Mac from Applications.

**The first time, your Mac will refuse to open it.** That's expected. Wiimote2Mac is a free hobby
project and isn't registered with Apple, so macOS asks you to confirm you trust it:

1. Click **Done** on the warning.
2. Open **System Settings → Privacy & Security** and scroll to the bottom.
3. Next to "Wiimote2Mac was blocked", click **Open Anyway**, then confirm.

You only do this once. After that a small icon appears at the top of your screen, in the menu bar.

## Get playing

1. **Plug the Wiimote into the guitar.**
2. **Press the red sync button.** It's on the back of the Wiimote, under the battery cover. The lights start blinking.
3. **Click the Wiimote2Mac icon, then click Pair.** The first time, your Mac asks to allow Bluetooth. Say yes.
4. **Allow key presses.** Wiimote2Mac shows an "Open settings" button the first time. Switch Wiimote2Mac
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
- **Leave the keyboard controls on their defaults.** Wiimote2Mac sends exactly those keys. If you've
  changed them before, reset them under Settings → Controls.

### Get the timing right

If the music and the notes don't quite line up, click the Wiimote2Mac icon and choose **Calibrate**.
It takes about a minute:

1. **Sound.** Notes scroll past with a click on each. Nudge the sound if the two don't line up.
2. **Play.** Strum along, the way you would in Clone Hero.
3. **Apply.** Wiimote2Mac writes the audio and video offsets into Clone Hero's settings. If Clone Hero
   is open it quits it first, because Clone Hero saves over its settings when it closes. Your old
   settings are kept next to them as `settings.ini.before-calibration`.

Every speaker and pair of headphones has its own delay (Bluetooth ones are often over 100 ms behind), so
calibrate once for each one you use. Wiimote2Mac remembers them all and sets the right one when you
switch. If you switch while Clone Hero is open, the Wiimote2Mac panel offers to restart it, since it only
reads its settings when it opens.

<p align="center">
  <img src="docs/images/calibration-intro.png" alt="Calibration: introduction" width="200">
  <img src="docs/images/calibration-lining-up.png" alt="Calibration: check that clicks and notes line up" width="200">
  <img src="docs/images/calibration-playing.png" alt="Calibration: strum each note as it lands in the slot" width="200">
  <img src="docs/images/calibration-results.png" alt="Calibration: the measured offsets, ready to apply" width="200">
</p>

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

**The guitar shows up in Wiimote2Mac but nothing happens in Clone Hero.**
Check that Wiimote2Mac is switched on under System Settings → Privacy & Security → Accessibility, and
that the Wiimote2Mac window is closed while you play.

**The menu says the guitar is lagging.**
Bluetooth shares its radio band with 2.4 GHz Wi-Fi, and the guitar can lose out. Join your router's 5 GHz
network, or turn Wi-Fi off while you play. Don't calibrate until the warning goes away.

**The music doesn't line up with the notes, or notes feel late.**
Turn VSync off in Clone Hero, then run **Calibrate** (see [Get the timing right](#get-the-timing-right)).
If it's still off, that's the Bluetooth limit described above.

**Star power goes off by itself, or won't trigger when I raise the neck.**
Wiimote2Mac learns how you hold the guitar over the first few seconds. Hold it the way you play, then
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
   accessory, and Wiimote2Mac reads the guitar from there.

The rest was chasing down everything that made it feel wrong in a real song: a background Bluetooth
search that was quietly slowing the guitar to a third of its speed, and the app's own drawing getting
in the way of sending notes on time. Each of those was found by measuring, not guessing.

One honest caveat: step 3 relies on a part of macOS that Apple doesn't document. A future macOS update
could change it. If that happens, Wiimote2Mac will tell you plainly instead of failing silently.

The full technical write-up is in [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md).

## Good to know

- Pair with the red **sync** button. Holding 1+2 isn't supported.
- A Wiimote on its own shows up in Wiimote2Mac but doesn't do anything in games yet. Only the guitar does.
- While you're pairing, Wiimote2Mac connects to the first nearby device that says it's a Wiimote. Pair
  at home, not somewhere full of strangers' gadgets.

## For developers

You need Xcode's command-line tools on an Apple Silicon Mac.

```bash
swift test                          # 119 tests, including replays of real hardware recordings
scripts/build-app.sh Wiimote2Mac     # makes build/Wiimote2Mac.app, signed for use on your own Mac
```

`scripts/build-app.sh` signs with your Apple Development identity if you have one. That matters: with
ad hoc signing, macOS forgets the Accessibility and Bluetooth permissions every time you rebuild.

`scripts/release.sh` builds the DMG. Its header explains how to produce a notarized one if you have a Developer ID.

| Command | What it does |
|---|---|
| `scripts/measure-stalls.sh` | Measures how evenly the Wiimote's input arrives |
| `swift run Recorder guitar out.txt` | Records real input as a test fixture, with spoken prompts |
| `defaults write dev.wiimote2mac.app Trace -bool YES` | Makes the app keep a rolling trace in `~/Library/Logs/Wiimote2Mac/` |
| `Wiimote2Mac -RenderPreviews <folder>` | Renders the panel, icons and banner to PNGs |

## How it was made

Wiimote2Mac was built with an AI coding assistant (Claude). I directed it and tried every change on a
real Wiimote and Guitar Hero guitar. The protocol details and timing numbers in
[docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md) were measured on that hardware. Bug reports and pull
requests welcome.

## Support

If Wiimote2Mac got your old guitar off the shelf, you can say thanks here:

<a href="https://www.buymeacoffee.com/btopn"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="48"></a>

## Not affiliated

Wiimote2Mac is an independent project. It is not affiliated with or endorsed by Nintendo, Activision,
Gibson, or the Clone Hero team. Wii, Wiimote, Guitar Hero and Les Paul are trademarks of their owners.

## License

MIT. See [LICENSE](LICENSE).
