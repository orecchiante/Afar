import AppKit

// Un mismo programa con tres papeles:
//  - sin argumentos: icono de la barra + reloj (siempre encendido, muy ligero)
//  - --break: ventana de pausa (se cierra al terminar la pausa)
//  - --settings: ventana de ajustes (se cierra al cerrar la ventana)
//  - --menu: menú del icono de la barra (se cierra al elegir una opción)
let app = NSApplication.shared
let args = CommandLine.arguments
let delegate: NSApplicationDelegate
if args.contains(Helper.breakArg) {
    delegate = BreakHelperDelegate()
} else if args.contains(Helper.menuArg) {
    delegate = MenuHelperDelegate()
} else if args.contains(Helper.settingsArg) {
    delegate = SettingsHelperDelegate()
} else {
    delegate = AppDelegate()
}
app.delegate = delegate
app.setActivationPolicy(.accessory) // sin icono en el Dock
app.run()
