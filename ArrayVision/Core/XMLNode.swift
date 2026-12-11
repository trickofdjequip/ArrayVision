import Foundation

/// Minimal DOM tree built with the SAX XMLParser so it can be used on iOS
/// (where XMLDocument is unavailable).
final class XMLNode {
    let name: String
    var attributes: [String: String] = [:]
    var children: [XMLNode] = []
    var text: String = ""
    weak var parent: XMLNode?

    init(name: String) {
        self.name = name
    }

    var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var doubleValue: Double? {
        Double(trimmedText.replacingOccurrences(of: ",", with: "."))
    }

    var intValue: Int? {
        Int(trimmedText)
    }

    var boolValue: Bool? {
        switch trimmedText.lowercased() {
        case "1", "true": return true
        case "0", "false": return false
        default: return nil
        }
    }

    func first(_ name: String) -> XMLNode? {
        children.first { $0.name == name }
    }

    func all(_ name: String) -> [XMLNode] {
        children.filter { $0.name == name }
    }

    func firstText(_ name: String) -> String? {
        first(name)?.trimmedText
    }

    func allText(_ name: String) -> [String] {
        all(name).map(\.trimmedText)
    }

    /// Whitespace/comma separated numbers in this node's text.
    func numbers() -> [Double] {
        trimmedText
            .replacingOccurrences(of: ",", with: ".")
            .split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" || $0 == "\r" })
            .compactMap { Double($0) }
    }

    func point() -> ScenePoint? {
        let values = numbers()
        guard values.count >= 3 else { return nil }
        return ScenePoint(x: values[0], y: values[1], z: values[2])
    }
}

enum XMLTreeBuilder {
    static func parse(data: Data) throws -> XMLNode {
        let parser = XMLParser(data: data)
        let delegate = Delegate()
        parser.delegate = delegate
        parser.shouldProcessNamespaces = true
        parser.shouldReportNamespacePrefixes = false
        parser.shouldResolveExternalEntities = false
        guard parser.parse(), let root = delegate.root else {
            let underlying = parser.parserError
            throw ParserError.malformedXML(underlying?.localizedDescription)
        }
        return root
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        var root: XMLNode?
        private var stack: [XMLNode] = []

        func parser(_ parser: XMLParser,
                    didStartElement elementName: String,
                    namespaceURI: String?,
                    qualifiedName qName: String?,
                    attributes attributeDict: [String: String] = [:]) {
            let node = XMLNode(name: elementName)
            node.attributes = attributeDict
            if let current = stack.last {
                node.parent = current
                current.children.append(node)
            } else {
                root = node
            }
            stack.append(node)
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            stack.last?.text += string
        }

        func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
            if let string = String(data: CDATABlock, encoding: .utf8) {
                stack.last?.text += string
            }
        }

        func parser(_ parser: XMLParser,
                    didEndElement elementName: String,
                    namespaceURI: String?,
                    qualifiedName qName: String?) {
            if !stack.isEmpty { stack.removeLast() }
        }
    }
}

enum ParserError: LocalizedError {
    case malformedXML(String?)
    case notAProject
    case unsupportedFormat(String)
    case nothingToRead(String)
    case database(String)
    case fileRead(String)

    var errorDescription: String? {
        switch self {
        case .malformedXML(let detail):
            return "Couldn't read the project XML." + (detail.map { " \($0)" } ?? "")
        case .notAProject:
            return "The file doesn't contain a Soundvision project."
        case .unsupportedFormat(let ext):
            return "The “.\(ext)” format isn't supported."
        case .nothingToRead(let detail):
            return detail
        case .database(let detail):
            return "Project database error: \(detail)"
        case .fileRead(let detail):
            return "Couldn't read the file: \(detail)"
        }
    }
}
