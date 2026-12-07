import Foundation

/// Ein Eintrag von `elements` beim Dekodieren von `LayoutData`: Ein Element ohne `x` oder `y` (fehlt oder `null`)
/// wird ignoriert (`spatial-store-model`), jeder andere Fehler eines Elements bleibt ein Fehler des Layouts.
struct LayoutElementSlot: Decodable {
    let element: LayoutElement?

    private enum CoordinateKeys: String, CodingKey {
        case x, y
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CoordinateKeys.self)
        for key in [CoordinateKeys.x, .y] {
            let missing = try !container.contains(key) || container.decodeNil(forKey: key)
            if missing {
                element = nil
                return
            }
        }
        element = try LayoutElement(from: decoder)
    }
}
