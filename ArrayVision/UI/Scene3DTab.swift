import SwiftUI

enum CameraPreset: String, CaseIterable, Identifiable {
    case iso
    case front
    case top
    case side
    case scene

    var id: String { rawValue }

    var title: String {
        switch self {
        case .iso: return "Обзор"
        case .front: return "Спереди"
        case .top: return "Сверху"
        case .side: return "Сбоку"
        case .scene: return "Вся сцена"
        }
    }

    var icon: String {
        switch self {
        case .iso: return "cube"
        case .front: return "rectangle"
        case .top: return "square.grid.2x2"
        case .side: return "rectangle.split.2x1"
        case .scene: return "rectangle.dashed"
        }
    }
}

struct CameraRequest: Equatable {
    var token = UUID()
    var preset: CameraPreset
}

struct Scene3DTab: View {
    let project: ProjectDocument
    @Binding var selectedRigID: String?
    @Binding var focus: RigFocus?
    let onShowData: (Rig) -> Void

    @State private var showVenue = true
    @State private var showGrid = true
    @State private var showLegend = false
    @State private var enabledAimGroups: Set<String> = []
    @State private var didInitAimGroups = false
    @State private var showViewSettings = false
    @State private var cameraRequest: CameraRequest?

    private var selectedRig: Rig? {
        guard let selectedRigID else { return nil }
        return project.rig(withID: selectedRigID)
    }

