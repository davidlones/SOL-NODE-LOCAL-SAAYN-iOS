import Foundation

struct CloudBody: Codable {
  var message: String, session: String, profile: String, persist: Bool
  var stream: Bool { true }
  func encoded() throws -> Data {
    guard ["text_fast", "reasoning"].contains(profile),
      !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, message.count <= 12000,
      UUID(uuidString: session) != nil
    else { throw SolError("Check session, profile and message (1–12,000 characters).") }
    return try JSONSerialization.data(
      withJSONObject: [
        "message": message, "session": session, "profile": profile, "persist": persist,
        "stream": stream, "allow_actions": false, "allow_fallback_answer": false,
      ], options: [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes])
  }
}
struct StreamReader {
  private var line = Data(), payload = [String](), kind = "", size = 0, eventSize = 0
  private(set) var answer = "", state = "Waiting", done = false
  mutating func feed(_ byte: UInt8) throws {
    size += 1
    guard !done, size <= 1_048_576, line.count < 65536 else {
      throw SolError("Unexpected or oversized stream")
    }
    if byte != 10 {
      line.append(byte)
      return
    }
    if line.last == 13 { line.removeLast() }
    guard let text = String(data: line, encoding: .utf8) else { throw SolError("Invalid UTF-8") }
    line.removeAll(keepingCapacity: true)
    if text.hasPrefix("event:") {
      kind = String(text.dropFirst(6)).trimmingCharacters(in: .whitespaces)
    }
    if text.hasPrefix("data:") {
      eventSize += text.utf8.count
      guard eventSize <= 65536 else { throw SolError("Event too long") }
      payload.append(String(text.dropFirst(5)))
    }
    guard text.isEmpty else { return }
    defer {
      payload = []
      kind = ""
      eventSize = 0
    }
    guard !payload.isEmpty else { return }
    let raw = Data(payload.joined(separator: "\n").utf8)
    guard let obj = try JSONSerialization.jsonObject(with: raw) as? [String: Any],
      obj["fallback"] as? Bool != true, obj["fallback_answer"] as? Bool != true
    else { throw SolError("Unverified server response") }
    switch obj["type"] as? String ?? kind {
    case "status": state = obj["state"] as? String ?? "Working"
    case "delta":
      guard let part = obj["delta"] as? String else { throw SolError("Missing delta") }
      answer += part
    case "done":
      if let final = obj["message"] as? String, !final.isEmpty { answer = final }
      guard !answer.isEmpty else { throw SolError("No answer received") }
      done = true
      state = "Complete"
    case "error": throw SolError(String((obj["error"] as? String ?? "Server error").prefix(256)))
    default: throw SolError("Unexpected stream event")
    }
  }
  func finish() throws { guard done else { throw SolError("Disconnected · incomplete") } }
}
struct Review {
  enum Phase { case preview, active, complete, cancelled, failed }
  private(set) var phase = Phase.preview
  let data: Data
  mutating func authorize(_ current: Data) throws -> Data {
    guard phase == .preview, current == data else { throw SolError("Review the updated request") }
    phase = .active
    return data
  }
  mutating func end(_ result: Phase) {
    if phase == .active || phase == .preview && result == .cancelled { phase = result }
  }
}
