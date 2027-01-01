# Development

- Build: `./build.sh`  ·  Build and install in /Applications: `./build.sh install`
- Logic tests: `swift test`
- Create the installer: `./build.sh dmg` (Apple silicon and Intel, in `build/`)
- Publish a version: with `VERSION` and `CHANGELOG.md` up to date and pushed to `main`, `git tag v3.24 && git push origin v3.24`.
  GitHub tests it, creates the DMG and adds it to Releases with the notes from the changelog (`.github/workflows/release.yml`).
- Version: `VERSION` file (changes in `CHANGELOG.md`). Shown in Settings → General.
- Saved settings: `defaults read io.github.orecchiante.afar`
- Code comments are in Spanish.

## Where things are
| File | Contents |
| --- | --- |
| `Sources/AfarCore/BreakScheduler.swift` | When a break is due (no interface, with tests) |
| `Sources/Afar/AppDelegate.swift` | Main process: menu bar icon and clock |
| `Sources/Afar/Interruption.swift` | Detects calls, screen sharing, full-screen videos and typing |
| `Sources/Afar/Ideas.swift` | The break texts and which one is next |
| `Sources/Afar/Warning.swift` | Notice before the break |
| `Sources/Afar/ScreenUse.swift` | Detects whether a video is playing on screen |
| `Sources/Afar/Helpers.swift` | Helper processes: break, settings and menu |
| `Sources/AfarCore/DayPart.swift` | Which part of the day it is, for “Time of day” |
| `Sources/Afar/Landscape.swift` | The landscapes, their colors and movement; the coast |
| `Sources/Afar/Scenes.swift` | Mountains, lake and desert |
| `Sources/Afar/AppIcon.swift` | App icon in the colors of the landscape |
| `Sources/Afar/BreakWindows.swift` | Break screen |
| `Sources/Afar/SettingsWindow.swift` | Settings window |
| `Sources/Afar/Sounds.swift` | Original sounds and the Mac’s |
| `scripts/generate-icon.swift` | Icon layers (`Resources/Afar.icon`, Icon Composer) |
| `Tools/make-sounds.swift` | Generator for the sounds in `Resources/Sonidos` |

## How it saves memory
The main process (icon and clock, ~13 MB) never draws windows. The break (`--break`), the settings (`--settings`), the menu
(`--menu`) and the notice before a break (`--warn`) open as helper processes that quit when they are done, so all the memory
that drawing takes goes back to the system.

The break uses ~18 MB while visible and the settings ~40 (empty, they already use ~11 and ~22). Each settings tab is built
when it is opened, and the windows use sRGB, the color space of the landscapes, to avoid converting them. The landscape is made
of shapes and gradients: don’t use full-screen images or masks, which took it up to 195 MB with two displays.
To measure it: `footprint <pid>` on the `Afar --break` process.

## Trying things out
- See the break as an image, without showing it: `build/Afar.app/Contents/MacOS/Afar --snapshot break.png horaAzul 0.8`
  (landscape `cordillera`, `lago`, `costa`, `desierto` or `segunLaHora`, with a color if you like: `lago/otono`,
  `lago/#a8452f`; progress from 0 to 1; optional: width and height).
- See a landscape’s icon: `build/Afar.app/Contents/MacOS/Afar --snapshot icon.png icono alba`
- The four landscapes together, as in the `README`: `build/Afar.app/Contents/MacOS/Afar --snapshot docs/img/escenarios.png escenarios`
- The color versions (`Tone`, in `Landscape.swift`) change the hue of each piece, never its lightness, so the text is equally
  readable in all of them.
- See the app as with “Increase contrast”: add `-debugIncreaseContrast YES` when opening it.
- Test mode (off by default): `defaults write io.github.orecchiante.afar debugHooks -bool true`

## Languages
- In the code, texts are written in Spanish inside `L("…")`. That text is the key in `Resources/Localizable.xcstrings`,
  which holds all the translations (it can be edited with Xcode).
- A new text must exist in every language: `swift test` checks it. If the Mac uses another language, Afar appears in English.
- To see the app in another language: `build/Afar.app/Contents/MacOS/Afar --settings -AppleLanguages "(de)"`. For Arabic,
  which runs from right to left, add `-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES`.
- The translations were made by an AI and have not been reviewed by native speakers.

## Known limitations
- The app is not signed with an Apple developer account: anyone who downloads it has to allow it the first time.
- `build.sh` records the macOS version of the tools in the app (`vtool`) so that it uses Liquid Glass; the minimum is still
  macOS 14. Built only with `swift build`, it has the old design.
- Screen sharing is detected with a macOS function that is not public (`Interruption.swift`). If it ever disappears, Afar keeps
  working but stops noticing it. It also rules out the Mac App Store.
- “Full screen” only counts if the app in front is a game or if something keeps the display from turning off (as videos and
  presentations do). This way, people who work in full screen still get breaks. With an app that always keeps the display on,
  such as Amphetamine, the break would wait.
- A call is recognized by the microphone, on macOS 14.2 or later (Afar doesn’t check it on earlier versions): if you are only
  listening, Afar may not notice. That is what “apps not to interrupt” are for. They only count while they are the app in front:
  when you switch to another, the break comes within a few seconds.
- The long break that waits for your return tells the main process (`waitingForReturn`) when it reaches zero. Without that, the
  main process would take it for a stuck break and close it.
