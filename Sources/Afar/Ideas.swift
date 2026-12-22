import Foundation

/// Los textos de la pausa. Si se eligió «Ir cambiando el texto», cada pausa trae el siguiente de la lista.
enum Ideas {
    typealias Idea = (title: String, message: String)

    private static var short: [Idea] {
        [(L("Descansa los ojos"), L("Mira a más de 6 metros y parpadea varias veces")),
         (L("Busca el horizonte"), L("Mira lo más lejano que veas por la ventana")),
         (L("Suelta los hombros"), L("Déjalos caer mientras miras a lo lejos")),
         (L("Parpadea despacio"), L("Cierra los ojos un momento y vuelve a mirar lejos")),
         (L("Respira hondo"), L("Suelta el aire lentamente y mira a lo lejos")),
         (L("Descansa las manos"), L("Suelta el teclado y el mouse, y mira a lo lejos"))]
    }

    private static var long: [Idea] {
        [(L("Levántate un momento"), L("Estira las piernas, toma agua y mira a lo lejos")),
         (L("Camina un poco"), L("Da una vuelta y asómate a una ventana")),
         (L("Estírate con calma"), L("Sube los brazos, suelta el cuello y respira hondo"))]
    }

    /// El texto de la pausa que empieza. Las largas llevan su propia cuenta: si la compartieran, al ser una de cada
    /// tantas podría tocarles siempre la misma.
    static func next(isLong: Bool) -> Idea {
        let ideas = isLong ? long : short
        guard Prefs.d.bool(forKey: Prefs.varyText) else {
            return isLong ? ideas[0] : (Prefs.d.string(forKey: Prefs.breakTitle) ?? "", Prefs.d.string(forKey: Prefs.breakMessage) ?? "")
        }
        let key = isLong ? Prefs.nextLongIdea : Prefs.nextIdea
        let i = max(0, Prefs.d.integer(forKey: key)) % ideas.count
        Prefs.d.set((i + 1) % ideas.count, forKey: key)
        return ideas[i]
    }
}
