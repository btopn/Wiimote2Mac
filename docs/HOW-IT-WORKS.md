# How Wiimote2Mac works

Notes on getting a Wiimote working on a current Mac, written down because most of it was found the
hard way. Everything here was observed on macOS 27.2 on Apple Silicon with an original Wiimote
(RVL-CNT-01) and a Wii Guitar Hero Les Paul. Other macOS versions may differ.

## Pairing

macOS can't pair a Wiimote from System Settings. A Wiimote uses legacy PIN pairing, and its PIN is six
raw bytes that can't be typed:

- paired with the red **sync** button: the host's Bluetooth address, bytes reversed
- paired by holding **1+2**: the Wiimote's own address, bytes reversed

Without pairing, macOS refuses to open the Wiimote's data channels (L2CAP PSM `0x11` and `0x13`): the
Bluetooth daemon enforces authentication on them.

`IOBluetoothDevicePair` will hand an app the PIN request, but its public `replyPINCode` routes the bytes
through an `NSString`, which destroys a binary PIN. Internally macOS carries the PIN as an `Int64`
holding up to six bytes, first byte lowest, produced by a private CoreBluetooth helper,
`+[CBUtil preSSPStringToPairingCode:]`. Wiimote2Mac replaces that helper's result with the exact bytes
while it pairs (`PinHook` in `Pairing.swift`).

Consequences:

- This is undocumented and can break in any macOS update. The app checks the helper exists with the
  expected signature and says so plainly if it doesn't.
- Only sync-button pairing is supported. A 1+2 PIN that contains a zero byte can't survive the
  integer form.
- While pairing, the app accepts the first device that identifies as a Wiimote. That identity can be
  spoofed by a nearby device, and the PIN is not a secret, so pair somewhere you trust.

## After pairing: it's a HID device

Once paired, macOS attaches the Wiimote as an ordinary Bluetooth HID device (vendor `0x057e`, product
`0x0306`). From then on Wiimote2Mac uses `IOHIDManager`: output reports to set the LED, unlock and
identify the extension, and choose a report mode; input reports for buttons, accelerometer and the
guitar. It must not open L2CAP channels itself; the system's HID service owns them.

An already-paired Wiimote in sync mode needs a connection request (`openConnection`) before macOS
attaches it. That call blocks on a reply delivered to the main queue, so it must run off the main thread.

## Bluetooth scans are poison for input

A Wiimote sends about 90 reports a second. While a classic Bluetooth inquiry is running it sends
about 27, with 37 ms between them. Things that leave a scan running:

- Calling `stop()` on an `IOBluetoothDeviceInquiry` in the first moments after `start()` is ignored,
  and macOS then re-runs the scan every ~13 seconds for as long as the app lives.
- macOS 27 never delivers the `deviceInquiryStarted` callback, so "wait for it, then stop" never stops.
- A scan that runs its full length and is never explicitly stopped is also re-run indefinitely.

So Wiimote2Mac scans only while the person is pairing, treats a scan as running once it reports any
device or after 1.5 seconds, always sends an explicit stop, and watches the report rate afterwards: if
it sits under 50 a second, it starts a throwaway scan and stops it, which reliably ends the re-running.

## 2.4 GHz Wi-Fi starves the guitar

Wi-Fi at 2.4 GHz and Bluetooth take turns on the same radio band. On one Mac playing through AirPods, the
Wiimote sent about 85 reports a second with Wi-Fi on 5 GHz and about 17 after the Mac moved to 2.4 GHz;
`bluetoothd`'s own "coex" figure for the link went from about 30 to about 286. Moving the Mac
back to 5 GHz brought it straight back to about 82.

An app can't fix it, so the panel says so when the rate has been under 50 a second for a few seconds.

## Input never waits for the UI

Reading reports and sending keys run on a dedicated high-priority queue. The UI is handed the latest
state when the main thread is free and skips what it missed; the menu-bar icon changes only when the
connection does.

