MIDVOX — how to build & run
=============================

Boosts movie dialogue and tames loud effects on your Mac's speakers, live.

You need: a Mac on macOS 14.4 or newer, with Xcode Command Line Tools.
(If "swift" is missing, run once:  xcode-select --install )

STEP 1 — Open Terminal
   Press Cmd+Space, type "Terminal", press Return.

STEP 2 — Go into this folder
   Type  cd   then a SPACE, then drag this project folder onto the
   Terminal window and press Return. Example:
      cd /Users/you/Downloads/Midvox

STEP 3 — Build it
   Type:   ./build.sh
   Press Return. First time takes a few minutes (it downloads + compiles).
   When it finishes you'll see:  Done: .../Midvox.app

STEP 4 — Run it
   In Finder, double-click Midvox.app (in this folder).
   - macOS asks to allow Audio Recording -> click Allow.
   - If macOS says it can't check the app: right-click it -> Open -> Open.

STEP 5 — Use it
   Look for the center-peak icon in the menu bar (top-right).
   Click it -> Enable. Play a movie. Pick Gentle / Medium / Aggressive.

If dialogue/lip-sync drifts, the menu shows a suggested number like
"-34 ms" — set your movie player's Audio Delay to that. One time, per player.
