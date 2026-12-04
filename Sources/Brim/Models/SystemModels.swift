import AppKit
import EventKit
import IOKit.ps
import SwiftUI

// MARK: Battery

final class BatteryModel: ObservableObject {
    @Published var percent = 100
    @Published var charging = false
    @Published var pluggedIn = false
    @Published var hasBattery = false
    @Published var minutesLeft: Int?

    /// Called with the new plugged-in state when power is connected or removed.
    var onPowerChange: ((Bool) -> Void)?
    private var timer: Timer?

    func start() {
        read(initial: true)
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.read(initial: false) }
    }

    private func read(initial: Bool) {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let list = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            hasBattery = true
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            percent = max > 0 ? Int((Double(cur) / Double(max) * 100).rounded()) : cur
            charging = d[kIOPSIsChargingKey] as? Bool ?? false
            let plugged = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let mins = d[kIOPSTimeToEmptyKey] as? Int ?? -1
            minutesLeft = mins > 0 && !plugged ? mins : nil
            if plugged != pluggedIn {
                pluggedIn = plugged
                if !initial { onPowerChange?(plugged) }
            }
            return
        }
        hasBattery = false
    }

    var symbol: String {
        if pluggedIn { return "battery.100percent.bolt" }
        switch percent {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    var color: Color {
        if pluggedIn || charging { return Color(red: 0.36, green: 0.86, blue: 0.47) }
        if percent <= 20 { return Color(red: 1, green: 0.35, blue: 0.3) }
        return .white
    }
}

// MARK: Calendar

final class CalendarModel: ObservableObject {
    struct Item: Identifiable {
        var id: String
        var title: String
        var start: Date
        var end: Date
        var allDay: Bool
        var color: Color
    }

    enum Access { case notDetermined, granted, denied }

    @Published var items: [Item] = []
    @Published var access: Access = .notDetermined
    private let store = EKEventStore()
    private var timer: Timer?

    func start() {
        refreshAccess()
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.load()
        }
        timer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in self?.load() }
    }

    private func refreshAccess() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess, .authorized: access = .granted; load()
        case .notDetermined: access = .notDetermined
        default: access = .denied
        }
    }

    func requestAccess() {
        if access == .denied {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
            return
        }
        store.requestFullAccessToEvents { [weak self] _, _ in
            DispatchQueue.main.async { self?.refreshAccess() }
        }
    }

    func load() {
        guard access == .granted else { return }
        let cal = Calendar.current
        let now = Date()
        let end = cal.date(byAdding: .day, value: 2, to: cal.startOfDay(for: now))!
        let pred = store.predicateForEvents(withStart: now, end: end, calendars: nil)
        items = store.events(matching: pred)
            .filter { $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(4)
            .map { Item(id: $0.eventIdentifier ?? UUID().uuidString, title: $0.title ?? "Untitled",
                        start: $0.startDate, end: $0.endDate, allDay: $0.isAllDay,
                        color: Color(cgColor: $0.calendar.cgColor)) }
    }

    func openCalendar() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
    }

    func loadPreview() {
        access = .granted
        let now = Date()
        items = [
            Item(id: "1", title: "Robotics build session", start: now.addingTimeInterval(1800), end: now.addingTimeInterval(7200),
                 allDay: false, color: Color(red: 0.98, green: 0.55, blue: 0.25)),
            Item(id: "2", title: "Calc study group", start: now.addingTimeInterval(14400), end: now.addingTimeInterval(18000),
                 allDay: false, color: Color(red: 0.38, green: 0.62, blue: 1)),
        ]
    }
}