    var body: some View {
        ZStack {
            Scene3DView(project: project,
                        selectedRigID: $selectedRigID,
                        showVenue: showVenue,
                        showGrid: showGrid,
                        enabledAimGroups: enabledAimGroups,
                        focus: focus,
                        cameraRequest: cameraRequest)
                .ignoresSafeArea(edges: .bottom)

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Spacer()
                    quickAimButton
                    viewSettingsButton
                }
                .padding(.horizontal, 12)
                .padding(.top, 4)

                HStack(alignment: .top) {
                    if showLegend {
                        legend
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)

                Spacer()

                if let selectedRig {
                    RigInfoCard(rig: selectedRig,
                                color: Theme.groupColor(selectedRig.colorIndex),
                                onShowData: { onShowData(selectedRig) },
                                onFocus: {
                                    focus = RigFocus(rigID: selectedRig.id)
                                },
                                onClose: { selectedRigID = nil })
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if project.speakerCount > 0 {
                    Text("Нажмите на громкоговоритель, чтобы увидеть данные")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 12)
                }

                if project.speakerCount == 0 && project.venue.isEmpty {
                    Text("В проекте нет геометрии для отображения")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 20)
                }
            }
        }
        .animation(.easeInOut(duration: 0.18), value: selectedRigID)
        .onAppear {
            if !didInitAimGroups {
                // Small projects can show all directions immediately.
                // Large stadium projects stay readable until groups are
                // enabled explicitly in the "Вид" panel.
                enabledAimGroups = project.speakerCount <= 60
                    ? Set(aimGroups.map(\.name))
                    : []
                didInitAimGroups = true
            }
        }
        .sheet(isPresented: $showViewSettings) {
            SceneViewSettingsSheet(project: project,
                                   showVenue: $showVenue,
                                   showGrid: $showGrid,
                                   showLegend: $showLegend,
                                   enabledAimGroups: $enabledAimGroups,
                                   cameraRequest: $cameraRequest)
        }
    }

    private var quickAimButton: some View {
        let active = !enabledAimGroups.isEmpty
        return Button {
            enabledAimGroups = active ? [] : Set(aimGroups.map(\.name))
        } label: {
            Image(systemName: "scope")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(active ? Theme.accentText : Theme.textSecondary)
                .frame(width: 36, height: 36)
                .background {
                    if active {
                        Circle().fill(Theme.accent)
                    } else {
                        Circle().fill(.ultraThinMaterial)
                    }
                }
                .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(active ? "Скрыть направления" : "Показать направления")
    }

    private var viewSettingsButton: some View {
        Button {
            showViewSettings = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .semibold))
                Text("Вид")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Меню вида")
        .accessibilityHint("Обычное нажатие — все настройки, долгое — быстрые виды")
        .contextMenu {
            Button {
                cameraRequest = CameraRequest(preset: .iso)
            } label: {
                Label("Обзор", systemImage: "cube")
            }
            Button {
                cameraRequest = CameraRequest(preset: .top)
            } label: {
                Label("Сверху", systemImage: "square.grid.2x2")
            }
            Button {
                cameraRequest = CameraRequest(preset: .front)
            } label: {
                Label("Спереди", systemImage: "rectangle")
            }
        }
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(legendGroups) { entry in
                HStack(spacing: 5) {
                    ColorDot(color: Theme.groupColor(entry.colorIndex), size: 6)
                        .opacity(enabledAimGroups.contains(entry.name) ? 1 : 0.45)
                    Text(entry.name)
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
    }

    private var legendGroups: [AimGroup] {
        aimGroups.map { AimGroup(name: $0.name, count: $0.count, colorIndex: $0.colorIndex) }
    }

    private var aimGroups: [(name: String, count: Int, colorIndex: Int)] {
        var order: [String] = []
        var counts: [String: Int] = [:]
        var colors: [String: Int] = [:]
        for rig in project.rigs {
            let group = rig.group.isEmpty ? "Группа" : rig.group
            if counts[group] == nil {
                order.append(group)
                colors[group] = rig.colorIndex
            }
            counts[group, default: 0] += rig.speakerCount
        }
        return order.map { ($0, counts[$0] ?? 0, colors[$0] ?? 0) }
    }
}

private struct AimGroup: Identifiable {
    var name: String
    var count: Int
    var colorIndex: Int
    var id: String { name }
}

// MARK: - View settings

struct SceneViewSettingsSheet: View {
    let project: ProjectDocument
    @Binding var showVenue: Bool
    @Binding var showGrid: Bool
    @Binding var showLegend: Bool
    @Binding var enabledAimGroups: Set<String>
    @Binding var cameraRequest: CameraRequest?

    @Environment(\.dismiss) private var dismiss

    private var groups: [AimGroup] {
        var order: [String] = []
        var counts: [String: Int] = [:]
        var colors: [String: Int] = [:]
        for rig in project.rigs {
            let group = rig.group.isEmpty ? "Группа" : rig.group
            if counts[group] == nil {
                order.append(group)
                colors[group] = rig.colorIndex
            }
            counts[group, default: 0] += rig.speakerCount
        }
        return order.map { AimGroup(name: $0, count: counts[$0] ?? 0, colorIndex: colors[$0] ?? 0) }
    }

    private var allGroupNames: Set<String> {
        Set(groups.map(\.name))
    }

    private var masterAim: Binding<Bool> {
        Binding(
            get: { !enabledAimGroups.isEmpty },
            set: { newValue in
                enabledAimGroups = newValue ? allGroupNames : []
            }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    cameraCard
                    layersCard
                    aimCard
                    resetButton
                }
                .padding(16)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Вид")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .tint(Theme.accent)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var cameraCard: some View {
        sectionCard(title: "Камера", icon: "camera") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8),
                                GridItem(.flexible(), spacing: 8)],
                      spacing: 8) {
                ForEach(CameraPreset.allCases) { preset in
                    Button {
                        cameraRequest = CameraRequest(preset: preset)
                        dismiss()
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: preset.icon)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                            Text(preset.title)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 10)
                        .background(Theme.fillSubtle,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var layersCard: some View {
        sectionCard(title: "Слои", icon: "square.3.layers.3d") {
            VStack(spacing: 10) {
                toggleRow("Показывать зал",
                          icon: "building.columns",
                          isOn: $showVenue)
                Divider().overlay(Theme.stroke)
                toggleRow("Сетка",
                          icon: "grid",
                          isOn: $showGrid)
                Divider().overlay(Theme.stroke)
                toggleRow("Легенда групп",
                          icon: "list.bullet",
                          isOn: $showLegend)
            }
        }
    }

    private var aimCard: some View {
        sectionCard(title: "Направления", icon: "scope") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: masterAim) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Показывать направления")
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                        Text("Стрелка от каждой колонки")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
                .tint(Theme.accent)
                .disabled(groups.isEmpty)

                Divider().overlay(Theme.stroke)

                ForEach(groups) { group in
                    Toggle(isOn: groupBinding(group.name)) {
                        HStack(spacing: 7) {
                            ColorDot(color: Theme.groupColor(group.colorIndex), size: 7)
                            Text(group.name)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Text("\(group.count)")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .tint(Theme.groupColor(group.colorIndex))
                }

                if groups.isEmpty {
                    Text("В проекте нет групп громкоговорителей.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }

    private var resetButton: some View {
        Button {
            showVenue = true
            showGrid = true
            showLegend = false
            enabledAimGroups = allGroupNames
            cameraRequest = CameraRequest(preset: .iso)
        } label: {
            Label("Сбросить вид", systemImage: "arrow.counterclockwise")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(Theme.fillSubtle,
                            in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func groupBinding(_ name: String) -> Binding<Bool> {
        Binding(
            get: { enabledAimGroups.contains(name) },
            set: { newValue in
                if newValue {
                    enabledAimGroups.insert(name)
                } else {
                    enabledAimGroups.remove(name)
                }
            }
        )
    }

    private func toggleRow(_ title: String, icon: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            }
        }
        .tint(Theme.accent)
    }

    private func sectionCard<Content: View>(title: String,
                                            icon: String,
                                            @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 14)
    }
}

// MARK: - Selected rig card

struct RigInfoCard: View {
    let rig: Rig
    let color: Color
    let onShowData: () -> Void
    let onFocus: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ColorDot(color: color, size: 9)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rig.name)
                        .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Text("\(rig.model) · \(rig.speakerCount) шт. · \(rig.kind)")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(width: 24, height: 24)
                        .background(Theme.fill, in: Circle())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 5) {
                dataChip(label: "X", value: Format.number(rig.nativePosition?.x))
                dataChip(label: "Y", value: Format.number(rig.nativePosition?.y))
                dataChip(label: "Z", value: Format.number(rig.nativePosition?.z))
            }

            HStack(spacing: 5) {
                dataChip(label: "Гор.", value: Format.angle(rig.pan))
                dataChip(label: "Верт.", value: Format.angle(rig.nativeTilt))
                dataChip(label: "Поворот", value: Format.angle(rig.roll))
            }

            HStack(spacing: 8) {
                Button(action: onShowData) {
                    Label("Данные", systemImage: "list.bullet.rectangle")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.accentText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Theme.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                Button(action: onFocus) {
                    Label("Фокус", systemImage: "scope")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Theme.accent.opacity(0.12),
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
    }

    private func dataChip(label: String, value: String) -> some View {
        VStack(spacing: 1) {
            Text(label)
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
