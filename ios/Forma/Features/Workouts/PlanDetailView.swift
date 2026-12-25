import Foundation
import SwiftUI
import SwiftData

private struct PlanExerciseGroup: Identifiable {
    let id: MuscleGroup
    let exercises: [WorkoutExercise]
}

struct PlanDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let plan: WorkoutPlan

    @State private var showEditor = false
    @State private var showSchedule = false
    @State private var showDeleteConfirm = false
    @State private var groupByMuscle = true
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                headerCard

                if !plan.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeader(title: "Note personali")
                        Text(plan.notes)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .cardStyle()
                }

                exercisesSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Scheda")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showEditor = true
                    } label: {
                        Label("Modifica scheda", systemImage: "pencil")
                    }
                    Button {
                        duplicate()
                    } label: {
                        Label("Duplica scheda", systemImage: "plus.square.on.square")
                    }
                    Divider()
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("Elimina scheda", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body.weight(.semibold))
                }
                .accessibilityLabel("Azioni scheda")
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            scheduleBar
        }
        .sheet(isPresented: $showEditor) {
            NavigationStack {
                PlanEditorView(plan: plan)
            }
        }
        .sheet(isPresented: $showSchedule) {
            NavigationStack {
                ScheduleWorkoutSheet(plan: plan)
            }
        }
        .confirmationDialog("Eliminare la scheda?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Elimina \"\(plan.name)\"", role: .destructive) {
                deletePlan()
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Gli allenamenti già programmati o registrati restano nel calendario e nello storico con il nome della scheda.")
        }
        .alert("Operazione non riuscita", isPresented: errorAlertBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "dumbbell.fill")
                    .font(.title2.weight(.semibold))
                    .frame(width: 48, height: 48)
                    .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.name)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    if !plan.planDescription.isEmpty {
                        Text(plan.planDescription)
                            .font(.subheadline)
                            .opacity(0.9)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if !plan.muscleGroups.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(plan.muscleGroups) { group in
                            TagChip(
                                text: group.rawValue,
                                color: .white.opacity(0.95),
                                symbol: Theme.symbol(for: group)
                            )
                            .background(Color.white.opacity(0.16), in: Capsule())
                        }
                    }
                }
            }

            HStack(spacing: 0) {
                headerStat(value: "\(plan.exercises.count)", label: "Esercizi")
                Rectangle().fill(Color.white.opacity(0.25)).frame(width: 1, height: 30)
                headerStat(value: "\(plan.totalTargetSets)", label: "Serie totali")
                Rectangle().fill(Color.white.opacity(0.25)).frame(width: 1, height: 30)
                headerStat(value: Formatters.dateShort(plan.updatedAt), label: "Ultima modifica")
            }
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Color.black.opacity(0.14), radius: 16, x: 0, y: 8)
    }

    private func headerStat(value: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption2)
                .opacity(0.82)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var exercisesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Esercizi",
                subtitle: plan.exercises.isEmpty ? "La scheda non contiene ancora esercizi." : "Tocca Modifica per aggiungere, cambiare o riordinare gli esercizi."
            )

            if plan.exercises.isEmpty {
                EmptyStateView(
                    symbol: "plus.circle",
                    title: "Scheda vuota",
                    message: "Aggiungi almeno un esercizio per poter programmare e avviare l'allenamento.",
                    actionTitle: "Aggiungi esercizi",
                    action: { showEditor = true }
                )
                .cardStyle(padding: 8)
            } else {
                if plan.exercises.count > 1 {
                    Picker("Vista esercizi", selection: $groupByMuscle) {
                        Text("Per gruppo").tag(true)
                        Text("Ordine").tag(false)
                    }
                    .pickerStyle(.segmented)
                }

                if groupByMuscle {
                    ForEach(groupedExercises) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: Theme.symbol(for: group.id))
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(Theme.color(for: group.id))
                                Text(group.id.rawValue)
                                    .font(.subheadline.weight(.bold))
                                Text("· \(group.exercises.count)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.top, 4)

                            ForEach(group.exercises) { exercise in
                                PlanExerciseCard(exercise: exercise, number: nil)
                            }
                        }
                    }
                } else {
                    ForEach(Array(plan.sortedExercises.enumerated()), id: \.element.id) { index, exercise in
                        PlanExerciseCard(exercise: exercise, number: index + 1)
                    }
                }
            }
        }
    }

    private var groupedExercises: [PlanExerciseGroup] {
        var order: [MuscleGroup] = []
        var map: [MuscleGroup: [WorkoutExercise]] = [:]
        for exercise in plan.sortedExercises {
            let group = exercise.muscleGroup
            if map[group] == nil {
                order.append(group)
            }
            map[group, default: []].append(exercise)
        }
        return order.map { PlanExerciseGroup(id: $0, exercises: map[$0] ?? []) }
    }

    private var scheduleBar: some View {
        VStack(spacing: 6) {
            Button {
                showSchedule = true
            } label: {
                Label("Programma allenamento", systemImage: "calendar.badge.plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.brand)
            .controlSize(.large)
            .disabled(plan.exercises.isEmpty)

            if plan.exercises.isEmpty {
                Text("Aggiungi almeno un esercizio per programmare la scheda.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.bar)
    }

    private var errorAlertBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { isPresented in
                if !isPresented { errorMessage = nil }
            }
        )
    }

    private func duplicate() {
        _ = plan.duplicate(in: modelContext)
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            errorMessage = "Impossibile duplicare la scheda: \(error.localizedDescription)"
        }
    }

    private func deletePlan() {
        modelContext.delete(plan)
        do {
            try modelContext.save()
            dismiss()
        } catch {
            modelContext.rollback()
            errorMessage = "Impossibile eliminare la scheda: \(error.localizedDescription)"
        }
    }
}

struct PlanExerciseCard: View {
    let exercise: WorkoutExercise
    let number: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                if let number {
                    Text("\(number)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.color(for: exercise.muscleGroup))
                        .frame(width: 26, height: 26)
                        .background(Theme.color(for: exercise.muscleGroup).opacity(0.12), in: Circle())
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.name)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            TagChip(
                                text: exercise.muscleGroup.rawValue,
                                color: Theme.color(for: exercise.muscleGroup),
                                symbol: Theme.symbol(for: exercise.muscleGroup)
                            )
                            TagChip(text: "\(exercise.targetSets) × \(exercise.targetReps)", color: Theme.brand, symbol: "repeat")
                            TagChip(
                                text: exercise.targetWeight > 0 ? Formatters.kg(exercise.targetWeight) : "Corpo libero",
                                color: Theme.energy,
                                symbol: "scalemass.fill"
                            )
                            TagChip(text: "Recupero \(Formatters.rest(exercise.restSeconds))", color: Theme.scheduled, symbol: "timer")
                        }
                    }
                }
            }

            if !exercise.exerciseDescription.isEmpty {
                Text(exercise.exerciseDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !exercise.notes.isEmpty {
                Label(exercise.notes, systemImage: "note.text")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .cardStyle(padding: 14, cornerRadius: 20)
    }
}

struct ScheduleWorkoutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let plan: WorkoutPlan

    @State private var date = AppCalendar.startOfDay(Date())
    @State private var includeTime = false
    @State private var time = Date()
    @State private var notes = ""
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section("Scheda") {
                LabeledContent("Scheda", value: plan.name)
                LabeledContent("Esercizi", value: "\(plan.exercises.count)")
                LabeledContent("Serie totali", value: "\(plan.totalTargetSets)")
            }

            Section {
                DatePicker("Giorno", selection: $date, in: AppCalendar.startOfDay(Date())..., displayedComponents: .date)
                Toggle("Aggiungi orario", isOn: $includeTime.animation(.snappy(duration: 0.2)))
                if includeTime {
                    DatePicker("Orario", selection: $time, displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("Quando")
            } footer: {
                Text("Puoi spostare o modificare l'allenamento in qualsiasi momento dal calendario.")
            }

            Section("Note (facoltative)") {
                TextField("Note per questo allenamento", text: $notes, axis: .vertical)
                    .lineLimit(2...4)
            }

            Section {
                Button {
                    save()
                } label: {
                    Label("Programma allenamento", systemImage: "calendar.badge.plus")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.brand)
                .controlSize(.large)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Programma allenamento")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Annulla") {
                    dismiss()
                }
            }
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
        let day = AppCalendar.startOfDay(date)
        let eventTime = includeTime ? AppCalendar.combine(day: day, time: time) : nil
        do {
            _ = try WorkoutScheduler.schedule(plan: plan, on: day, time: eventTime, notes: notes, context: modelContext)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
