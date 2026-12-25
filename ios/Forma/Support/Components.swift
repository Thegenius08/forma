import Foundation
import SwiftUI

// MARK: - Superfici

// MARK: - Liquid Glass

/// Superficie Liquid Glass su iOS 26+, con fallback materiale/solido sulle
/// versioni precedenti e quando l'utente riduce la trasparenza.
struct LiquidGlassSurface: ViewModifier {
    var cornerRadius: CGFloat = 24
    var tint: Color? = nil
    var interactive: Bool = false
    var fallback: Color = Theme.card

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), !reduceTransparency {
            if interactive {
                content.glassEffect(
                    .regular.tint((tint ?? Theme.brand).opacity(0.16)).interactive(),
                    in: .rect(cornerRadius: cornerRadius)
                )
            } else if let tint {
                content.glassEffect(
                    .regular.tint(tint.opacity(0.14)),
                    in: .rect(cornerRadius: cornerRadius)
                )
            } else {
                content.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            }
        } else {
            content.background(
                fallback,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
        }
    }
}

struct LiquidGlassCapsule: ViewModifier {
    var tint: Color = Theme.brand
    var interactive: Bool = false

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *), !reduceTransparency {
            if interactive {
                content.glassEffect(.regular.tint(tint.opacity(0.18)).interactive(), in: .capsule)
            } else {
                content.glassEffect(.regular.tint(tint.opacity(0.14)), in: .capsule)
            }
        } else {
            content.background(tint.opacity(0.14), in: Capsule())
        }
    }
}

extension View {
    @MainActor
    func liquidGlassSurface(
        cornerRadius: CGFloat = 24,
        tint: Color? = nil,
        interactive: Bool = false,
        fallback: Color = Theme.card
    ) -> some View {
        modifier(LiquidGlassSurface(
            cornerRadius: cornerRadius,
            tint: tint,
            interactive: interactive,
            fallback: fallback
        ))
    }

    @MainActor
    func liquidGlassCapsule(tint: Color = Theme.brand, interactive: Bool = false) -> some View {
        modifier(LiquidGlassCapsule(tint: tint, interactive: interactive))
    }

    /// Pulsante Liquid Glass nativo su iOS 26+, bordered/borderedProminent prima.
    @MainActor @ViewBuilder
    func liquidGlassButton(prominent: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if prominent {
                buttonStyle(.glassProminent)
            } else {
                buttonStyle(.glass)
            }
        } else if prominent {
            buttonStyle(.borderedProminent)
        } else {
            buttonStyle(.bordered)
        }
    }
}


struct CardBackground: ViewModifier {
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = 24

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .liquidGlassSurface(cornerRadius: cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Theme.separator, lineWidth: 0.8)
            )
            .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 4)
    }
}

extension View {
    @MainActor
    func cardStyle(padding: CGFloat = 16, cornerRadius: CGFloat = 24) -> some View {
        modifier(CardBackground(padding: padding, cornerRadius: cornerRadius))
    }
}

// MARK: - Intestazioni

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(.title3, design: .rounded, weight: .bold))
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Etichette e badge

struct TagChip: View {
    let text: String
    var color: Color = Theme.brand
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.caption2.weight(.bold))
            }
            Text(text)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .liquidGlassCapsule(tint: color)
    }
}

struct StatusBadge: View {
    let text: String
    let color: Color
    var symbol: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.caption.weight(.bold))
            }
            Text(text)
                .font(.caption.weight(.bold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .liquidGlassCapsule(tint: color)
    }
}

// MARK: - Icone

struct IconTile: View {
    let symbol: String
    var tint: Color = Theme.brand
    var size: CGFloat = 38

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    var body: some View {
        if #available(iOS 26.0, *), !reduceTransparency {
            Image(systemName: symbol)
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .liquidGlassSurface(cornerRadius: size * 0.28, tint: tint, fallback: tint)
                .accessibilityHidden(true)
        } else {
            Image(systemName: symbol)
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Statistiche

struct StatTile: View {
    let title: String
    let value: String
    var subtitle: String? = nil
    let symbol: String
    var tint: Color = Theme.brand

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .liquidGlassSurface(cornerRadius: 9, tint: tint, fallback: tint.opacity(0.14))
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(padding: 14, cornerRadius: 20)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(value)\(subtitle.map { ", \($0)" } ?? "")")
    }
}

struct MacroSummaryStrip: View {
    let totals: MacroTotals

