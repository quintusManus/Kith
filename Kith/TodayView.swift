import SwiftUI
import SwiftData
import UIKit

struct TodayView: View {
    @Query(sort: \Person.name) var people: [Person]
    @State var showingAdd = false
    @State private var now = Date.now

    init() {}

    var body: some View {
        NavigationStack {
            Group {
                if people.isEmpty {
                    ContentUnavailableView {
                        Label("No one here yet", systemImage: "person.crop.circle.badge.plus")
                    } description: {
                        Text("Add someone you want to keep up with. Save their birthday, notes about their life, and reminders to reach out.")
                    } actions: {
                        Button("Add your first person") { showingAdd = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    digestList
                }
            }
            .navigationTitle(today)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Large navigation titles are always left-aligned, so the date goes in the center of the bar.
                ToolbarItem(placement: .principal) {
                    Text(today)
                        .font(.title.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            .navigationDestination(for: Person.self) { PersonDetailView(person: $0) }
            // Sent at midnight, or when the app comes back on a later day.
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                now = .now
            }
            .sheet(isPresented: $showingAdd) { PersonEditView(person: nil) }
        }
    }

    private var today: String {
        now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    private var digestList: some View {
        let d = TodayDigest(people: people)
        return List {
            Section {
                Text(d.summary)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
            }
            section("Do now", d.now)
            section("Next 7 days", d.week)
            section("Later", d.later)
            section("Anytime", d.anytime)
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ entries: [TimelineEntry]) -> some View {
        if !entries.isEmpty {
            Section(title) { ForEach(entries) { TimelineRow(entry: $0) } }
        }
    }
}
