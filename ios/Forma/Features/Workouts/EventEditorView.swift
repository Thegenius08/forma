import Foundation
import SwiftUI
import SwiftData

struct EventEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkoutPlan.name) private var plans: [WorkoutPlan]

    let event: CalendarEvent?
    private let originalPlanID: UUID?

    @State private var date: Date
    @State private var includeTime: Bool
    @State private var time: Date
    @State private var planID: UUID?
    @State private var notes: String
    @State private var errorMessage: String?

    init(event: CalendarEvent?, initialDate: Date) {
        self.event = event
        self.originalPlanID = event?.planID
        let baseDate = event?.date ?? initialDate
        _date = State(initialValue: AppCalendar.startOfDay(baseDate))
        _includeTime = State(initialValue: event?.time != nil)
        _time = State(initialValue: event?.time ?? Date())
        _planID = State(initialValue: event?.planID)
        _notes = State(initialValue: event?.notes ?? "")
    }

    private var selectedPlan: WorkoutPlan? {
        guard let planID else { return nil }
        return plans.first { $0.id == planID }
    }

    private var originalPlanMissing: Bool {
        guard let originalPlanID else { return false }
        return !plans.contains { $0.id == originalPlanID }
    }

    var body: some View {
        Form {
            Section {
                if plans.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Nessuna scheda disponibile", systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.orange)
                        Text("Crea prima una scheda nella sezione Schede, poi torna qui per programmare l'allenamento.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Picker("Scheda", selection: $planID) {
                        if planID == nil {
                            Text("Seleziona una scheda").tag(UUID?.none)
                        }
                        ForEach(plans) { plan in
                            Text(plan.name).tag(Optional(plan.id))
                        }
                    }
                    if originalPlanMissing {
                        Text("La scheda originale non è più disponibile. Seleziona una nuova scheda per questo evento.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    if let selectedPlan {
                        LabeledContent("Esercizi", value: "\(selectedPlan.exercises.count)")
                        LabeledContent("Serie totali", value: "\(selectedPlan.totalTargetSets)")
                        if selectedPlan.exercises.isEmpty {
                            Text("Questa scheda non contiene esercizi: potrai salvarla, ma non sarà possibile avviare l'allenamento finché non ne aggiungi almeno uno.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }
            } header: {
                Text("Scheda di allenamento")
            }

            Section {
                DatePicker("Giorno", selection: $date, displayedComponents: .date)
                Toggle("Aggiungi orario", isOn: $includeTime.animation(.snappy(duration: 0.2)))
                if includeTime {
                    DatePicker("Orario", selection: $time, displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("Quando")
            } footer: {
                Text(event == nil
                     ? "Se il giorno era segnato come riposo, l'evento di riposo verrà rimosso automaticamente."
                     : "Cambia il giorno per spostare l'allenamento. La scheda originale non viene modificata.")
            }

            Section("Note (facoltative)") {
                TextField("Note per questo allenamento", text: $notes, axis: .vertical)
                    .lineLimit(2...5)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.ambientBackground)
        .navigationTitle(event == nil ? "Nuovo allenamento" : "Modifica allenamento")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Annulla") {
                    dismiss()
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Salva") {
                    save()
                }
                .fontWeight(.semibold)
                .disabled(plans.isEmpty)
            }
        }
        .onAppear {
            guard !plans.isEmpty else { return }
            if let current = planID, plans.contains(where: { $0.id == current }) {
                return
            }
            planID = plans.first?.id
        }
        .alert("Operazione non riuscita", isPresented: errorAlertBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { isPresented in
                if !isPresented { errorMessage = nil }
            }
        )
    }

    private func save() {
        guard let selectedPlan else {
            errorMessage = plans.isEmpty
                ? "Crea prima una scheda nella sezione Schede."
                : "Seleziona una scheda per questo allenamento."
            return
        }
        let day = AppCalendar.startOfDay(date)
        let eventTime = includeTime ? AppCalendar.combine(day: day, time: time) : nil
        do {
            _ = try WorkoutScheduler.saveEvent(
                event,
                date: day,
                time: eventTime,
                plan: selectedPlan,
                notes: notes,
                context: modelContext
            )
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
