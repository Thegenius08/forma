import Foundation
import SwiftData

@MainActor
final class AppContainer {
    let container: ModelContainer
    let errorMessage: String?

    init() {
        let schema = Schema([
            WorkoutPlan.self,
            WorkoutExercise.self,
            CalendarEvent.self,
            WorkoutSession.self,
            PerformedExercise.self,
            PerformedSet.self,
            NutritionPlan.self,
            MealTemplate.self,
            FoodItem.self,
            NutritionDay.self,
            PlannedMeal.self,
            PlannedFood.self,
            ConsumedMeal.self,
            ConsumedFood.self,
            UserSettings.self,
            HealthWorkout.self,
            HeartRateSample.self
        ])

        let configuration = ModelConfiguration("Forma", schema: schema, isStoredInMemoryOnly: false)
        do {
            container = try ModelContainer(for: schema, configurations: [configuration])
            errorMessage = nil
        } catch {
            let fallbackConfiguration = ModelConfiguration("FormaMemoria", schema: schema, isStoredInMemoryOnly: true)
            if let fallback = try? ModelContainer(for: schema, configurations: [fallbackConfiguration]) {
                container = fallback
                errorMessage = "Non è stato possibile aprire l'archivio locale sul dispositivo. L'app è avviata in modalità temporanea: i dati inseriti ora non verranno conservati alla chiusura. Dettaglio: \(error.localizedDescription)"
            } else {
                fatalError("Impossibile inizializzare l'archivio dati di Forma: \(error.localizedDescription)")
            }
        }
    }
}
