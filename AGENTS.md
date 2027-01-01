# Afar: instrucciones para agentes de IA

Vale para todos los agentes; `CLAUDE.md` solo importa este archivo. App de macOS, en Swift, que recuerda hacer pausas.
Qué hace: `README.es.md`. Cómo está hecha, compilar y probar: `docs/DEVELOPMENT.md`.

- **Si existe `AGENTS.local.md`, léelo también:** son las reglas de quien usa esta copia, y no se suben a GitHub.
- **La prioridad es gastar poca memoria.** El proceso principal nunca dibuja ventanas; la pausa, el aviso, el menú y
  los ajustes se abren como procesos aparte que se cierran al terminar. No rompas esa separación.
- **Dónde está cada cosa:** la lógica de tiempos en `Sources/AfarCore`, con pruebas en `Tests`;
  la app en `Sources/Afar`.
- **Antes de dar algo por terminado:** `swift test` y `./build.sh`.
- **Antes de cambiar la pausa o los ajustes, míralos:** `--snapshot` guarda la pausa como imagen (ver `docs/DEVELOPMENT.md`).
- **Los textos que ve el usuario** van con `L("…")` y traducidos a todos los idiomas (ver «Languages» en `docs/DEVELOPMENT.md`).
- **Lo público va en inglés por defecto:** portada, `CHANGELOG.md`, guía, versiones y descripción de GitHub, y mensajes de commit.
- Si cambia la versión, actualiza `VERSION` y `CHANGELOG.md`.
- `README.md` (en inglés, la portada de GitHub) y `README.es.md` dicen lo mismo: cambia los dos.
