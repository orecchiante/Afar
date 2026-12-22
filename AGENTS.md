# Afar: instrucciones para agentes de IA

Vale para todos los agentes; `CLAUDE.md` solo importa este archivo. App propia de macOS, en
Swift, que recuerda hacer pausas. Qué hace, cómo compilar y ajustes: `README.md`.

- **El usuario no usa la terminal:** ejecuta tú los comandos y explica el resultado con sencillez.
- **La prioridad es gastar poca memoria.** El proceso principal nunca dibuja ventanas; la pausa y
  los ajustes se abren como procesos aparte que se cierran al terminar. No rompas esa separación.
- **Dónde está cada cosa:** la lógica de tiempos en `Sources/AfarCore`, con pruebas en `Tests`;
  la app en `Sources/Afar`.
- **Antes de dar algo por terminado:** `swift test` y `./build.sh`.
- **Al terminar una actualización, instálala** con `./build.sh install` y comprueba que quede abierta. Reemplaza la app que
  el usuario usa a diario: hazlo solo si la versión es estable y pasó las pruebas.
- **Antes de cambiar la pausa o los ajustes, míralos:** `--snapshot` guarda la pausa como imagen (ver `README.md`).
- Si cambia la versión, actualiza `VERSION` y `CHANGELOG.md`.
- **Después de instalar, guarda y sube los cambios** (commit y push) hasta dejarlos en `main` en GitHub, sin preguntar.
