import Foundation

// Small command-line harness for the parsers.
// Usage: swiftc -O -o parsecheck Core/*.swift Tools/ParseCheck/main.swift -lsqlite3
//        ./parsecheck project.xmlp project.dbpr

let arguments = Array(CommandLine.arguments.dropFirst())
guard !arguments.isEmpty else {
    print("usage: parsecheck <project.xmlp|project.xmls|project.dbpr> [...]")
    exit(1)
}

for path in arguments {
    let url = URL(fileURLWithPath: path)
    do {
        let project: ProjectDocument
        switch url.pathExtension.lowercased() {
        case "xmlp", "xmls":
            project = try SoundvisionParser.parse(data: try Data(contentsOf: url),
                                                  fileName: url.lastPathComponent)
        case "dbpr":
            project = try ArrayCalcParser.parse(fileURL: url,
                                                fileName: url.lastPathComponent)
        default:
            print("unsupported: \(path)")
            continue
        }
        print("\(project.name) [\(project.format.title)]")
        print("  rigs: \(project.rigCount), speakers: \(project.speakerCount), venue: \(project.venue.count)")
        print("  warnings: \(project.warnings.count)")
        for rig in project.rigs {
            print("  - [\(rig.group)] \(rig.name): \(rig.model), \(rig.speakerCount) шт., H=\(rig.pan ?? 0), V=\(rig.nativeTilt ?? 0)")
        }
        if let bounds = project.worldBounds {
            print("  bounds: \(Format.number(bounds.size.x)) × \(Format.number(bounds.size.z)) × \(Format.number(bounds.size.y)) м")
        }
    } catch {
        print("ERROR \(path): \(error.localizedDescription)")
        exit(2)
    }
}