    var body: some View {
        HStack(spacing: 0) {
            column(title: "Calorie", value: Formatters.decimal(totals.calories, maxDigits: 0), unit: "kcal", color: Theme.energy)
            divider
            column(title: "Proteine", value: Formatters.decimal(totals.protein, maxDigits: 0), unit: "g", color: Theme.brand)
            divider
            column(title: "Carboidrati", value: Formatters.decimal(totals.carbs, maxDigits: 0), unit: "g", color: Theme.scheduled)
            divider
            column(title: "Grassi", value: Formatters.decimal(totals.fat, maxDigits: 0), unit: "g", color: Theme.nutrition)
        }
        .accessibilityElement(children: .combine)
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.separator)
            .frame(width: 1, height: 30)
    }

    private func column(title: String, value: String, unit: String, color: Color) -> some View {
        VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                Text(unit)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .foregroundStyle(color)
    }
}

struct MacroProgressRow: View {
    let kind: MacroKind
    let value: Double
    let goal: Double

    private var fraction: Double {
        guard goal > 0 else { return 0 }
        return value / goal
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: kind.symbolName)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.macroColor(kind))
                Text(kind.title)
                    .font(.footnote.weight(.semibold))
                Spacer(minLength: 8)
                Text("\(kind.formattedCompact(value)) / \(kind.formattedCompact(goal))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(Formatters.percent(fraction))
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.macroColor(kind))
                    .frame(minWidth: 40, alignment: .trailing)
            }
            ProgressView(value: min(max(fraction, 0), 1))
                .tint(Theme.macroColor(kind))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(kind.title): \(kind.formatted(value)) su \(kind.formatted(goal)), \(Formatters.percent(fraction))")
    }
}

struct MacroProgressList: View {
    let totals: MacroTotals
    let settings: UserSettings?
    var showsCalories: Bool = true

    var body: some View {
        VStack(spacing: 12) {
            if showsCalories {
                row(.calories)
            }
            row(.protein)
            row(.carbs)
            row(.fat)
        }
    }

    @ViewBuilder
    private func row(_ kind: MacroKind) -> some View {
        let goal = kind.goal(in: settings)
        if goal > 0 {
            MacroProgressRow(kind: kind, value: kind.value(in: totals), goal: goal)
        }
    }
}

// MARK: - Stati vuoti

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Theme.brand)
                .frame(width: 68, height: 68)
                .liquidGlassCapsule(tint: Theme.brand)
                .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text(title)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .liquidGlassButton(prominent: true)
                    .tint(Theme.brand)
                    .controlSize(.large)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 18)
    }
}

// MARK: - Etichette informative

struct InfoBanner: View {
    let text: String
    var symbol: String = "info.circle.fill"
    var tint: Color = Theme.brand

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .liquidGlassSurface(cornerRadius: 14, tint: tint, fallback: tint.opacity(0.09))
    }
}

struct ErrorBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .liquidGlassSurface(cornerRadius: 14, tint: .red, fallback: Color.red.opacity(0.10))
    }
}

// MARK: - Campi numerici

struct NumericField: View {
    let title: String
    @Binding var value: Double
    var suffix: String = ""
    var placeholder: String = "0"

    var body: some View {
        HStack(spacing: 6) {
            TextField(placeholder, value: $value, format: .number.precision(.fractionLength(0...2)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .accessibilityLabel(title)
            if !suffix.isEmpty {
                Text(suffix)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct IntegerField: View {
    let title: String
    @Binding var value: Int
    var suffix: String = ""
    var placeholder: String = "0"

    var body: some View {
        HStack(spacing: 6) {
            TextField(placeholder, value: $value, format: .number)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .accessibilityLabel(title)
            if !suffix.isEmpty {
                Text(suffix)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Sezione con freccia

struct DisclosureRow<Content: View>: View {
    let title: String
    let subtitle: String?
    let content: () -> Content
    @State private var isExpanded = false

    init(title: String, subtitle: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.snappy(duration: 0.25)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        if let subtitle {
                            Text(subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title), \(isExpanded ? "espandi per nascondere" : "espandi per mostrare")")
            if isExpanded {
                content()
                    .padding(.top, 12)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}
