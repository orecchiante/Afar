import XCTest

/// Revisa `Resources/Localizable.xcstrings`: que no falte ninguna traducción ni se pierda un dato por el camino.
final class LocalizationTests: XCTestCase {
    private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// Clave → idioma → textos (varios si hay plurales).
    private func catalog() throws -> [String: [String: [String]]] {
        let data = try Data(contentsOf: root.appendingPathComponent("Resources/Localizable.xcstrings"))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try XCTUnwrap(json["strings"] as? [String: [String: Any]])
        func values(_ node: Any) -> [String] {
            guard let node = node as? [String: Any] else { return [] }
            return node.flatMap { $0.key == "value" ? [$0.value as? String ?? ""] : values($0.value) }
        }
        return strings.mapValues { ($0["localizations"] as? [String: Any] ?? [:]).mapValues(values) }
    }

    /// Los huecos de un texto, sin importar el orden: «%1$@» y «%@» valen igual.
    private func placeholders(_ text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: "%(?:\\d+\\$)?(@|lld)")
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { String(text[Range($0.range(at: 1), in: text)!]) }.sorted()
    }

    func testEveryLanguageIsComplete() throws {
        let catalog = try catalog()
        let languages = Set(catalog.values.flatMap(\.keys))
        XCTAssertGreaterThan(languages.count, 1)
        for (key, translations) in catalog {
            XCTAssertEqual(Set(translations.keys), languages, "Faltan idiomas en «\(key)»")
            for (language, texts) in translations {
                XCTAssertFalse(texts.isEmpty, "«\(key)» está vacío en \(language)")
                for text in texts {
                    XCTAssertFalse(text.isEmpty, "«\(key)» está vacío en \(language)")
                    XCTAssertEqual(placeholders(text), placeholders(key), "Datos distintos en «\(key)», \(language)")
                }
            }
        }
    }

    func testCatalogMatchesTheCode() throws {
        let folder = root.appendingPathComponent("Sources/Afar")
        let code = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }.map { try String(contentsOf: $0, encoding: .utf8) }.joined()
        let keys = Set(try catalog().keys)
        let regex = try NSRegularExpression(pattern: "\\bL\\(\"([^\"]+)\"")
        for match in regex.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
            let key = String(code[Range(match.range(at: 1), in: code)!])
            XCTAssertTrue(keys.contains(key), "«\(key)» no está en Localizable.xcstrings")
        }
        for key in keys { XCTAssertTrue(code.contains("\"\(key)\""), "«\(key)» sobra en Localizable.xcstrings") }
    }
}
