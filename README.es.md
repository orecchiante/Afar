<div align="center">

<img src="docs/img/icono.png" width="128" alt="Icono de Afar: un faro sobre el mar">

# Afar

**Una pausa frente al mar para descansar la vista.**

App gratuita y de código abierto para la barra de menús de macOS.

[English](README.md)

</div>

![Pausa de Afar: un mar al atardecer con un faro](docs/img/pausa.png)

Cada 20 minutos, Afar te invita a mirar lejos durante 20 segundos. En la pantalla aparece un paisaje que cambia
a medida que pasa el tiempo. En la costa, por ejemplo, el sol se esconde justo cuando termina la pausa y el faro se enciende.
Una línea tenue muestra su camino: con una mirada sabes cuánto falta.

![Los cuatro paisajes: cordillera al amanecer, lago de día, costa al atardecer y desierto de noche](docs/img/escenarios.png)

## Qué hace
- **Avisa antes.** Diez segundos antes aparece un aviso que se va llenando. Desde ahí puedes posponerla
  (el tiempo que elijas, 5 o 15 minutos) o empezar ya.
- **Sabe cuándo esperar.** La pausa espera si estás en una llamada, compartes la pantalla, ves un video a pantalla completa
  o estás escribiendo. También mientras usas las apps que elijas, por ejemplo la de tus clases en línea.
  Las llamadas se detectan desde macOS 14.2.
- **Siempre puedes salir.** Esc pospone la pausa y, si ya no se puede posponer, mantenerlo pulsado dos segundos la cierra.
- **Pausas largas, si quieres.** Por ejemplo, una de cinco minutos cada tres pausas, para levantarte y moverte.
  Puede quedarse en pantalla hasta que vuelvas.
- **No repite siempre lo mismo.** Cada pausa trae una idea distinta: parpadear, soltar los hombros, respirar. O escribe la tuya.
- **Entiende tus ausencias.** Si dejas de usar el Mac, el contador vuelve a empezar, y si estabas lejos cuando tocaba una pausa, cuenta como hecha. Ver un video no cuenta como ausencia.
- **Respeta tu horario.** Eliges los días y las horas en que quieres pausas.
- **Se adapta a ti.** Cuatro paisajes, que puedes dejar que cambien según la hora, y cinco sonidos propios. Cada paisaje
  tiene cuatro versiones de color, o una a partir del tuyo.
- **Habla tu idioma.** Español, inglés, portugués, francés, alemán, italiano, ruso, árabe, hindi, chino (simplificado y
  tradicional), japonés y coreano. Usa el idioma del Mac.
- **Casi no se nota.** Ocupa unos 13 MB de memoria mientras espera.

<img src="docs/img/aviso.png" width="570" alt="Aviso previo: cuánto falta, el botón Empezar, los minutos para posponer y el paisaje que viene">

| Pausas | Apariencia |
| --- | --- |
| <img src="docs/img/ajustes-pausas.png" width="380" alt="Ajustes de las pausas"> | <img src="docs/img/ajustes-apariencia.png" width="380" alt="Ajustes de apariencia"> |

## Instalar
Necesitas macOS 14 o posterior.

1. Descarga el archivo `.dmg` de la [última versión](https://github.com/orecchiante/Afar/releases/latest).
2. Ábrelo y arrastra Afar a Aplicaciones.
3. Abre Afar. La primera vez, macOS avisará de que no puede verificarla, porque no está registrada ante Apple (es un servicio
   de pago). Si confías en ella, ve a Ajustes del Sistema → Privacidad y seguridad, baja hasta Seguridad y pulsa «Abrir igualmente».

Busca el faro en la barra de menús. Se ha probado en un Mac con chip de Apple; también incluye una versión para Intel, sin probar.

Para quitarla, elige «Salir de Afar» en su menú y arrastra la app de Aplicaciones a la Papelera.

### Compilarla
Con Xcode 26 o posterior, en la Terminal:

```bash
git clone https://github.com/orecchiante/Afar.git
cd Afar
./build.sh install
```

## Privacidad
Afar no se conecta a internet ni recoge datos. Para saber si estás en una llamada o compartiendo la pantalla, solo
consulta a macOS si el micrófono o la captura están encendidos. Para no interrumpirte, también consulta si una app ocupa toda la
pantalla o la mantiene encendida, qué app estás usando, si elegiste
alguna en la que no interrumpir, y cuándo pulsaste la última tecla, no cuál. No escucha ni mira nada, y no pide permisos.

## Participar
Los errores y las ideas son bienvenidos en [Issues](https://github.com/orecchiante/Afar/issues). Es un proyecto personal
hecho en ratos libres, con ayuda de IA, así que la respuesta puede tardar. Las traducciones se
hicieron con IA: si hablas uno de esos idiomas y algo suena raro, avisa. Cómo está hecha y cómo probarla:
[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) (en inglés).

Afar es un recordatorio, no un producto médico. Si tienes molestias en la vista, consulta a un profesional.

## Licencia
[MIT](LICENSE)