This matters more than it sounds. With input on the main thread, redrawing the menu bar and panel held
key presses back 50–100 ms about eight times a second. Every key was still sent and still arrived, and
Clone Hero's input viewer showed them all, but chords were missed. It looked like a game problem and
was not.

## Keys, not a controller

Wiimote2Mac sends key presses (`CGEvent`), using Clone Hero's default keyboard controls so nothing has
to be bound. Appearing as a real game controller would be better, since whammy could be analog and the
game would poll it directly, but creating a virtual HID device needs the
`com.apple.developer.hid.virtual.device` entitlement, which Apple grants per developer; a self-signed
app claiming it is killed at launch.

Things learned about synthetic keys:

- Send them with no modifier flags. Arrow-key events otherwise carry the Fn flag, and macOS reads
  repeated Fn presses as the dictation shortcut.
- macOS delivers key-downs posted in the same instant, and does not auto-repeat held synthetic keys.
- Don't send keys while the app's own panel is open, or they go to whatever app is behind it.

## Tilt

Star power by raising the neck comes from the Wiimote's accelerometer. A fixed threshold doesn't work:
the resting value differs a lot between people (about 96 to 121 on the Y axis here), and one player's
normal position read as "raised" the whole time. The detector keeps a slow-moving picture of the
normal position and fires when the axis moves about 10 counts away from it.

## Calibration

Clone Hero's audio offset plays the music earlier to make up for the sound device; its video offset moves
the hit window to where strums actually arrive.

The first version strummed to clicks alone, then to silent notes alone, and subtracted. That was wrong:
people strum ahead of the beat, by different amounts for sound and for sight, and the difference went
straight into the audio offset. Now the audio offset starts from the delay Core Audio reports (device
plus stream latency, about 16 ms on MacBook Pro speakers; Clone Hero's own audio library reports 17) and
is adjusted by ear. Strums only set the video offset, and are made to notes and clicks together.

A run is thrown away if the Wiimote was sending under 50 reports a second for most of it. One real
calibration done at about 11 a second saved a video offset roughly 125 ms away from the same player's
usual one, and once the link recovered the strum bar seemed broken.

Offsets are stored per output device. Clone Hero reads `settings.ini` when it opens and writes it when
it quits, so they can only be swapped while it's closed.

## The limit that remains

Even with everything above, input pauses for 35–50 ms about three times a second. That is macOS's own
background Bluetooth LE scan (a 30 ms window every 300 ms, on behalf of Location Services and
Continuity) taking the radio. It can't be turned off from an app: raising the link's priority, the
legacy link-policy and sniff-mode calls (no-op stubs on this macOS), and keeping the link busy with
host traffic all made no measurable difference. `scripts/measure-stalls.sh` measures it.

In practice single notes and ordinary chords are fine, and very tight passages can still drop a note.
A USB adapter for the guitar avoids Bluetooth altogether.

## Wiimote protocol, as used here

Output reports (first byte is the report ID): `11 10` LED 1 on; `15 00` request status; `16 04 a4 00 RR 01 VV …`
write one byte to extension register `RR`; `17 04 a4 00 fa 00 06` read the extension ID; `12 04 MM` set
report mode `MM`, continuous.

Handshake: status → write `55` to `f0` → write `00` to `fb` → read ID → set mode. The guitar's ID is
`00 00 a4 20 01 03`. A status report also arrives unprompted whenever something is plugged or unplugged,
and resets the report mode, so the handshake starts over.

Mode `0x35` is core buttons, accelerometer and 16 extension bytes. The guitar uses the first six,
buttons active-low: byte 3 low five bits whammy; byte 4 `04` plus, `10` minus, `40` strum down; byte 5
`01` strum up, `08` yellow, `10` green, `20` blue, `40` red, `80` orange.

`Tests/WiimoteCoreTests/Fixtures` holds recordings from the real hardware that the tests replay.
