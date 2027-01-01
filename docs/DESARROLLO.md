# Desarrollo

- Compilar: `./build.sh`  ·  Compilar e instalar en /Applications: `./build.sh install`
- Pruebas de la lógica: `swift test`
- Crear el instalador: `./build.sh dmg` (Apple e Intel, en `build/`)
- Publicar una versión: con `VERSION` y `CHANGELOG.md` al día y subidos a `main`, `git tag v3.24 && git push origin v3.24`.
  GitHub la prueba, crea el DMG y lo pone en Releases con las novedades del historial (`.github/workflows/publicar.yml`).
- Versión: archivo `VERSION` (cambios en `CHANGELOG.md`). Se ve en Ajustes → General.
- Ajustes guardados: `defaults read io.github.orecchiante.afar`

## Dónde está cada cosa
| Archivo | Contenido |
| --- | --- |
| `Sources/AfarCore/BreakScheduler.swift` | Cuándo toca pausa (sin interfaz, con pruebas) |
| `Sources/Afar/AppDelegate.swift` | Proceso principal: icono de la barra y reloj |
| `Sources/Afar/Interruption.swift` | Detecta llamadas, pantalla compartida, videos a pantalla completa y si se está escribiendo |
| `Sources/Afar/Ideas.swift` | Los textos de la pausa y cuál toca |
| `Sources/Afar/Warning.swift` | Aviso antes de la pausa |
| `Sources/Afar/ScreenUse.swift` | Detecta si hay un video en pantalla |
| `Sources/Afar/Helpers.swift` | Procesos ayudantes: pausa, ajustes y menú |
| `Sources/AfarCore/DayPart.swift` | Qué momento del día es, para «Según la hora» |
| `Sources/Afar/Landscape.swift` | Los paisajes, sus colores y su movimiento; la costa |
| `Sources/Afar/Scenes.swift` | Cordillera, lago y desierto |
| `Sources/Afar/AppIcon.swift` | Icono de la app con los colores del paisaje |
| `Sources/Afar/BreakWindows.swift` | Pantalla de pausa |
| `Sources/Afar/SettingsWindow.swift` | Ventana de ajustes |
| `Sources/Afar/Sounds.swift` | Sonidos propios y del Mac |
| `scripts/generate-icon.swift` | Capas del icono (`Resources/Afar.icon`, Icon Composer) |
| `Tools/make-sounds.swift` | Generador de los sonidos de `Resources/Sonidos` |

## Cómo ahorra memoria
El proceso principal (icono y reloj, ~13 MB) nunca dibuja ventanas. La pausa (`--break`), los ajustes
(`--settings`), el menú (`--menu`) y el aviso previo (`--warn`) se abren como procesos ayudantes que se cierran al terminar, así la
memoria que cuesta dibujar se devuelve entera al sistema.

La pausa ocupa ~18 MB mientras se ve y los ajustes ~40 (vacías ya ocupan ~11 y ~22). Cada pestaña de los ajustes
se construye al abrirla, y las ventanas usan sRGB, el espacio de los colores del paisaje, para no convertirlos. El paisaje son formas y degradados:
no usar imágenes ni máscaras a pantalla completa, que con dos monitores la subían a 195 MB.
Para medirla: `footprint <pid>` del proceso `Afar --break`.

## Para probar
- Ver la pausa como imagen, sin mostrarla: `build/Afar.app/Contents/MacOS/Afar --snapshot pausa.png horaAzul 0.8`
  (paisaje `cordillera`, `lago`, `costa`, `desierto` o `segunLaHora`, con su color si se quiere: `lago/otono`, `lago/#a8452f`; progreso de 0 a 1; opcional: ancho y alto).
- Ver el icono de un paisaje: `build/Afar.app/Contents/MacOS/Afar --snapshot icono.png icono alba`
- Los cuatro paisajes juntos, como en el `README`: `build/Afar.app/Contents/MacOS/Afar --snapshot docs/img/escenarios.png escenarios`
- Las versiones de color (`Tone`, en `Landscape.swift`) cambian el tono de cada pieza, nunca su luz: así el texto se lee igual en todas.
- Ver la app como con «Aumentar contraste»: añade `-debugIncreaseContrast YES` al abrirla.
- Modo de prueba (apagado por defecto): `defaults write io.github.orecchiante.afar debugHooks -bool true`

## Idiomas
- En el código, los textos se escriben en español dentro de `L("…")`. Ese texto es la clave de
  `Resources/Localizable.xcstrings`, donde están todas las traducciones (se puede editar con Xcode).
- Un texto nuevo debe estar en todos los idiomas: lo comprueba `swift test`. Si el Mac usa otro idioma, Afar aparece en inglés.
- Para ver la app en otro idioma: `build/Afar.app/Contents/MacOS/Afar --settings -AppleLanguages "(de)"`. Para el
  árabe, que va de derecha a izquierda, añade `-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES`.
- Las traducciones las hizo una IA y no las han revisado hablantes nativos.

## Limitaciones conocidas
- La app no está firmada con una cuenta de desarrollador de Apple: quien la descarga debe autorizarla la primera vez.
- `build.sh` anota en la app la versión de macOS de las herramientas (`vtool`) para que use Liquid Glass; el mínimo sigue
  siendo macOS 14. Compilada solo con `swift build`, se ve con el diseño antiguo.
- La pantalla compartida se detecta con una función de macOS que no es pública (`Interruption.swift`). Si un día
  desaparece, Afar sigue funcionando, pero deja de notarlo. También impide publicar la app en la Mac App Store.
- «A pantalla completa» solo cuenta si la app de delante es un juego o si algo impide que la pantalla se apague (como hacen
  los videos y las presentaciones). Así, quien trabaja a pantalla completa sigue teniendo pausas. Con una app que mantiene la
  pantalla encendida siempre, como Amphetamine, sí esperaría.
- Una llamada se reconoce por el micrófono, desde macOS 14.2 (antes, Afar no lo consulta): si solo se escucha, Afar puede no notarla. Para eso están las «apps en las que no
  interrumpir», que cuentan solo mientras son la app de delante: al pasar a otra, la pausa llega a los pocos segundos.
- La pausa larga que espera el regreso avisa al proceso principal (`waitingForReturn`) al llegar a cero. Sin ese aviso, la
  tomaría por una pausa pegada y la cerraría.
