# Support

Thanks for using **Midvox**. Here's how to get help.

## Get in touch

- **Bugs & feature requests:** open an issue on the [Issues](../../issues) page.
- **Questions & ideas:** start a thread in [Discussions](../../discussions).

When reporting a problem, it helps to include: your macOS version, your Mac
model, the app/player you were watching, and what you expected vs. what happened.

---

## FAQ

**What does Midvox actually do?**
It boosts the center channel of your stereo sound (where dialogue sits) and
gently ducks loud effects, so speech is easier to hear without blasting the
explosions.

**Does it work with any app?**
Yes. Midvox processes your Mac's overall system audio, so it works with any
player or streaming site — Netflix, YouTube, VLC, IINA, Apple TV, etc.

**Will it mess up music or games?**
No lasting changes. Use **Gentle** for music, or just **Disable** it when you're
not watching something dialogue-heavy. Quitting restores everything.

**Does it add latency?**
A little — a few tens of milliseconds. It's inaudible for music or casual
watching. For video, if lips drift ahead of the picture, set your player's Audio
Delay to the offset shown in the menu (once, per player).

**Does it change the stereo image?**
Slightly. To tame loud effects it pulls a little energy from the stereo sides, so
the image narrows a touch — most on **Aggressive**, least on **Gentle**. Use
Gentle (or toggle off) for the widest sound.

**Does Midvox record or upload my audio?**
Never. Everything happens live on your Mac. No recording, no uploads, no
account, no analytics.

**Why does it need "Audio Recording" permission?**
macOS files system-audio access under the Audio Recording permission. Midvox
uses it only to read the sound it rebalances — it does not save or transmit
anything.

**Is there a Windows version?**
Not currently. Midvox is built on macOS-only audio features and needs macOS
14.4 or newer.

---

## Troubleshooting

**"Apple could not verify Midvox is free of malware."**
Expected — the app isn't notarized by Apple. Right-click **Midvox → Open →
Open**, or open **System Settings → Privacy & Security** and click **Open
Anyway**. One time only.

**I don't hear any difference.**
- Make sure the menu shows **Disable** (meaning it's currently *enabled*).
- Try the **Aggressive** preset.
- Confirm sound is actually playing through your Mac's speakers / default output,
  not a separate Bluetooth device that bypasses it.

**No sound at all after enabling.**
Click the icon → **Disable**, then **Enable** again. If it persists, **Quit**
and reopen Midvox. (If you changed audio output devices while it was running,
toggling it off and on re-syncs it.)

**Voices are slightly ahead of the lips.**
The menu shows a suggested delay like "−34 ms" — set your player's Audio Delay
to that value. See the [User Guide](USER-GUIDE.md#5-fix-lip-sync-if-needed).

**I don't see the icon in the menu bar.**
Midvox has no Dock icon — look at the top-right of your screen. If the menu bar
is full, hold **⌘** and drag to rearrange icons, or quit a few other menu-bar
apps.

**It won't open / nothing happens.**
Check you're on macOS 14.4 or newer (Apple menu →  → About This Mac).

---

Made by **Pesky Kwan**.
