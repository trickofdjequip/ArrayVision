import Foundation

extension ProjectDocument {
    /// Semicolon-separated CSV with a UTF-8 BOM so it opens cleanly in
    /// Excel/Numbers with Russian locale settings.
    func csvRepresentation() -> String {
        let header = ["Группа", "Массив", "Тип", "Модель", "№",
                      "X", "Y", "Z", "Гор.", "Верт.", "Поворот",
                      "Сплей", "Суммарный", "Задержка, мс", "Уровень, дБ", "Mute"]

        var lines: [String] = ["\u{FEFF}" + header.joined(separator: ";")]

        for rig in rigs {
            for element in rig.elements {
                let usesElementCoordinates = element.nativePosition != nil
                let position = usesElementCoordinates ? element.nativePosition : rig.nativePosition
                let pan = usesElementCoordinates ? element.pan : rig.pan
                let vertical = usesElementCoordinates ? element.nativeTilt : rig.nativeTilt
                let rotation = usesElementCoordinates ? element.roll : rig.roll

                let fields: [String] = [
                    rig.group,
                    rig.name,
                    rig.kind,
                    element.model,
                    "\(element.index)",
                    number(position?.x),
                    number(position?.y),
                    number(position?.z),
                    number(pan),
                    number(vertical),
                    number(rotation),
                    number(element.splay),
                    number(element.cumulativeTilt),
                    number(element.delayMs),
                    number(element.levelDB),
                    element.muted ? "1" : "0"
                ]
                lines.append(fields.map(escape).joined(separator: ";"))
            }
        }

        return lines.joined(separator: "\r\n")
    }

    private func number(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "" }
        return String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private func escape(_ value: String) -> String {
        if value.contains(";") || value.contains("\"") || value.contains("\n") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }
}

func safeFileName(_ name: String) -> String {
    let invalid = CharacterSet(charactersIn: "/\\?%*|\"<>:")
    let parts = name.components(separatedBy: invalid)
    let joined = parts.joined(separator: "-").trimmingCharacters(in: .whitespacesAndNewlines)
    return joined.isEmpty ? "ArrayVision" : joined
}
