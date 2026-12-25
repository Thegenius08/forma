import Foundation
import SwiftUI

struct PeriodFilterView: View {
    @Binding var filter: DateRangeFilter

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(AnalyticsPeriod.allCases) { period in
                        Button {
                            withAnimation(.snappy(duration: 0.2)) {
                                filter.period = period
                            }
                        } label: {
                            Text(period.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.primary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .liquidGlassCapsule(
                                    tint: filter.period == period ? Theme.brand : .secondary,
                                    interactive: true
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(filter.period == period ? .isSelected : [])
                    }
                }
                .padding(.vertical, 1)
            }

            if filter.period == .custom {
                HStack(spacing: 10) {
                    DatePicker("Dal", selection: $filter.customStart, displayedComponents: .date)
                        .datePickerStyle(.compact)
                    DatePicker("Al", selection: $filter.customEnd, displayedComponents: .date)
                        .datePickerStyle(.compact)
                }
                .font(.footnote.weight(.semibold))
                .onChange(of: filter.customStart) { _, newValue in
                    if newValue > filter.customEnd {
                        filter.customEnd = newValue
                    }
                }
                .onChange(of: filter.customEnd) { _, newValue in
                    if newValue < filter.customStart {
                        filter.customStart = newValue
                    }
                }
            } else {
                HStack(spacing: 10) {
                    DatePicker("Data di riferimento", selection: $filter.anchor, displayedComponents: .date)
                        .datePickerStyle(.compact)
                        .font(.footnote.weight(.semibold))
                    Spacer(minLength: 4)
                    Button("Oggi") {
                        filter.anchor = Date()
                    }
                    .font(.footnote.weight(.bold))
                    .liquidGlassButton()
                    .controlSize(.small)
                    .tint(Theme.brand)
                }
            }

            Label(Formatters.rangeLabel(filter.resolvedInterval), systemImage: "calendar")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .cardStyle(padding: 14, cornerRadius: 20)
    }
}
