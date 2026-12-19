# Descanso

App de barra de menús (sin icono en el Dock) que sustituye a BreakTimer: pausa de 20 s cada 20 min,
horario 10:00–23:00, posponer 1 minuto una sola vez, reinicio tras 5 min de inactividad, campanilla al empezar. Icono en `Resources/Descanso.icon` (Icon Composer), sonido en `Tools/make-sounds.swift`.

- Compilar: `./build.sh`  ·  Compilar e instalar en /Applications: `./build.sh install`
- Pruebas de la lógica: `swift test`
- Versión: archivo `VERSION` (cambios en `CHANGELOG.md`). Se ve al final del menú de la app.
- Ajustes guardados en `defaults read local.fer.descanso`
- Modo de prueba (apagado por defecto): `defaults write local.fer.descanso debugHooks -bool true`

## Cómo ahorra memoria
Un mismo programa con tres papeles: el proceso principal (icono + reloj, ~12 MB) nunca dibuja ventanas.
La pausa (`--break`) y los ajustes (`--settings`) se abren como procesos ayudantes que se cierran al
terminar, así la memoria que cuesta dibujar ventanas se devuelve entera al sistema.
