<div align="center">

<img src="docs/img/icono.png" width="128" alt="Afar icon: a lighthouse over the sea">

# Afar

**A break by the sea to rest your eyes.**

A free, open source menu bar app for macOS.

[Español](README.md)

</div>

![An Afar break: a sea at dusk with a lighthouse](docs/img/pausa.png)

Every 20 minutes, Afar invites you to look into the distance for 20 seconds. A sea with a lighthouse fills the screen: the
sun sinks as time passes, sets just as the break ends, and the lighthouse turns on.

## What it does
- **Warns you first.** Ten seconds before a break, a small notice fills up. You can postpone from there.
- **Knows when to wait.** If your microphone is in use or you are sharing your screen, the break waits.
- **Understands when you are away.** Stop using your Mac and the timer starts over. Watching a video does not count as being away.
- **Respects your schedule.** Choose the days and hours when you want breaks.
- **Adapts to you.** Four landscapes, or one made from your own color, and five original sounds.
- **Barely noticeable.** It uses about 13 MB of memory while waiting.

<img src="docs/img/aviso.png" width="246" alt="Notice before a break, with a postpone button">

| Breaks | Appearance |
| --- | --- |
| <img src="docs/img/ajustes-pausas.png" width="380" alt="Break settings"> | <img src="docs/img/ajustes-apariencia.png" width="380" alt="Appearance settings"> |

## Install
For now you need to build it yourself. You need macOS 14 or later and a version of Xcode that supports Icon Composer
(26 or later). In Terminal:

```bash
git clone https://github.com/orecchiante/Afar.git
cd Afar
./build.sh install
```

Afar goes into Applications and opens by itself: look for the lighthouse in the menu bar. It has been tested on a Mac with
Apple silicon. **The app is currently only available in Spanish.**

## Privacy
Afar does not connect to the internet or collect data. To know whether you are on a call or sharing your screen, it only
asks macOS if the microphone or screen capture is on. It does not listen or watch, and it needs no permissions.

## Contributing
Bug reports and ideas are welcome in [Issues](https://github.com/orecchiante/Afar/issues), in English or Spanish. This is a
personal project made in spare time, with help from AI, so replies may take a while. Development notes (in Spanish):
[docs/DESARROLLO.md](docs/DESARROLLO.md).

Afar is a reminder, not a medical product. If your eyes bother you, see a professional.

## License
[MIT](LICENSE)
