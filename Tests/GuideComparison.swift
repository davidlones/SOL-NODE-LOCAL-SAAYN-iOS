import Foundation

// Run with bash Tools/compare.sh. Report raw generations with two context lengths.
@main struct GuideComparison {
  static func main() async throws {
    let engine = try Engine(folder: URL(fileURLWithPath: "Resources"))
    for question in ["How do I import notes?", "How do I save chats?", "What can you do?"] {
      guard
        case .generate(let input, let hit) = try await engine.plan(
          Call("/readme " + question), history: [], pinned: nil, draft: false, automatic: true
        ), let hit
      else { throw SolError("Missing guide passage") }
      print(question, hit.file)
      let short = try await engine.prepare(
        question, history: [],
        note: String(hit.text.split(separator: " ").prefix(35).joined(separator: " ")), draft: false
      )
      for p in [input, short] {
        for tuned in [false, true] {
          let (text, stop) = try await engine.generate(p, tuned: tuned) { _ in }
          print(tuned ? "v5" : "base", p.ids.count, stop, String(text.prefix(145)))
        }
      }
    }
  }
}
