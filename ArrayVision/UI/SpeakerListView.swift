import SwiftUI

struct SpeakerListView: View {
    let project: ProjectDocument
    @Binding var selectedRigID: String?
    @Binding var dataRequest: RigFocus?
    let onShowIn3D: (Rig) -> Void

    @State private var search = ""
    @State private var expanded: Set<String> = []
    @State private var detailedTables: Set<String> = []

    private var filteredSections: [GroupSection] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var result: [GroupSection] = []

        for name in project.groupNames {
            var rigs = project.rigs.filter { $0.group == name }
            if !query.isEmpty {
                rigs = rigs.filter { rig in
                    rig.name.lowercased().contains(query) ||
                    rig.model.lowercased().contains(query) ||
                    rig.kind.lowercased().contains(query) ||
                    rig.elements.contains { $0.model.lowercased().contains(query) }
                }
            }
            if !rigs.isEmpty {
                result.append(GroupSection(name: name,
                                           rigs: rigs,
                                           colorIndex: rigs[0].colorIndex))
            }
        }

        let ungrouped = project.rigs.filter { $0.group.isEmpty }
        if !ungrouped.isEmpty {
            result.append(GroupSection(name: "Ungrouped",
                                       rigs: ungrouped,
                                       colorIndex: ungrouped[0].colorIndex))
        }
        return result
    }

    private var visibleSpeakerCount: Int {
        filteredSections.reduce(0) { $0 + $1.rigs.reduce(0) { $0 + $1.speakerCount } }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    header
                    searchField

                    if project.rigs.isEmpty {
                        noSpeakersState
                    } else if filteredSections.isEmpty {
                        emptyState
                    } else {
                        ForEach(filteredSections) { section in
                            groupSection(section)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .onAppear {
                handleDataRequest(proxy)
            }
            .onChange(of: selectedRigID) { _, newValue in
                guard let newValue else { return }
                expanded.insert(newValue)
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo("rig-\(newValue)", anchor: .top)
                }
            }
            .onChange(of: dataRequest) { _, _ in
                handleDataRequest(proxy)
            }
        }
    }

    private func handleDataRequest(_ proxy: ScrollViewProxy) {
        guard let request = dataRequest else { return }
        // Consume immediately so `.onAppear` and `.onChange(of: dataRequest)`
        // cannot run the same request twice.
        dataRequest = nil
        let rigID = request.rigID
        let groupName = project.rig(withID: rigID)?.group ?? ""

        // Clear the filter so the requested rig is definitely rendered,
        // expand it and switch its table to the detailed mode.
        search = ""
        expanded.insert(rigID)
        detailedTables.insert(rigID)

        Task { @MainActor in
            // Let SwiftUI rebuild the list (filter cleared, card expanded)
            // before scrolling. Jump to the group first, then align the rig.
            if !groupName.isEmpty {
                try? await Task.sleep(nanoseconds: 60_000_000)
                proxy.scrollTo("group-\(groupName)", anchor: .top)
            }
            try? await Task.sleep(nanoseconds: 120_000_000)
            withAnimation(.easeInOut(duration: 0.25)) {
                proxy.scrollTo("rig-\(rigID)", anchor: .top)
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text("Loudspeakers")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("\(visibleSpeakerCount)")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Theme.accent.opacity(0.12), in: Capsule())
            }
        }
        .padding(.top, 2)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
            TextField("Search sources and models", text: $search)
                .font(.system(size: 13))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(Theme.textPrimary)
            if !search.isEmpty {
                Button {
                    search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(Theme.textTertiary)
            Text("No results")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
            Text("Try a different search.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var noSpeakersState: some View {
        VStack(spacing: 9) {
            Image(systemName: "hifispeaker")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(Theme.textTertiary)
            Text("No loudspeakers found")
                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
            Text("This project contains only venue geometry.")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Groups

    private func groupSection(_ section: GroupSection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                ColorDot(color: Theme.groupColor(section.colorIndex), size: 7)
                Text(section.name)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                Text("\(section.rigs.count)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.textTertiary)
                Spacer()
            }
            .padding(.leading, 2)

            ForEach(section.rigs) { rig in
                rigCard(rig, color: Theme.groupColor(rig.colorIndex))
                    .id("rig-\(rig.id)")
            }
        }
        .id("group-\(section.name)")
    }

    // MARK: - Rig card

    private func rigCard(_ rig: Rig, color: Color) -> some View {
        let isExpanded = expanded.contains(rig.id)
        let isSelected = selectedRigID == rig.id
        let chains = amplifierChains(for: rig)

        return VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if isExpanded { expanded.remove(rig.id) } else { expanded.insert(rig.id) }
                }
            } label: {
                HStack(alignment: .top, spacing: 11) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(color)
                        .frame(width: 3)
                        .padding(.vertical, 1)

                    VStack(alignment: .leading, spacing: 7) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(rig.name)
                                .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 6)
                            if !chains.isEmpty {
                                HStack(spacing: 2) {
                                    Image(systemName: "link")
                                        .font(.system(size: 8, weight: .semibold))
                                    Text("\(chains.count)")
                                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                }
                                .foregroundStyle(Theme.textTertiary)
                            }
                            Text("\(rig.speakerCount)")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(color)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(color.opacity(0.12), in: Capsule())
                        }

                        HStack(spacing: 6) {
                            Text(rig.model)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                            Text("·")
                                .foregroundStyle(Theme.textTertiary)
                            Text(rig.kind)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.textTertiary)
                                .lineLimit(1)
                            if let mounting = rig.displayMounting {
                                Text("·")
                                    .foregroundStyle(Theme.textTertiary)
                                Text(mounting)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                        }

                        if project.format == .arrayCalc,
                           let total = totalSplay(rig), total > 0.01 {
                            HStack(spacing: 4) {
                                Image(systemName: "link")
                                    .font(.system(size: 8, weight: .semibold))
                                Text("Σ splay")
                                    .font(.system(size: 8.5, weight: .medium))
                                Text(Format.angle(total))
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            }
                            .foregroundStyle(color)
                        }
                    }

                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.textTertiary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        .padding(.top, 4)
                }
                .padding(12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider()
                    .overlay(Theme.stroke)
                    .padding(.horizontal, 12)

                VStack(alignment: .leading, spacing: 10) {
                    if let rigging = rig.rigging, !rigging.isEmpty {
                        riggingView(rigging, color: color)
                    }

                    HStack(spacing: 10) {
                        angleChip("Horiz.", rig.pan)
                        angleChip("Vert.", rig.nativeTilt)
                        angleChip("Roll", rig.roll)
                    }
                    .padding(.horizontal, 2)

                    elementTable(rig,
                                 detailed: detailedTables.contains(rig.id))

                    if let bottomElevation = rig.bottomElevation {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.to.line")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(color)
                            Text("Bottom elevation")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.textSecondary)
                            Spacer(minLength: 6)
                            Text("\(Format.number(bottomElevation)) m")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(Theme.textPrimary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Theme.fillSubtle,
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }

                    Button {
                        onShowIn3D(rig)
                    } label: {
                        Label("Show in 3D", systemImage: "cube.transparent")
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(color)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(color.opacity(0.10),
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 12)
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isSelected ? color.opacity(0.55) : Theme.stroke,
                        lineWidth: isSelected ? 1.4 : 1)
        )
    }

    private func angleChip(_ label: String, _ value: Double?) -> some View {
        HStack(spacing: 3) {
            Text(label)
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
            Text(Format.angle(value))
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
        }
    }

    // MARK: - Element table

    private func totalSplay(_ rig: Rig) -> Double? {
        let values = rig.elements.compactMap(\.splay)
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +)
    }

    private func amplifierChains(for rig: Rig) -> [AmpChain] {
        var groups: [String: [SpeakerElement]] = [:]
        for element in rig.elements {
            guard let channel = element.amplifierChannel, channel > 0 else { continue }
            let key = "\(element.amplifierName ?? "—")|\(channel)"
            groups[key, default: []].append(element)
        }
        return groups.compactMap { key, elements in
            guard elements.count > 1 else { return nil }
            let first = elements[0]
            return AmpChain(id: key,
                            deviceName: first.amplifierName ?? "—",
                            channel: first.amplifierChannel ?? 0,
                            channelName: first.channelName,
                            elements: elements)
        }
        .sorted {
            if $0.deviceName != $1.deviceName { return $0.deviceName < $1.deviceName }
            return $0.channel < $1.channel
        }
    }

    // MARK: - Rigging

    private func riggingView(_ rigging: RiggingInfo, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: "rectangle.topthird.inset.filled")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(color)
                Text("Rigging & frame")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                if rigging.inverted {
                    Text("inverted")
                        .font(.system(size: 8, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.accentWarm)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Theme.accentWarm.opacity(0.12), in: Capsule())
                }
            }

            Text(riggingPrimaryText(rigging))
                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)

            if let secondary = riggingSecondaryText(rigging) {
                Text(secondary)
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.fillSubtle,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func riggingPrimaryText(_ rigging: RiggingInfo) -> String {
        if rigging.isSoundvisionStyle {
            var parts: [String] = []
            if let frame = rigging.frameModel { parts.append(frame) }
            if let bar = rigging.barModel, !bar.isEmpty {
                if let count = rigging.barCount, count > 1 {
                    parts.append("\(bar) ×\(count)")
                } else {
                    parts.append(bar)
                }
            }
            if let hole = rigging.hole, !hole.isEmpty {
                parts.append("Pin hole \(soundvisionHoleText(rigging))")
            }
            if let pickup = rigging.pickupHoles, !pickup.isEmpty {
                parts.append("Pickup \(pickup.map { Format.hole($0) }.joined(separator: " · "))")
            }
            if let position = rigging.framePosition { parts.append(position) }
            return parts.isEmpty ? "—" : parts.joined(separator: " · ")
        }

        var parts: [String] = []
        if let name = rigging.frameName { parts.append(name) }
        if let angle = rigging.frameAngle { parts.append(Format.angle(angle)) }
        if let weight = rigging.totalWeight {
            parts.append("\(Format.number(weight, digits: 1)) kg")
        }
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }

    private func riggingSecondaryText(_ rigging: RiggingInfo) -> String? {
        if rigging.isSoundvisionStyle {
            var parts: [String] = []
            if let configuration = rigging.configuration { parts.append(configuration) }
            let extraElements = extraRiggingElementModels(rigging)
            if !extraElements.isEmpty {
                parts.append("Also: " + extraElements.joined(separator: " · "))
            }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }

        let holes = [
            rigging.frontHole.map { "F \(Format.hole($0))" },
            rigging.rearHole.map { "R \(Format.hole($0))" },
            rigging.singleHole.map { "S \(Format.hole($0))" }
        ].compactMap { $0 }
        return holes.isEmpty ? nil : holes.joined(separator: " · ")
    }

    /// Secondary Soundvision rigging elements (an extra M-BUMP between
    /// cabinets, KARA-PULLBACK, a second leading bar, ...) that are not
    /// already represented by the primary frame/bar text.
    private func extraRiggingElementModels(_ rigging: RiggingInfo) -> [String] {
        guard let elements = rigging.elements, !elements.isEmpty else { return [] }
        let l2Combined = rigging.frameModel?.uppercased() == "L2-BUMP"
        // The primary element is the one `rigging_element_index` selected,
        // not necessarily the first leading element in the list.
        let primaryFrame = rigging.frameModel?.uppercased()
        let primaryIndex = elements.firstIndex { element in
            (element.precedingEnclosures ?? 0) == 0
                && element.frameModel?.uppercased() == primaryFrame
        } ?? elements.firstIndex { ($0.precedingEnclosures ?? 0) == 0 }
        var seen = Set<String>()
        var result: [String] = []
        for (index, element) in elements.enumerated() {
            let model = element.model.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !model.isEmpty else { continue }
            let upper = model.uppercased()
            let preceding = element.precedingEnclosures ?? 0
            if preceding == 0 {
                if index == primaryIndex { continue }
                if l2Combined && (upper == "R1014" || upper == "R1048") { continue }
            }
            let key = "\(preceding):\(model)"
            if seen.insert(key).inserted { result.append(model) }
        }
        return result
    }

    private func soundvisionHoleText(_ rigging: RiggingInfo) -> String {
        guard let hole = rigging.hole, !hole.isEmpty else { return "—" }
        if let number = rigging.holeNumber { return "No. \(number)" }
        return hole
    }

    /// Coordinates shown in the detailed table.
    /// ArrayCalc already stores source/native coordinates per cabinet.
    /// SoundVision elements carry render-space positions (x width, y height,
    /// z depth), which are converted to the source axis order
    /// (X = -x, Y = depth, Z = height) to match the rig X/Y/Z chips.
    private func detailedNativePosition(_ element: SpeakerElement) -> ScenePoint? {
        if let nativePosition = element.nativePosition { return nativePosition }
        guard let position = element.position else { return nil }
        if project.format == .soundvision {
            return ScenePoint(x: -position.x, y: position.z, z: position.y)
        }
        return position
    }

    private func elementTable(_ rig: Rig, detailed: Bool) -> some View {
        let isSoundvision = project.format == .soundvision
        let showDelay = detailed && rig.elements.contains { element in
            (element.delayMs ?? 0) != 0 || (element.levelDB ?? 0) != 0
        }
        let spans = chainSpans(for: rig)
        let chains = amplifierChains(for: rig)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("Cabinets")
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textTertiary)
                if !chains.isEmpty {
                    HStack(spacing: 3) {
                        Image(systemName: "link")
                            .font(.system(size: 8, weight: .semibold))
                        Text("Amplifier chains")
                            .font(.system(size: 9, weight: .medium, design: .rounded))
                        Text("\(chains.count)")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                    }
                    .foregroundStyle(Theme.textTertiary)
                }
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        if detailed {
                            detailedTables.remove(rig.id)
                        } else {
                            detailedTables.insert(rig.id)
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(detailed ? "Summary" : "Details")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        Image(systemName: detailed ? "chevron.up" : "chevron.down")
                            .font(.system(size: 7, weight: .bold))
                    }
                    .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 2)

            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        Color.clear.frame(width: 10)
                        tableCell("#", width: 24, header: true, alignment: .leading)
                        tableCell("Model", width: 68, header: true, alignment: .leading)
                        tableCell("Splay", width: 46, header: true)
                        if detailed {
                            tableCell("X", width: 52, header: true)
                            tableCell("Y", width: 52, header: true)
                            tableCell("Z", width: 52, header: true)
                            tableCell("Horiz.", width: 46, header: true)
                            tableCell("Vert.", width: 48, header: true)
                            tableCell("Roll", width: 54, header: true)
                        } else if !isSoundvision {
                            tableCell("Vert.", width: 52, header: true)
                        }
                        if showDelay {
                            tableCell("Delay", width: 50, header: true)
                            tableCell("Level", width: 50, header: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)

                    ForEach(rig.elements) { element in
                        HStack(spacing: 0) {
                            chainGutter(spans[element.id])
                                .frame(width: 10)

                            tableCell("\(element.index)", width: 24, alignment: .leading)
                            tableCell(element.model, width: 68, alignment: .leading)
                            tableCell(Format.angle(element.splay), width: 46)

                            if detailed {
                                let native = detailedNativePosition(element)
                                tableCell(Format.number(native?.x), width: 52)
                                tableCell(Format.number(native?.y), width: 52)
                                tableCell(Format.number(native?.z), width: 52)
                                tableCell(Format.angle(element.pan), width: 46)
                                tableCell(Format.angle(element.nativeTilt), width: 48)
                                tableCell(Format.angle(element.roll), width: 54)
                            } else if !isSoundvision {
                                tableCell(Format.angle(element.nativeTilt), width: 52)
                            }

                            if showDelay {
                                tableCell(Format.number(element.delayMs, digits: 1), width: 50)
                                tableCell(Format.number(element.levelDB, digits: 1), width: 50)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 5)
                        .background(
                            element.index.isMultiple(of: 2)
                                ? Theme.fillSubtle
                                : Color.clear
                        )
                        .opacity(element.muted ? 0.42 : 1)
                    }
                }
                // Compact SoundVision tables (# / Model / Splay) fit the
                // card, so let the rows use the full width. Detailed tables
                // keep their intrinsic width and scroll horizontally.
                .modifier(TableFillWidth(enabled: isSoundvision && !detailed))
            }
            .padding(.horizontal, 2)
            .background(Theme.inset,
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
    }

    private func chainGutter(_ edge: ChainEdge?) -> some View {
        GeometryReader { geometry in
            if let edge {
                Path { path in
                    let x: CGFloat = 1
                    let middle = geometry.size.height / 2
                    switch edge {
                    case .first:
                        path.move(to: CGPoint(x: x, y: middle))
                        path.addLine(to: CGPoint(x: x, y: geometry.size.height))
                        path.move(to: CGPoint(x: x, y: middle))
                        path.addLine(to: CGPoint(x: x + 5, y: middle))
                    case .middle:
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: geometry.size.height))
                    case .last:
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: middle))
                        path.move(to: CGPoint(x: x, y: middle))
                        path.addLine(to: CGPoint(x: x + 5, y: middle))
                    }
                }
                .stroke(Theme.textSecondary.opacity(0.65), lineWidth: 1.2)
            }
        }
    }

    private func chainSpans(for rig: Rig) -> [String: ChainEdge] {
        let chains = amplifierChains(for: rig)
        guard !chains.isEmpty else { return [:] }

        var positionByID: [String: Int] = [:]
        for (index, element) in rig.elements.enumerated() {
            positionByID[element.id] = index
        }

        var result: [String: ChainEdge] = [:]
        for chain in chains where chain.elements.count > 1 {
            let sorted = chain.elements.sorted {
                (positionByID[$0.id] ?? 0) < (positionByID[$1.id] ?? 0)
            }
            for (index, element) in sorted.enumerated() {
                if index == 0 {
                    result[element.id] = .first
                } else if index == sorted.count - 1 {
                    result[element.id] = .last
                } else {
                    result[element.id] = .middle
                }
            }
        }
        return result
    }

    private func tableCell(_ text: String,
                           width: CGFloat,
                           header: Bool = false,
                           alignment: Alignment = .trailing) -> some View {
        Text(text)
            .font(.system(size: header ? 8.5 : 9.8,
                          weight: header ? .semibold : .medium,
                          design: header ? .rounded : .monospaced))
            .foregroundStyle(header ? Theme.textTertiary : Theme.textSecondary)
            .lineLimit(1)
            .frame(width: width, alignment: alignment)
    }
}

private struct GroupSection: Identifiable {
    var name: String
    var rigs: [Rig]
    var colorIndex: Int
    var id: String { name }
}

private struct AmpChain: Identifiable {
    var id: String
    var deviceName: String
    var channel: Int
    var channelName: String?
    var elements: [SpeakerElement]
}

private enum ChainEdge {
    case first
    case middle
    case last
}

private struct TableFillWidth: ViewModifier {
    let enabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.containerRelativeFrame(.horizontal, alignment: .leading)
        } else {
            content
        }
    }
}
