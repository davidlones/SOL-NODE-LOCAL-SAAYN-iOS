import Foundation

enum Mode: String, CaseIterable, Identifiable {
  case tuned
  case legacy = "Sol v6.1"
  static var productLabel: String {
    guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    else { return "Sol" }
    return "Sol v" + version
  }
  var label: String { self == .tuned ? Self.productLabel : rawValue }
  case base = "Original"
  case draft = "Draft"
  var usesProjection: Bool { self == .tuned || self == .legacy }
  var summary: String {
    switch self {
    case .tuned: return "Device tools and ranked guide evidence"
    case .legacy: return "Build 9 routing and guide excerpts"
    case .base: return "Original spreadsheet GPT-2 weights"
    case .draft: return "Continue text without chat history"
    }
  }
  var id: Self { self }
}
struct Saved: Codable, Identifiable {
  var id = UUID()
  var date = Date()
  let mode: String
  let turns: [Turn]
}

struct Active: Codable {
  let version: Int
  let session: Saved
}
// A lost acknowledgement never authorizes a second submission.
struct JobRecord: Codable {
  enum Phase: String, Codable { case sending, complete, failed, cancelled, uncertain }
  var id = UUID()
  var phase = Phase.sending
  var date = Date()
  mutating func reconcile() { if phase == .sending { phase = .uncertain } }
}
struct AlertRecord: Identifiable, Codable {
  var id = UUID()
  let date: Date, kind: String, title: String
  var state = "Submitting"
  var line: String { "\(date.formatted()) · \(kind) · \(state)" }

  func conflicts(_ other: AlertRecord) -> Bool {
    state != "Cancelled" && kind == other.kind && title == other.title
      && abs(date.timeIntervalSince(other.date)) < 60
  }
  func reconciled(waiting: Bool, delivered: Bool) -> String {
    guard ["Submitting", "Pending", "Unconfirmed"].contains(state) else { return state }
    return delivered ? "Delivered" : waiting ? "Pending" : "Unconfirmed"
  }
  func delay(at now: Date, authorized: Bool) throws -> TimeInterval {
    guard authorized else { throw SolError("Notifications denied") }
    let interval = date.timeIntervalSince(now)
    guard interval > 1 else { throw SolError("Choose a future time") }
    return interval
  }
}
