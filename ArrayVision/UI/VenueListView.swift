import SwiftUI

struct VenueListView: View {
    let project: ProjectDocument
    @State private var expanded: Set<String> = []

    private var sections: [(name: String, meshes: [VenueMesh])] {
        var order: [String] = []
        var grouped: [String: [VenueMesh]] = [:]
        for mesh in project.venue {
            let group = mesh.group.isEmpty ? "Зал" : mesh.group
            if grouped[group] == nil { order.append(group) }
            grouped[group, default: []].append(mesh)
        }
        return order.map { ($0, grouped[$0] ?? []) }
    }

    private var triangleCount: Int {
        project.venue.reduce(0) { $0 + $1.triangleCount }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                header

                if !project.warnings.isEmpty {
                    warningCard
                }

                if project.author != nil || project.comment != nil ||
                    project.appVersion != nil || project.format == .arrayCalc {
                    projectCard
                }

                if project.venue.isEmpty {
                    emptyState
                } else {
                    ForEach(sections, id: \.name) { section in
                        groupSection(section.name, meshes: section.meshes)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text("Зал")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("\(project.venue.count) \(Format.plural(project.venue.count, "объект", "объекта", "объектов"))")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Theme.fill, in: Capsule())
            }
            Text("\(triangleCount) \(Format.plural(triangleCount, "треугольник", "треугольника", "треугольников")) · геометрия зала и зрительских зон")
                .font(.system(size: 11))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.top, 2)
    }

    private var warningCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 7) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.accentWarm)
                Text("Замечания при чтении")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.accentWarm)
            }
            ForEach(project.warnings, id: \.self) { warning in
                Text(warning)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.textSecondary)
                    .lineSpacing(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.accentWarm.opacity(0.07),
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Theme.accentWarm.opacity(0.20), lineWidth: 1)
        )
    }

    private var projectCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "doc.text")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text("О проекте")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                FormatBadge(format: project.format, compact: true)
            }

            if let author = project.author, !author.isEmpty {
                infoRow("Автор", author)
            }
            infoRow("Файл", project.sourceFileName)
            if let version = project.appVersion, !version.isEmpty {
                infoRow("Версия программы", version)
            }
            if let modified = project.modifiedAt {
                infoRow("Изменён", Format.date(modified))
            }
            infoRow("Импортирован", Format.date(project.importedAt))
            if let comment = project.comment, !comment.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Комментарий")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.textTertiary)
                    Text(comment)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .lineSpacing(2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 13)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 96, alignment: .leading)
            Text(value)
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 9) {
            Image(systemName: "building.columns")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(Theme.textTertiary)
            Text("Геометрия зала не найдена")
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
            Text("В проекте есть только громкоговорители.")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Groups

    private func groupSection(_ name: String, meshes: [VenueMesh]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                ColorDot(color: groupColor(meshes[0]), size: 7)
                Text(name)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                Text("\(meshes.count)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.textTertiary)
                Spacer()
            }
            .padding(.leading, 2)

            ForEach(meshes) { mesh in
                meshRow(mesh)
            }
        }
    }

    private func meshRow(_ mesh: VenueMesh) -> some View {
        let color = groupColor(mesh)
        let isExpanded = expanded.contains(mesh.id)
        let bounds = mesh.bounds

        return VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    if isExpanded { expanded.remove(mesh.id) } else { expanded.insert(mesh.id) }
                }
            } label: {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(color.opacity(0.8))
                        .frame(width: 3, height: 30)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(mesh.name)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            Text(mesh.kind.shortTitle)
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.textSecondary)
                            Text("·")
                                .foregroundStyle(Theme.textTertiary)
                            Text("\(mesh.triangleCount) треуг.")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }

                    Spacer(minLength: 4)

                    if let bounds {
                        Text(sizeText(bounds.size))
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(Theme.textTertiary)
                            .lineLimit(1)
                    }

                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Theme.textTertiary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider()
                    .overlay(Theme.stroke)
                    .padding(.horizontal, 12)

                VStack(alignment: .leading, spacing: 8) {
                    detailRow("Тип", mesh.kind.title)
                    detailRow("Группа", mesh.group)
                    detailRow("Вершины", "\(mesh.points.count)")
                    detailRow("Треугольники", "\(mesh.triangleCount)")
                    if let bounds {
                        detailRow("Ширина", "\(Format.number(bounds.size.x)) м")
                        detailRow("Глубина", "\(Format.number(bounds.size.z)) м")
                        detailRow("Высота", "\(Format.number(bounds.size.y)) м")
                        detailRow("Центр", Format.coordinate(bounds.center) + " м")
                    }
                    if let color = mesh.color {
                        HStack(spacing: 6) {
                            Text("Цвет")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Theme.textTertiary)
                                .frame(width: 72, alignment: .leading)
                            Circle()
                                .fill(color.color)
                                .frame(width: 10, height: 10)
                            Text(String(format: "#%02X%02X%02X",
                                        Int(color.red * 255),
                                        Int(color.green * 255),
                                        Int(color.blue * 255)))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 9)
                .padding(.bottom, 11)
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 0)
        }
    }

    private func groupColor(_ mesh: VenueMesh) -> Color {
        mesh.color?.color ?? Theme.groupColor(Theme.paletteIndex(for: mesh.group))
    }

    private func sizeText(_ size: ScenePoint) -> String {
        "\(Format.number(size.x, digits: 1))×\(Format.number(size.z, digits: 1))×\(Format.number(size.y, digits: 1)) м"
    }
}
