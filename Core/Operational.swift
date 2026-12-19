import Foundation

// A read-only controller. The index cannot supply an answer directly.
enum Lookup: Equatable {
  case index(String)
  case open(UUID)
}
enum Event {
  case reference(UUID)
  case body(UUID, String)
  case missing, stale
}
struct LookupState {
  let topic: String
  private(set) var calls = [Lookup]()
  private(set) var next: Lookup?
  private(set) var answer: String?
  private(set) var reason = "Pending"
  init(_ topic: String) {
    self.topic = topic
    next = .index(topic)
  }
  mutating func accept(_ proposal: Lookup, _ observation: Event) {
    guard next != nil else { return }
    defer { if reason != "Pending" { next = nil } }
    guard calls.count < 3, !calls.contains(proposal), proposal == next else {
      reason = "Rejected"
      return
    }
    calls.append(proposal)
    switch (proposal, observation) {
    case (.index, .reference(let id)): next = .open(id)
    case (.open(let expected), .body(let id, let text)) where expected == id && !text.isEmpty:
      answer = text
      reason = "Satisfied"
    case (_, .stale): reason = "Stale"
    default: reason = "Unresolved"
    }
  }
}
enum PixelOrder { case big, little }
func decode565(_ bytes: [UInt8], order: PixelOrder) throws -> [UInt8] {
  guard bytes.count == 160 * 80 * 2 else { throw SolError("Expected one 160 × 80 RGB565 frame") }
  var rgb = [UInt8]()
  for i in stride(from: 0, to: bytes.count, by: 2) {
    let p =
      order == .big
      ? Int(bytes[i]) * 256 + Int(bytes[i + 1]) : Int(bytes[i + 1]) * 256 + Int(bytes[i])
    rgb += [
      UInt8((p >> 11) * 255 / 31), UInt8(((p >> 5) & 63) * 255 / 63), UInt8((p & 31) * 255 / 31),
    ]
  }
  return rgb
}
