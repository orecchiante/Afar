<div align="center">

<img src="docs/img/icono.png" width="128" alt="Afar icon: a lighthouse over the sea">

# Afar

**A break by the sea to rest your eyes.**

A free, open source menu bar app for macOS.

[Español](README.es.md)

</div>

![An Afar break: a sea at dusk with a lighthouse](docs/img/en/pausa.png)

Every 20 minutes, Afar invites you to look into the distance for 20 seconds. A landscape that changes as time
passes fills the screen. On the coast, for example, the sun sets just as the break ends, and the lighthouse turns on.
A faint line shows its path, so one glance tells you how much is left.

![The four landscapes: mountains at sunrise, lake by day, coast at sunset, and desert at night](docs/img/escenarios.png)

## What it does
- **Warns you first.** Ten seconds before a break, a small notice fills up. You can postpone it
  (the time you choose, 5, or 15 minutes) or start right away from there.
- **Knows when to wait.** The break waits if you are on a call, sharing your screen, watching a full-screen video or typing.
  It also waits while you use the apps you choose, such as the one for your online classes.
  Calls are detected on macOS 14.2 or later.
- **You can always leave.** Esc postpones the break and, once it can no longer be postponed, holding it for two seconds
  closes it.
- **Long breaks, if you want them.** For example, five minutes every third break, to get up and move around.
  It can stay on screen until you are back.
- **Doesn’t always say the same thing.** Each break brings a different idea: blink, relax your shoulders, breathe. Or write your own.
- **Understands when you are away.** Stop using your Mac and the timer starts over. If you were away when a break was due, it counts as taken. Watching a video does not count as being away.
- **Respects your schedule.** Choose the days and hours when you want breaks.
- **Adapts to you.** Four landscapes, which can follow the time of day, and five original sounds. Each landscape
  comes in four color versions, or one made from your own color.
- **Speaks your language.** English, Spanish, Portuguese, French, German, Italian, Russian, Arabic, Hindi, Chinese
  (Simplified and Traditional), Japanese and Korean. It follows your Mac’s language.
- **Barely noticeable.** It uses about 13 MB of memory while waiting.

<img src="docs/img/en/aviso.png" width="544" alt="Notice before a break: time left, the Start button, the minutes to postpone, and the landscape coming up">

| Breaks | Appearance |
| --- | --- |
| <img src="docs/img/en/ajustes-pausas.png" width="380" alt="Break settings"> | <img src="docs/img/en/ajustes-apariencia.png" width="380" alt="Appearance settings"> |

## Install
You need macOS 14 or later.

1. Download the `.dmg` file from the [latest release](https://github.com/orecchiante/Afar/releases/latest).
2. Open it and drag Afar to Applications.
3. Open Afar. The first time, macOS will say it cannot verify the app, because it is not registered with Apple (a paid
   service). If you trust it, go to System Settings → Privacy & Security, scroll down to Security and click “Open Anyway”.

Look for the lighthouse in the menu bar. It has been tested on a Mac with Apple silicon; an Intel version is included, untested.

To remove it, choose “Quit Afar” in its menu and drag the app from Applications to the Trash.

### Build it
With Xcode 26 or later, in Terminal:

```bash
git clone https://github.com/orecchiante/Afar.git
cd Afar
./build.sh install
```

## Privacy
Afar does not connect to the internet or collect data. To know whether you are on a call or sharing your screen, it only
asks macOS if the microphone or screen capture is on. To avoid interrupting you, it also asks whether an app fills
the screen or keeps it on, which app you are using, if you chose any not to interrupt, and when you last pressed a key, not which one. It does not listen or watch, and it needs no permissions.

## Contributing
Bug reports and ideas are welcome in [Issues](https://github.com/orecchiante/Afar/issues), in English or Spanish. This is a
personal project made in spare time, with help from AI, so replies may take a while. The translations were
made with AI: if you speak one of these languages and something sounds off, please say so. Development notes (in Spanish):
[docs/DESARROLLO.md](docs/DESARROLLO.md).

Afar is a reminder, not a medical product. If your eyes bother you, see a professional.

## License
[MIT](LICENSE)
