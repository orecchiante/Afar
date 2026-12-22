# Afar

App de barra de menús para macOS 14 o posterior que recuerda descansar la vista: por defecto, 20 s cada 20 min
entre las 10:00 y las 23:00.

Suena al empezar y al terminar; si se pospone (botón o Esc), no suena el final.

Avisa 10 s antes, y desde el aviso se puede posponer. Si hay una llamada o se comparte la pantalla, la pausa espera a que termine.

Si no se usa el Mac durante 10 min, el contador empieza de cero. Con un video en marcha sigue contando, salvo
que la pantalla esté apagada o bloqueada.

Durante la pausa se ve un mar con un faro. El sol baja a medida que pasa el tiempo, se esconde justo al
terminar, y el faro se enciende.

- Compilar: `./build.sh`  ·  Compilar e instalar en /Applications: `./build.sh install`
- Pruebas de la lógica: `swift test`
- Versión: archivo `VERSION` (cambios en `CHANGELOG.md`). Se ve en Ajustes → Pausas → General.
- Ajustes guardados: `defaults read local.fer.afar`

## Dónde está cada cosa
| Archivo | Contenido |
| --- | --- |
| `Sources/AfarCore/BreakScheduler.swift` | Cuándo toca pausa (sin interfaz, con pruebas) |
| `Sources/Afar/AppDelegate.swift` | Proceso principal: icono de la barra y reloj |
| `Sources/Afar/Interruption.swift` | Detecta llamadas y pantalla compartida |
| `Sources/Afar/Warning.swift` | Aviso antes de la pausa |
| `Sources/Afar/ScreenUse.swift` | Detecta si hay un video en pantalla |
| `Sources/Afar/Helpers.swift` | Procesos ayudantes: pausa, ajustes y menú |
| `Sources/Afar/Landscape.swift` | El paisaje y sus colores |
| `Sources/Afar/AppIcon.swift` | Icono de la app con los colores del paisaje |
| `Sources/Afar/BreakWindows.swift` | Pantalla de pausa |
| `Sources/Afar/SettingsWindow.swift` | Ventana de ajustes |
| `Sources/Afar/Sounds.swift` | Sonidos propios y del Mac |
| `scripts/generate-icon.swift` | Capas del icono (`Resources/Afar.icon`, Icon Composer) |
| `Tools/make-sounds.swift` | Generador de los sonidos de `Resources/Sonidos` |

## Cómo ahorra memoria
El proceso principal (icono y reloj, ~12 MB) nunca dibuja ventanas. La pausa (`--break`), los ajustes
(`--settings`) y el menú (`--menu`) se abren como procesos ayudantes que se cierran al terminar, así la
memoria que cuesta dibujar se devuelve entera al sistema.

La pausa ocupa ~20 MB mientras se ve (una ventana vacía ya ocupa ~10). El paisaje son formas y degradados:
no usar imágenes ni máscaras a pantalla completa, que con dos monitores la subían a 195 MB.
Para medirla: `footprint <pid>` del proceso `Afar --break`.

## Para probar
- Ver la pausa como imagen, sin mostrarla: `build/Afar.app/Contents/MacOS/Afar --snapshot pausa.png horaAzul 0.8`
  (paisaje `horaAzul`, `alba`, `fiordo`, `noche` o un color como `#a8452f`; progreso de 0 a 1; opcional: ancho y alto).
- Ver el icono de un paisaje: `build/Afar.app/Contents/MacOS/Afar --snapshot icono.png icono alba`
- Modo de prueba (apagado por defecto): `defaults write local.fer.afar debugHooks -bool true`
