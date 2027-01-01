# Changelog

The version number lives in the `VERSION` file. `./build.sh` copies it into the app.

## 3.24 — 2027-01-01
- Afar can now be downloaded ready to use, as a DMG file, for Macs with Apple silicon or Intel (not tested on Intel).
- When building it, if Xcode 26 is missing or something fails, the message says what went wrong.

## 3.23 — 2026-12-25
- In the notice before a break, the pointer turns into a hand over the buttons.

## 3.22 — 2026-12-25
- When whatever was delaying the break ends, the menu no longer says “call in progress” for a few seconds without one.

## 3.21 — 2026-12-25
- New icon for the “Appearance” tab: the old one looked squashed next to the others.
- The settings window uses a third less memory (from about 57 to 38 MB), and the break a little less.
- If the menu fails, it is no longer taken as a chosen option: it could turn off breaks without being asked.
- Time with the Mac asleep counts as rest even if “Restart the timer when I’m away” is off.
- A long call without touching the Mac no longer counts as being away, and breaks don’t start with the display off.
- “Until Tomorrow” is right on days when the clocks change, and setting the clock back no longer leaves hours without breaks.
- A schedule with the same start and end time means 24 hours.

## 3.20 — 2026-12-25
- The long break explains what it does even when it is off: “Every 3 breaks, for 5 min”. It is now inside “Rhythm”.
- The settings window is shorter.
- The arrows in “Take a break every” go in steps of 5 minutes. You can type any number.

## 3.19 — 2026-12-25
- Three cards in the settings to choose how far a break can be postponed: flexible, balanced or firm.
  They replace the number of times.
- During a break, the seconds are next to the text and the button, not in the opposite corner.
- “Try a Break” is also readable when the settings window is behind another one.

## 3.18 — 2026-12-24
- The landscape keeps the time of the break: a faint line shows the path of the sun, the moon or the sailboat, how much
  it has covered and where it ends.
- At the end, the glow of the sun or the moon grows for a moment.
- During a break, the seconds are larger and “esc” looks like a key.
- In the notice, the times to postpone are the one chosen in the settings and the longer ones.
- The settings start with the current landscape and a summary of your choices. Options for something turned off are hidden.

## 3.17 — 2026-12-24
- The notice before a break is a card with the landscape of the coming break, a bar with the time left and buttons with
  their unit: “1 min”, “5 min”, “15 min”.
- The break has a single, larger button to postpone again. The other times are in the notice.
- The controls in the settings take the color of the landscape, unless you chose an accent color on your Mac.

## 3.16 — 2026-12-24
- The times to postpone (1, 5 and 15 minutes) are also visible during a break, instead of an arrow with a menu.
- In Chinese and Japanese, the “Start” button in the notice is no longer squeezed into a circle.

## 3.15 — 2026-12-24
- The notice before a break is larger, highlights “Start” and shows the times to postpone without opening a menu.
- During a break, the countdown says “17 s” instead of a bare number.
- In the settings, each section has an icon in the color of the chosen landscape, and disabled options are easier to read.

## 3.14 — 2026-12-24
- If you have been away from the Mac for two minutes or more when a break is due, or have just come back, it counts as
  taken: it no longer appears in front of an empty chair or greets you when you sit down.
- Postpone 1, 5 or 15 minutes, from the arrow next to “Postpone”, in the notice and during the break.
- Afar no longer comes with a schedule. Anyone already using it keeps theirs.
- VoiceOver announces the break when it starts and ends, and the break’s buttons work with Tab, Space and Return.
- In the menu, the time of the next break is easier to read.

## 3.13 — 2026-12-24
Design adjustments following Apple’s guidelines:
- You can always leave a break: if there is no button to postpone, just hold Esc for two seconds.
- The settings open on the last tab you used, and their minimize and zoom buttons are dimmed.
- Complete menus in the settings: “About Afar”, “Settings…” (⌘,), “Hide”, “Redo” and “Zoom”.
- With “Increase contrast”, the borders and text of the break, the notice and the settings stand out more.
- The countdown is easier to read and the button to remove an app is easier to click.

