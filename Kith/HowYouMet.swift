import SwiftUI
import SwiftData

/// How much of the date you remember. Stored as text on Person.
enum MetPrecision: String, CaseIterable, Identifiable {
    case day, month, season, year

    var id: String { rawValue }
    var label: String {
        switch self {
        case .day: return "Exact day"
        case .month: return "Month and year"
        case .season: return "Season and year"
        case .year: return "Just the year"
        }
    }
}

enum Season: String, CaseIterable, Identifiable {
    case winter, spring, summer, fall

    var id: String { rawValue }
    var label: String { rawValue.capitalizedFirst }

    /// The month that stands for the season in the saved date.
    var month: Int {
        switch self {
        case .winter: return 1
        case .spring: return 4
        case .summer: return 7
        case .fall: return 10
        }
    }

    init(month: Int) {
        switch month {
        case 3...5: self = .spring
        case 6...8: self = .summer
        case 9...11: self = .fall
        default: self = .winter
        }
    }
}

extension Person {
    var hasMetDetails: Bool { metDate != nil || !metPlace.isEmpty || !metNote.isEmpty }

    /// "June 4, 2019", "June 2019", "Summer 2019" or "2019", depending on what you remember.
    var metDateText: String? {
        guard let metDate else { return nil }
        switch MetPrecision(rawValue: metPrecisionRaw) ?? .day {
        case .day: return metDate.formatted(date: .long, time: .omitted)
        case .month: return metDate.formatted(.dateTime.month(.wide).year())
        case .season:
            let season = Season(month: Calendar.current.component(.month, from: metDate))
            return "\(season.label) \(metDate.formatted(.dateTime.year()))"
        case .year: return metDate.formatted(.dateTime.year())
        }
    }
}

/// What's typed in the form, before it's saved to the person.
struct MetDetails {
    var precision: MetPrecision?   // nil means no date
    var date = Date.now
    var month = Calendar.current.component(.month, from: .now)
    var season = Season(month: Calendar.current.component(.month, from: .now))
    var year = Calendar.current.component(.year, from: .now)
    var place = ""
    var note = ""

    init() {}

    init(_ person: Person) {
        if let saved = person.metDate {
            precision = MetPrecision(rawValue: person.metPrecisionRaw) ?? .day
            date = saved
            month = Calendar.current.component(.month, from: saved)
            season = Season(month: month)
            year = Calendar.current.component(.year, from: saved)
        }
        place = person.metPlace
        note = person.metNote
    }

    static var thisYear: Int { Calendar.current.component(.year, from: .now) }

    /// Months that have already started in the chosen year.
    var months: ClosedRange<Int> {
        1...(year >= Self.thisYear ? Calendar.current.component(.month, from: .now) : 12)
    }

    /// Carries the month, season and year over when you switch how exact the date is.
    mutating func switched(from old: MetPrecision?) {
        let cal = Calendar.current
        if old == .day {
            month = cal.component(.month, from: date)
            year = cal.component(.year, from: date)
        } else if old == .season, Season(month: month) != season {
            month = min(season.month, months.upperBound)
        }
        if precision == .season, old != nil { season = Season(month: month) }
        if old != nil, old != .day, precision == .day {
            let same = cal.component(.month, from: date) == month && cal.component(.year, from: date) == year
            if !same, let d = cal.date(from: DateComponents(year: year, month: month, day: 1, hour: 12)) { date = min(d, .now) }
        }
    }

    func apply(to person: Person) {
        let cal = Calendar.current
        // Partial dates are stored mid-month or mid-year, so changing time zones can't shift them.
        switch precision {
        case nil: person.metDate = nil
        case .day: person.metDate = date
        case .month: person.metDate = cal.date(from: DateComponents(year: year, month: month, day: 15, hour: 12))
        case .season: person.metDate = cal.date(from: DateComponents(year: year, month: season.month, day: 15, hour: 12))
        case .year: person.metDate = cal.date(from: DateComponents(year: year, month: 7, day: 1, hour: 12))
        }
        person.metPrecisionRaw = precision?.rawValue ?? ""
        person.metPlace = place.trimmingCharacters(in: .whitespacesAndNewlines)
        person.metNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Form rows for when, where and how you met.
struct MetFields: View {
    @Binding var met: MetDetails

    var body: some View {
        TextField("Where you met", text: $met.place)
        Picker("When you met", selection: $met.precision.animation()) {
            Text("Not set").tag(MetPrecision?.none)
            ForEach(MetPrecision.allCases) { Text($0.label).tag(MetPrecision?.some($0)) }
        }
        .onChange(of: met.precision) { old, _ in met.switched(from: old) }
        if met.precision == .day {
            DatePicker("Date", selection: $met.date, in: ...Date.now, displayedComponents: .date)
        }
        if met.precision == .month {
            Picker("Month", selection: $met.month) {
                ForEach(met.months, id: \.self) { Text(Calendar.current.monthSymbols[$0 - 1]).tag($0) }
            }
        }
        if met.precision == .season {
            Picker("Season", selection: $met.season) {
                ForEach(Season.allCases) { Text($0.label).tag($0) }
            }
        }
        if let precision = met.precision, precision != .day {
            Picker("Year", selection: $met.year) {
                ForEach((min(met.year, MetDetails.thisYear - 100)...MetDetails.thisYear).reversed(), id: \.self) {
                    Text(verbatim: "\($0)").tag($0)
                }
            }
            .onChange(of: met.year) { met.month = min(met.month, met.months.upperBound) }
        }
        TextField("What was happening?", text: $met.note, axis: .vertical)
            .lineLimit(2...8)
    }
}

/// How you met, on the person's page.
struct MetRow: View {
    let person: Person

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !person.metPlace.isEmpty {
                Label { Text(person.metPlace) } icon: { Image(systemName: "mappin.and.ellipse").foregroundStyle(Theme.accent) }
            }
            if let date = person.metDateText {
                Label { Text(date) } icon: { Image(systemName: "calendar").foregroundStyle(Theme.accent) }
            }
            if !person.metNote.isEmpty {
                Text(person.metNote).multilineTextAlignment(.leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

struct MetSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let person: Person
    @State private var met: MetDetails

    init(person: Person) {
        self.person = person
        _met = State(initialValue: MetDetails(person))
    }

    var body: some View {
        NavigationStack {
            Form { MetFields(met: $met) }
                .scrollDismissesKeyboard(.immediately)
                .navigationTitle("How you met \(person.firstName)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            met.apply(to: person)
                            try? context.save()
                            dismiss()
                        }
                    }
                }
        }
    }
}
