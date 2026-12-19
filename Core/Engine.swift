import Accelerate
import Foundation

struct SolError: LocalizedError {
  var errorDescription: String? { message }
  let message: String
  init(_ message: String) { self.message = message }
}
struct Turn: Codable, Identifiable {
  var id = UUID()
  var question: String
  var answer: String
  var source: String?
  var prompt: String
  var reason: String
  var tuned: Bool
  var draft: Bool
  var request: String? = nil
  var action: String? = nil
  var observations: [Observation]? = nil
  var modeID: String? = nil
}
struct Tokenizer: Decodable {
  let vocab: [String: Int32]
  let scores: [String: Int]
  let tokens: [String]
  static let pattern = try! NSRegularExpression(
    pattern: #"'s|'t|'re|'ve|'m|'ll|'d| ?[A-Za-z]+| ?[0-9]+| ?[^\sA-Za-z0-9]+|\s+(?!\S)|\s+"#)
  func pieces(_ word: String) -> [String] {
    var a = word.map(String.init)
    while a.count > 1 {
      var best = -1
      var score = -1
      for i in 0..<(a.count - 1) {
        if let s = scores[a[i] + "\u{0}" + a[i + 1]], s > score {
          best = i
          score = s
        }
      }
      if best < 0 { break }
      a[best] += a.remove(at: best + 1)
    }
    return a
  }
  func encode(_ text: String) throws -> [Int32] {
    guard text.utf8.allSatisfy({ $0 >= 32 && $0 < 127 }) else {
      throw SolError("Use printable English text.")
    }
    let raw = text as NSString
    var ids = [Int32]()
    for match in Self.pattern.matches(in: text, range: NSRange(location: 0, length: raw.length)) {
      guard match.range.length <= 256 else { throw SolError("Shorten the long word or URL.") }
      for part in pieces(raw.substring(with: match.range)) {
        if let id = vocab[part], !part.contains(where: { $0.isNumber }) {
          ids.append(id)
        } else {
          ids += part.utf8.map { $0 == 32 ? 220 : Int32($0) - 33 }
        }
      }
    }
    return ids
  }
  func decode(_ id: Int32) -> String {
    if (15...24).contains(id) { return String(id - 15) }
    if id == 198 { return "\n" }
    return tokens[Int(id)]
  }
}
func clean(_ text: String) -> String {
  var s = text
  for (a, b) in [
    ("’", "'"), ("‘", "'"), ("“", "\""), ("”", "\""), ("–", "-"), ("—", "-"), ("…", "..."),
  ] {
    s = s.replacingOccurrences(of: a, with: b)
  }
  return s.decomposedStringWithCompatibilityMapping.filter { $0.isASCII || $0.isWhitespace }
    .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}
struct Input {
  let text: String
  let ids: [Int32]
  let shortened: Bool
  var action: String = "chat", protectEvidence: Bool = false
  var decodedCall: String?
  var citations: String?
}
actor Engine {
  let pointer: OpaquePointer
  let tok: Tokenizer
  let functionWeights: [Float]
  var index: Index?
  var guideIndex: Index?
  init(folder: URL) throws {
    let data = try Data(contentsOf: folder.appendingPathComponent("functions.bin"))
    guard data.count == 3072 * 768 * 4 else { throw SolError("Invalid function checkpoint.") }
    var weights = [Float](repeating: 0, count: 3072 * 768)
    _ = weights.withUnsafeMutableBytes { data.copyBytes(to: $0) }
    functionWeights = weights
    tok = try JSONDecoder().decode(
      Tokenizer.self, from: Data(contentsOf: folder.appendingPathComponent("tokenizer.json")))
    guard tok.tokens.count == 50257,
      let p = sol_open(folder.appendingPathComponent("model.bin").path)
    else { throw SolError("Missing or invalid local model. Rebuild the resources.") }
    pointer = p
  }
  deinit { sol_close(pointer) }

  func prepare(
    _ query: String, history: [Turn], note: String?, draft: Bool, action: String = "chat", protectEvidence: Bool = false
  ) throws -> Input {
    let q = clean(query)
    guard !q.isEmpty, q.count <= 2048 else {
      throw SolError("Enter a shorter message with supported characters.")
    }
    let current =
      draft ? (note == nil ? q : "Question: " + q + " Answer:") : "User: " + q + " Assistant:"
    let function = action == "chat" || draft ? "" : "Function: " + action + " "
    let room = 336 - (try tok.encode(function + current).count)
    guard room >= 0 else { throw SolError("Shorten your message to fit 336 input tokens.") }
    var cut = false
    let turns =
      draft
      ? []
      : history.filter {
        !$0.draft && ["End of text", "Role boundary", "Token limit"].contains($0.reason)
      }
    func serialize(_ t: Turn) -> String {
      "User: " + clean(t.question) + " Assistant: " + clean(t.answer) + " "
    }
    let reserve = protectEvidence ? 0 : try turns.last.map { min(room / 2, try tok.encode(serialize($0)).count) } ?? 0
    var prefix = function
    if let note {
      var words = clean(note).split(separator: " ")
      while !words.isEmpty {
        prefix = function + "Source: " + words.joined(separator: " ") + " "
        if try tok.encode(prefix + current).count <= 336 - reserve { break }
        words.removeLast()
        cut = true
      }
      guard !words.isEmpty else { throw SolError("Detach the excerpt or shorten your message.") }
    }
    var result = current
    for t in turns.reversed() {
      let candidate = serialize(t) + result
      if try tok.encode(prefix + candidate).count > 336 {
        cut = true
        break
      }
      result = candidate
    }
    return Input(
      text: prefix + result, ids: try tok.encode(prefix + result), shortened: cut,
      action: draft ? "draft" : action)
  }

  func next(_ ids: [Int32], offset: Int = 0, tuned: Bool = false) throws -> Int32 {
    let id = sol_step(pointer, ids, Int32(ids.count), Int32(offset), tuned ? 1 : 0)
    guard id >= 0 else { throw SolError("Invalid context or model output.") }
    return id
  }
  func diagnostic(_ text: String) throws -> String {
    let ids = try tok.encode(clean(text))
    guard !ids.isEmpty, ids.count <= 336 else { throw SolError("Enter 1–336 tokens.") }
    let id = try next(ids)
    return "Token \(id)   ·   “\(tok.decode(id))”   ·   \(ids.count) input tokens"
  }
  func generate(_ input: Input, tuned: Bool, update: @Sendable (String) -> Void) throws -> (
    String, String
  ) {
    var text = ""
    var ids = input.ids
    var offset = 0
    var output = [Int32]()
    // The input and continuation share the C attention cache.
    guard !ids.isEmpty, ids.count <= 336 else { throw SolError("Invalid model input length.") }
    for _ in 0..<(Int(SOL_CONTEXT) - 336) {
      try Task.checkCancellation()
      let id = try next(ids, offset: offset, tuned: tuned)
      try Task.checkCancellation()
      offset += ids.count
      ids = [id]
      if id == 50256 { return (text, "End of text") }
      let piece = tok.decode(id)
      guard !piece.isEmpty else { return (text, "Unmapped token") }
      text += piece
      output.append(id)
      if let range = text.range(
        of: #"\s(?:User|Source|Question|Answer|Assistant|System):"#, options: .regularExpression)
      {
        return (String(text[..<range.lowerBound]), "Role boundary")
      }
      for n in 1..<(min(14, output.count / 3) + 1) {
        let tail = Array(output.suffix(n))
        if output.suffix(3 * n).elementsEqual(tail + tail + tail) {
          return (text, "Repeated phrase")
        }
      }
      update(text)
    }
    return (text, "Token limit")
  }
}
