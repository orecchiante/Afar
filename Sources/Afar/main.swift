import AppKit

// Un mismo programa con seis papeles:
//  - sin argumentos: icono de la barra + reloj (siempre encendido, muy ligero)
//  - --break: ventana de pausa (se cierra al terminar la pausa)
//  - --settings: ventana de ajustes (se cierra al cerrar la ventana)
//  - --menu: menú del icono de la barra (se cierra al elegir una opción)
//  - --warn: aviso pequeño unos segundos antes de la pausa
//  - --icon: pone a la app el icono del paisaje elegido y termina
let app = NSApplication.shared
let args = CommandLine.arguments
if let i = args.firstIndex(of: "--snapshot") {
    Prefs.registerDefaults()
    renderSnapshot(Array(args[(i + 1)...]))
}
if args.contains(Helper.iconArg) {
    Prefs.registerDefaults()
    AppIcon.save()
    exit(0)
}
let delegate: NSApplicationDelegate
if args.contains(Helper.breakArg) {
    delegate = BreakHelperDelegate()
} else if args.contains(Helper.menuArg) {
    delegate = MenuHelperDelegate()
} else if args.contains(Helper.warnArg) {
    delegate = WarningHelperDelegate()
} else if args.contains(Helper.settingsArg) {
    delegate = SettingsHelperDelegate()
} else {
    delegate = AppDelegate()
}
app.delegate = delegate
// Solo los ajustes aparecen en el Dock y en ⌘Tab: son una ventana normal que hay que poder reencontrar.
app.setActivationPolicy(args.contains(Helper.settingsArg) ? .regular : .accessory)
app.run()
