import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("appearance") private var appearance = AppThemeMode.light.rawValue

    private var version: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header

                    infoCard(title: "Оформление",
                             icon: "sun.max",
                             tint: Theme.accentWarm) {
                        Picker("Тема", selection: $appearance) {
                            ForEach(AppThemeMode.allCases) { mode in
                                Text(mode.title).tag(mode.rawValue)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    infoCard(title: "Поддерживаемые форматы",
                             icon: "doc.badge.gearshape",
                             tint: Theme.accent) {
                        VStack(alignment: .leading, spacing: 10) {
                            formatLine(name: "Soundvision",
                                       ext: ".xmlp / .xmls",
                                       detail: "Зашифрованный XML: зал, кластеры, углы массивов.")
                            Divider().overlay(Theme.stroke)
                            formatLine(name: "ArrayCalc",
                                       ext: ".dbpr",
                                       detail: "База SQLite: зал, массивы, точные координаты кабинетов.")
                        }
                    }

                    infoCard(title: "Координаты и углы",
                             icon: "ruler",
                             tint: Theme.accentWarm) {
                        VStack(alignment: .leading, spacing: 9) {
                            bullet("В списках координаты показаны в системе исходного проекта, в метрах.")
                            bullet("В 3D-виде ось Y направлена вверх. Масштаб — метры.")
                            bullet("Углы: Pan/горизонтальный, Tilt/вертикальный, Roll/поворот. Вертикальный угол в ArrayCalc сохраняется отрицательным при наклоне вниз.")
                            bullet("Soundvision хранит координаты кластера и углы кабинетов. Позиции отдельных кабинетов в 3D рассчитываются приблизительно по углам сплея.")
                        }
                    }

                    infoCard(title: "Конфиденциальность",
                             icon: "lock.shield",
                             tint: Theme.success) {
                        Text("Все файлы читаются локально на устройстве. Приложение не использует сеть, аккаунты и аналитику. Проекты сохраняются только в песочнице приложения.")
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                            .lineSpacing(2)
                    }

                    infoCard(title: "Ограничения",
                             icon: "exclamationmark.triangle",
                             tint: Theme.danger) {
                        VStack(alignment: .leading, spacing: 9) {
                            bullet("Цель 3D-вида — наглядно показать геометрию и наведение. Это не расчёт SPL и не замена исходным программам.")
                            bullet("Трёхмерные модели кабинетов схематичные: точные CAD-меши в форматах не хранятся.")
                            bullet("Расшифровка .xmlp проверена на Soundvision 2026.1. В будущих версиях формат или ключ могут измениться.")
                            bullet("Объекты зала со сложными формами (круги, эллипсы) пока не отображаются — приложение предупредит об этом на вкладке «Зал».")
                        }
                    }

                    Text("ArrayVision — независимый просмотрщик. Не связан с d&b audiotechnik, L-Acoustics и их продуктами. Используйте только для собственных проектов.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.textTertiary)
                        .lineSpacing(2)

                    Text("Версия \(version)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(16)
                .padding(.bottom, 10)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("О приложении")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .tint(Theme.accent)
    }

    private var header: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(
                        LinearGradient(colors: [Theme.accent.opacity(0.30), Theme.accent.opacity(0.06)],
                                       startPoint: .topLeading,
                                       endPoint: .bottomTrailing)
                    )
                Image(systemName: "hifispeaker.2.fill")
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 64, height: 64)
            .overlay(
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .stroke(Theme.accent.opacity(0.22), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text("ArrayVision")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Text("3D-просмотр акустических проектов")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
        }
    }

    private func infoCard<Content: View>(title: String,
                                         icon: String,
                                         tint: Color,
                                         @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 15)
    }

    private func formatLine(name: String, ext: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(name)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(ext)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Theme.textTertiary)
            }
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(Theme.textTertiary)
                .frame(width: 4, height: 4)
                .padding(.top, 6)
            Text(text)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(2)
        }
    }
}
