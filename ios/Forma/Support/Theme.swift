import Foundation
import SwiftUI
import UIKit

@MainActor
enum Theme {
    // Colori di marca
    static let brand = Color(red: 0.05, green: 0.62, blue: 0.44)
    static let brandDeep = Color(red: 0.02, green: 0.38, blue: 0.31)
    static let brandLight = Color(red: 0.38, green: 0.86, blue: 0.62)

    static let nutrition = Color(red: 0.95, green: 0.42, blue: 0.27)
    static let nutritionDeep = Color(red: 0.74, green: 0.24, blue: 0.16)
    static let energy = Color(red: 0.96, green: 0.62, blue: 0.14)
    static let health = Color(red: 0.91, green: 0.22, blue: 0.36)
    static let progress = Color(red: 0.36, green: 0.40, blue: 0.92)

    static let scheduled = Color(red: 0.15, green: 0.46, blue: 0.92)
    static let completed = Color(red: 0.05, green: 0.62, blue: 0.44)
    static let skipped = Color(red: 0.91, green: 0.52, blue: 0.14)
    static let rest = Color(red: 0.55, green: 0.42, blue: 0.90)

    // Superfici
    static let background = Color(uiColor: UIColor.systemGroupedBackground)
    static let card = Color(uiColor: UIColor.secondarySystemGroupedBackground)
    static let elevated = Color(uiColor: UIColor.tertiarySystemGroupedBackground)
    static let separator = Color(uiColor: UIColor.separator).opacity(0.22)

    /// Sfondo ambientale tenue: dà al Liquid Glass colore e profondità da
    /// rifrangere senza compromettere la leggibilità dei contenuti.
    static var ambientBackground: some View {
        ZStack {
            background
            RadialGradient(
                colors: [brand.opacity(0.20), .clear],
                center: .topLeading,
                startRadius: 20,
                endRadius: 430
            )
            RadialGradient(
                colors: [nutrition.opacity(0.13), .clear],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 380
            )
            RadialGradient(
                colors: [progress.opacity(0.11), .clear],
                center: .bottomTrailing,
                startRadius: 20,
                endRadius: 460
            )
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    // Gradienti
    static var brandGradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.02, green: 0.36, blue: 0.30), Color(red: 0.06, green: 0.64, blue: 0.45)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var nutritionGradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.72, green: 0.22, blue: 0.16), Color(red: 0.98, green: 0.48, blue: 0.27)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var healthGradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.66, green: 0.10, blue: 0.26), Color(red: 0.97, green: 0.32, blue: 0.42)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var progressGradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.22, green: 0.24, blue: 0.70), Color(red: 0.48, green: 0.42, blue: 0.96)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var restGradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.32, green: 0.24, blue: 0.66), Color(red: 0.62, green: 0.48, blue: 0.95)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var subtleGradient: LinearGradient {
        LinearGradient(
            colors: [brand.opacity(0.16), brand.opacity(0.03)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    // MARK: Mappature

    static func color(for kind: CalendarEventKind) -> Color {
        switch kind {
        case .scheduled: scheduled
        case .completed: completed
        case .skipped: skipped
        case .rest: rest
        }
    }

    static func gradient(for kind: CalendarEventKind) -> LinearGradient {
        switch kind {
        case .scheduled:
            LinearGradient(colors: [Color(red: 0.08, green: 0.30, blue: 0.68), scheduled], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .completed:
            brandGradient
        case .skipped:
            LinearGradient(colors: [Color(red: 0.66, green: 0.34, blue: 0.06), skipped], startPoint: .topLeading, endPoint: .bottomTrailing)
        case .rest:
            restGradient
        }
    }

    static func color(for group: MuscleGroup) -> Color {
        switch group {
        case .petto: Color(red: 0.90, green: 0.33, blue: 0.39)
        case .schiena: Color(red: 0.22, green: 0.48, blue: 0.90)
        case .spalle: Color(red: 0.95, green: 0.58, blue: 0.16)
        case .bicipiti: Color(red: 0.55, green: 0.40, blue: 0.90)
        case .tricipiti: Color(red: 0.86, green: 0.36, blue: 0.72)
        case .gambe: Color(red: 0.08, green: 0.62, blue: 0.56)
        case .glutei: Color(red: 0.88, green: 0.44, blue: 0.24)
        case .core: Color(red: 0.76, green: 0.62, blue: 0.10)
        case .cardio: Color(red: 0.90, green: 0.24, blue: 0.32)
        case .corpoLibero: Color(red: 0.30, green: 0.60, blue: 0.34)
        case .altro: Color(red: 0.42, green: 0.48, blue: 0.58)
        }
    }

    static func symbol(for group: MuscleGroup) -> String {
        switch group {
        case .petto: "figure.strengthtraining.traditional"
        case .schiena: "figure.rower"
        case .spalle: "figure.arms.open"
        case .bicipiti: "dumbbell.fill"
        case .tricipiti: "dumbbell.fill"
        case .gambe: "figure.step.training"
        case .glutei: "figure.strengthtraining.functional"
        case .core: "figure.core.training"
        case .cardio: "figure.run"
        case .corpoLibero: "figure.mixed.cardio"
        case .altro: "figure.highintensity.intervaltraining"
        }
    }

    static func macroColor(_ macro: MacroKind) -> Color {
        switch macro {
        case .calories: energy
        case .protein: brand
        case .carbs: scheduled
        case .fat: nutrition
        }
    }
}