## 3.12.1 — 2026-12-22
- If the next break falls outside your schedule, the menu no longer announces it: it says when breaks resume. Its notice
  doesn’t appear either.

## 3.12 — 2026-12-22
- Apps not to interrupt: you choose which, and the break waits while you use them. The menu says which one is delaying it.
- The break text changes, with six ideas for short breaks and three for long ones. It can be turned off, and anyone who
  had already written their own text keeps it.
- Option to keep the long break on screen until you click “I’m Back”. Off by default.

## 3.11 — 2026-12-22
- Coast: as it gets dark, the stars come out and the horizon lights up. The cape has rocks, foam and the keeper’s house.
- Mountains: the snow takes the color of the first sun, the last stars fade and a condor flies by.
- Lake: the sailboat heads for a small village on the other shore, the water glitters and there are reeds.
- Desert: cactus silhouettes and a cleaner moon halo, with no stars inside the moon.
- If a display is connected or the resolution changes during a break, the break covers all the screens again.

## 3.10 — 2026-12-22
- Every landscape has four color versions, or one made from your color. Each one remembers its own.
- Desert: new observatory, with a laser that turns on when the dome opens, moonlight on the volcanoes and a dune.
- Lake: more polished clouds, volcano reflection, forest and sailboat.
- Mountains: less regular snow, a cabin with depth and pine trees.

## 3.9 — 2026-12-22
- Three new landscapes, each with its own time of day: mountains at sunrise, lake by day and desert at night.
- “Time of day”: Afar chooses the landscape to match the time of day.
- The coast keeps its colors, in a row of their own. “Dawn” is now called “Sunset”, because the sun goes down.
- The preview in the settings shows each landscape at its best moment.

## 3.8 — 2026-12-22
- The settings use Liquid Glass, the current macOS design. Afar still works on macOS 14 and later, with that version’s design.

## 3.7.1 — 2026-12-22
- Interruptions: clearer text and a complete privacy note.
- The notes and units in the settings are easier to read in light mode.
- Switches respond to a click anywhere in their row.

## 3.7 — 2026-12-22
- The break waits if there is a full-screen video, game or presentation.
- The break waits for you to finish typing, for up to one minute.
- Optional long breaks, to get up: they are off by default and can be turned on in Settings → Breaks.
- “Start” button in the notice, to take the break without waiting.
- The settings have a new tab, Interruptions, with the notice, the waits and inactivity.

## 3.6 — 2026-12-21
- Afar in thirteen languages: Spanish, English, Portuguese, French, German, Italian, Russian, Arabic, Hindi, Simplified
  and Traditional Chinese, Japanese and Korean. It follows the Mac’s language and falls back to English.
- Times and the first day of the week are shown as in the rest of the Mac.
- In Arabic, the app and the break’s landscape run from right to left.

## 3.5 — 2026-12-21
- Preparation for open source: MIT license, README in Spanish and English, and separate development notes.
- New app identifier: `io.github.orecchiante.afar`.

## 3.4 — 2026-12-21
- New “General” tab in the settings, with open at login and the version. “Breaks” is now shorter.

## 3.3.1 — 2026-12-21
- Fixed: the settings window is no longer covered by the Dock. It adapts to the screen, its height can be changed and it
  scrolls if it doesn’t fit.

## 3.3 — 2026-12-21
- If a break gets stuck, Afar closes it by itself so that it doesn’t keep covering the screen.
- Outside the schedule and with breaks off, the app checks the clock every 10 minutes instead of every 30 seconds.
- Repeated code unified.

## 3.2 — 2026-12-21
- The notice before a break fills up with the color of the landscape until the break starts.
- Notice margins fixed: equal space on both sides and a better placed button.

