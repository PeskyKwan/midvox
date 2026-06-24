<div align="center">

<img src="docs/banner.png" alt="Midvox — Hear every word" width="100%">

<br><br>

![macOS](https://img.shields.io/badge/macOS-14.4%2B-3B3791)
![Swift](https://img.shields.io/badge/Swift-5.9-orange)
![License](https://img.shields.io/badge/License-MIT-2ea44f)

**Boost movie dialogue and tame loud effects on your Mac's speakers — live.**
*Subtle on the mix, powerful on dialogue.*

[**⬇ Download**](../../releases/latest) · [How to use](#-how-to-use) · [How it works](#-how-it-works)

</div>

---

<div align="center">
<img src="docs/demo.gif" alt="Midvox before/after — dialogue lifted, loud effects tamed" width="78%">
</div>

## 🎬 What is this?

Hollywood mixes are loud on effects and quiet on dialogue — so on stereo speakers you crank
the volume to catch the lines, then get blasted by the next explosion.

**Midvox fixes that, live.** It sits in your menu bar, lifts the **center channel** (where
dialogue lives), and gently ducks loud effects — so you can actually hear what people are
saying without riding the volume knob.

It works with **any** app — Netflix, YouTube, Apple TV, VLC, IINA — because it processes your
Mac's overall sound. No virtual audio driver, no kernel extension, no account. Your audio
never leaves your Mac.

## 📸 A look

<table>
<tr>
<td width="50%"><img src="docs/menu.png" alt="Midvox menu"></td>
<td width="50%"><img src="docs/installer.png" alt="Midvox installer"></td>
</tr>
<tr>
<td align="center"><em>One click in the menu bar — pick a preset, watch the meter.</em></td>
<td align="center"><em>Drag-to-install. That's it.</em></td>
</tr>
</table>

## ⬇ Install

### The easy way (prebuilt)

1. Download **Midvox-1.0.dmg** from the [latest release](../../releases/latest).
2. Open it and drag **Midvox** onto **Applications**.
3. First launch only: macOS says it "can't verify the developer" (it isn't notarized).
   Right-click **Midvox → Open → Open**, or go to **System Settings → Privacy & Security →
   Open Anyway**.
4. Click **Allow** when asked for Audio Recording — Midvox needs it to read and rebalance your
   sound. Nothing is recorded or sent anywhere.

> Plain-language version for friends: [INSTALL-for-friends.txt](INSTALL-for-friends.txt)

### Build it yourself (no Gatekeeper warning)

Apps you build locally aren't quarantined, so this skips the warning entirely:

```sh
git clone https://github.com/PeskyKwan/midvox.git
cd midvox
./build.sh        # compiles + bundles Midvox.app
```

Then double-click `Midvox.app`. To make a shareable installer: `./make_dmg.sh`.

Requires macOS 14.4+ and Xcode Command Line Tools (`xcode-select --install`).

## ▶ How to use

Click the center-peak icon in the menu bar → **Enable**. Play something, pick a preset:

| Preset | For |
|---|---|
| **Gentle** | Calm films, music — keeps the mix natural |
| **Medium** | Everyday watching (the default) |
| **Aggressive** | Loud action movies where dialogue gets buried |

The menu shows a live **Effects** meter (how much it's taming) and a **lip-sync** hint: if
voices drift ahead of the lips, set your player's Audio Delay to the suggested number
(e.g. `−50 ms`) — once, per player.

Full walkthrough: [User Guide](USER-GUIDE.md).

## ⚙ How it works

- **Capture** — a global Core Audio process tap → a tap-only aggregate device → a lock-free
  ring buffer. Midvox's own output is excluded from the tap, so it isn't re-captured.
- **DSP** — mid/side processing: boost the **mid** (center = dialogue) with a presence EQ near
  2.8 kHz for clarity; apply a small static **side** cut plus a dynamic compressor that ducks
  loud effects only when they spike; then a soft limiter.
- **Playback** — an `AVAudioEngine` source node renders the result to your default output.

## ⚖ Good to know

Midvox rebalances your sound, so there are two small, expected costs — both easy to manage:

- **A little latency.** Processing adds a few tens of milliseconds. You won't notice it for
  music or casual watching; if voices drift ahead of the lips in a video, the menu shows the
  exact offset to set as your player's **Audio Delay** (once, per player).
- **A slightly narrower stereo image.** Taming loud effects pulls a little energy out of the
  stereo *sides*, so the soundstage narrows a touch — most on **Aggressive**, least on
  **Gentle**. Want maximum width? Use Gentle, or just toggle Midvox off for music.

## 🔒 Privacy

Everything runs **live, on your Mac**. No recording, no uploads, no account, no analytics.

## 💬 Support

- **Bugs & features** — [open an issue](../../issues)
- **Questions & ideas** — [Discussions](../../discussions)
- **FAQ + troubleshooting** — [SUPPORT.md](SUPPORT.md)

## Credits

Made by **[Pesky Kwan](https://github.com/PeskyKwan)** · built natively in Swift on Apple's
Core Audio process taps.

## License

[MIT](LICENSE) © 2026 Pesky Kwan — do what you like, keep the copyright line.
