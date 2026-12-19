import SwiftUI
import UserNotifications

struct Revision: Identifiable, Codable {
  var id = UUID(), date = Date()
  let text: String, output: String
}
struct LabEditor: View {
  @EnvironmentObject var s: Store
  @State private var source = "import sol\nsol.call(\"device.battery\")"
  @State private var output = ""
  @State private var revisions = [Revision]()
  @State private var task: Task<Void, Never>?
  @State private var loaded = false
  var body: some View {
    NavigationStack {
      Form {
        Section("Python cell") {
          TextEditor(text: $source).font(.body.monospaced()).frame(minHeight: 160)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
          Text(
            "Editor only. No Python runtime installed. Save revisions here or test a separate, explicitly selected local read. Code is never sent or executed."
          ).font(.caption)
          Button("Save revision") { save() }.disabled(!loaded || source.utf8.count > 32000)
        }
        Section("SDK · manual broker test") {
          Menu("Read from this iPhone") {
            ForEach(Access(caller: .script).visible, id: \.self) { op in
              Button(op.rawValue) {
                task = Task {
                  defer { task = nil }
                  do {
                    let turn = try await s.coordinator.run(
                      op.rawValue, .read(op), provider: s, access: Access(caller: .script))
                    try Task.checkCancellation()
                    output = String(turn.answer.prefix(4096))
                    save()
                  } catch { output = error.localizedDescription }
                }
              }
            }
          }.disabled(task != nil)
          if task != nil { Button("Cancel") { task?.cancel() } }
          Text(output).textSelection(.enabled)
        }
        Section("Revisions and broker results · latest 30") {
          ForEach(revisions) { r in
            Button(
              r.date.formatted(date: .numeric, time: .standard) + " · " + String(r.text.prefix(28))
            ) {
              source = r.text
              output = r.output
            }
          }
        }
      }.navigationTitle("Sandbox").onAppear {
        do {
          revisions = try s.read("cells-v1.json") ?? []
          loaded = true
        } catch { s.problem = error.localizedDescription }
      }
    }
  }
  func save() {
    guard loaded, source.utf8.count <= 32000 else { return }
    let next = Array(([Revision(text: source, output: output)] + revisions).prefix(30))
    do {
      try s.write(next, "cells-v1.json")
      revisions = next
    } catch { s.problem = error.localizedDescription }
  }
}
struct ClockPanel: View {
  @EnvironmentObject var s: Store
  @State var records = [AlertRecord]()
  @State var kind = "Scheduled"
  @State var title = ""
  @State var date = Date().addingTimeInterval(600)
  @State var busy = false
  @State var loaded = false
  @AppStorage("alertsEnabled") var audible = true
  @AppStorage("privateAlerts") var hide = true
  let center = UNUserNotificationCenter.current()
  var body: some View {
    Form {
      Section("One-time alert · this iPhone") {
        Picker("Type", selection: $kind) {
          ForEach(["Medication", "Custom", "Scheduled", "Chime"], id: \.self) { Text($0) }
        }
        TextField("Local label", text: $title)
        DatePicker("When", selection: $date, in: Date()...)
        Text(
          "Fixed instant · " + TimeZone.current.identifier
            + ". Delivery depends on system settings. No peer sync."
        ).font(.caption)
        Toggle("Hide label in notification", isOn: $hide)
        Toggle("Use system alert sound", isOn: $audible)
        Button("Schedule on this phone") { Task { await schedule() } }.disabled(
          busy || !loaded || title.isEmpty)
      }
      Section("Master log") {
        ShareLink(item: records.map(\.line).joined(separator: "\n")) {
          Text("Share log without labels")
        }
        ForEach(records) { r in
          VStack(alignment: .leading) {
            Text(r.title)
            Text(r.line).font(.caption)
            if r.state == "Pending" {
              Button("Cancel") {
                center.removePendingNotificationRequests(withIdentifiers: [r.id.uuidString])
                change(r, "Cancelled")
              }.buttonStyle(.borderless)
            } else if r.state == "Delivered" || r.state == "Unconfirmed" {
              Button("Acknowledge") {
                center.removeDeliveredNotifications(withIdentifiers: [r.id.uuidString])
                change(r, "Acknowledged")
              }.buttonStyle(.borderless)
            }
          }
        }
      }
    }.navigationTitle("Unified Clock").task { await refresh() }.refreshable { await refresh() }
  }
  func persist() throws { try s.write(records, "clock-v1.json") }
  func change(_ r: AlertRecord, _ state: String) {
    guard let i = records.firstIndex(where: { $0.id == r.id }) else { return }
    records[i].state = state
    do { try persist() } catch { s.problem = error.localizedDescription }
  }
  func refresh() async {
    guard !busy else { return }
    busy = true
    defer { busy = false }
    do {
      records = try s.read("clock-v1.json") ?? []
      let waiting = await center.pendingNotificationRequests().map(\.identifier)
      let sent = await center.deliveredNotifications().map { $0.request.identifier }
      for r in records where ["Submitting", "Pending", "Unconfirmed"].contains(r.state) {
        let id = r.id.uuidString
        change(
          r, r.reconciled(waiting: waiting.contains(id), delivered: sent.contains(id)))
      }
      loaded = true
    } catch { s.problem = error.localizedDescription }
  }
  func schedule() async {
    guard !busy else { return }
    busy = true
    defer { busy = false }
    let r = AlertRecord(date: date, kind: kind, title: title)
    guard !records.contains(where: { $0.conflicts(r) }) else {
      s.problem = "Already recorded"
      return
    }
    let content = UNMutableNotificationContent()
    content.title = "SOL"
    content.body = hide ? "Open Unified Clock" : title
    if audible { content.sound = .default }
    do {
      let authorized = try await center.requestAuthorization(options: [.alert, .sound])
      let interval = try r.delay(at: Date(), authorized: authorized)
      records.insert(r, at: 0)
      try persist()
      try await center.add(
        UNNotificationRequest(
          identifier: r.id.uuidString, content: content,
          trigger: UNTimeIntervalNotificationTrigger(
            timeInterval: interval, repeats: false)))
      change(r, "Pending")
    } catch {
      change(r, "Unconfirmed")
      s.problem = error.localizedDescription
    }
  }
}