## 3.1 — 2026-12-21
- The notice before a break lets you postpone it, with the same limit as always.
- The notice appears on every screen, with a solid background and a border so that it stands out.
- If the break was waiting for a call to end, the notice says “Pending break”.

## 3.0 — 2026-12-21
- The break waits if there is a call (microphone in use) or if the screen is being shared, recorded or mirrored.
- Small notice 10 seconds before each break; it can be turned off.
- Turned-off breaks are remembered even if the app restarts.
- The menu says when breaks resume outside the schedule, and disables “Restart Timer” when it does nothing.
- The settings open the first time the app is used.
- With the Mac’s “Reduce motion”, the break’s landscape stays still.
- Fixed: with breaks off, the app checked the clock five times per second.

## 2.7 — 2026-12-21
- All the original sounds go down when the break starts and up when it ends (Chord, Wood and Breeze did the opposite).
- The original sounds are equally loud and no longer cut off abruptly.
- The Mac’s sounds are louder and play twice at the end.

## 2.6 — 2026-12-21
- The colored icons have the shine and corners of the original, so that they look like a family.
- The lighthouse stands out more in “Night” and with a very light “Your color”.
- Simpler drawing at small sizes, and a rounded roof on the menu bar lighthouse.

## 2.5 — 2026-12-21
- Break: the text no longer jumps at the end and there is time to read “Done!”.
- Break: the Esc key postpones, and the button disappears in the last few seconds.
- Break: the text grows on large screens; with several displays it only appears on the one in use.
- Break: larger message, and a countdown in seconds when less than a minute is left.

## 2.4.1 — 2026-12-21
- Fixed: the menu bar menu was missing space below the last option.
- Fixed: with one display above another, the menu could open on the wrong screen.

## 2.4 — 2026-12-21
- Clearer settings: new text, short day names and a title for the landscapes block.
- Two notes explain that watching a video doesn’t count as being away and that the landscape also changes the icon.
- Options that depend on a switch that is off are dimmed entirely.
- Clearer default break message.

## 2.3 — 2026-12-21
- Clearer menu: “Take a Break Now”, “Turn Off Breaks”, “Restart Timer” and “Quit Afar”, separate from the settings.
- The menu shows the time left until the next break in minutes.
- The menu bar lighthouse is dimmed while breaks are off.

## 2.2.1 — 2026-12-21
- The version is shown in the settings (Breaks → General) and no longer in the menu bar menu.

## 2.2 — 2026-12-21
- The app icon takes the colors of the chosen landscape, also with “Your color”. “Blue hour” keeps the original.
- The landscape samples are centered in the settings; the “Your color” picker sits on top of its sample.

## 2.1 — 2026-12-21
- The break also plays a sound when it ends. The five original sounds have their own ending, with the melody reversed;
  the Mac’s are repeated.
- Choosing or listening to a sound in the settings plays both the start and the end.

## 2.0.1 — 2026-12-21
- Fixed: watching a video without touching the Mac was taken as rest and restarted the timer, so the break never came.
- The timer restarts after 10 minutes without using the Mac (it was 5), so that reading isn’t mistaken for being away.

## 2.0 — 2026-12-21
- New break screen: a sea, a sun that sets as time passes and a lighthouse that turns on at the end. Four landscapes and
  one made from your own color.
- The landscape is drawn with shapes instead of images: the break uses ~20 MB.
- New icon: a lighthouse, also in the menu bar.
- Settings redesigned in two tabs, with a landscape preview.
- Sound picker: five original sounds and the Mac’s own.
- Fixed: the settings appear in the Dock, and “Settings…” brings the window to the front if it was already open.
- Fixed: a number typed without pressing Return was lost.
- Fixed: an overdue break could appear when the Mac woke up.
- Fixed: “Start break now” turned breaks back on when they were off.
- Copy, paste and close from the keyboard work in the settings.
