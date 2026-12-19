import Foundation

struct Call {
  static let starters = [
    ("Read the full guide", "/readme(cache_only=true)"),
    (
      "Search the Sol library",
      "/ask(search=hybrid, cache_only=false) What memory systems does Sol use?"
    ),
    ("Read a cached chapter", "/readme(cache_only=true) How do I import notes?"),
    ("Ask about the app", "/readme(cache_only=false) How do I save chats?"),
    ("Try conversation history", "/ask(search=off, cache_only=false) Hello! My name is Alex."),
  ]
  let raw: String
  var explicit = false
  var guide = false
  private(set) var cache = false
  var search: String?
  static let names = ["overview", "calls", "models", "search", "imports", "history", "node"]
  var sections: [Int] = []

  // Validate the entire generated sequence before changing any settings.
  mutating func applyPrediction(_ text: String) -> Bool {
    guard !explicit else { return false }
    for mode in ["off", "hybrid", "semantic"] where text == "/ask(search=" + mode + ")" {
      search = mode
      return true
    }
    if text == "/readme()" {
      guide = true
      return true
    }
    let commands = text.components(separatedBy: " ")
    guard (1...2).contains(commands.count) else { return false }
    let ids = commands.compactMap { command in
      Self.names.firstIndex { command == "/readme(section=" + $0 + ")" }
    }
    guard Set(ids).count == commands.count else { return false }
    guide = true
    sections = ids
    return true
  }
  var question: String
  static let invalid = SolError(
    "Use /readme(cache_only=true) or /ask(search=hybrid, cache_only=false) followed by your question."
  )
  init(_ raw: String) throws {
    self.raw = raw
    let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard input.count <= 4096 else { throw SolError("Shorten your request.") }
    question = input
    guard input.hasPrefix("/") else { return }
    explicit = true
    let name = input.prefix { !$0.isWhitespace && $0 != "(" }
    guard ["/ask", "/readme"].contains(name.lowercased()) else { throw Self.invalid }
    guide = name.lowercased() == "/readme"
    var tail = input.dropFirst(name.count).trimmingCharacters(in: .whitespacesAndNewlines)
    if tail.hasPrefix("(") {
      guard let end = tail.firstIndex(of: ")") else { throw Self.invalid }
      let args = tail[tail.index(after: tail.startIndex)..<end].trimmingCharacters(in: .whitespaces)
      var keys = Set<String>()
      if !args.isEmpty {
        for arg in args.split(separator: ",", omittingEmptySubsequences: false) {
          let pair = arg.split(separator: "=", omittingEmptySubsequences: false).map {
            $0.trimmingCharacters(in: .whitespaces).lowercased()
          }
          guard pair.count == 2, keys.insert(pair[0]).inserted else { throw Self.invalid }
          switch pair[0] {
          case "cache_only":
            guard let value = Bool(pair[1]) else { throw Self.invalid }
            cache = value
          case "section":
            guard guide, let i = Self.names.firstIndex(of: pair[1]) else { throw Self.invalid }
            sections = [i]
          case "search":
            guard !guide, ["off", "hybrid", "semantic"].contains(pair[1]) else {
              throw Self.invalid
            }
            search = pair[1]
          default: throw Self.invalid
          }
        }
      }
      tail = tail[tail.index(after: end)...].trimmingCharacters(in: .whitespacesAndNewlines)
    }
    question = tail
  }
  func settingCache(_ enabled: Bool) -> String {
    let options =
      (sections.first.map { "section=" + Self.names[$0] + ", " } ?? "")
      + (search.map { "search=\($0), " } ?? "") + "cache_only=\(enabled)"
    return (guide ? "/readme" : "/ask") + "(\(options)) " + question
  }
}

enum ReplyPlan {
  case cached(String, String)
  case miss
  case generate(Input, Passage?)
}
extension Engine {
  func predict(_ text: String) throws -> String {
    var ids = try tok.encode("User: " + clean(text) + " Function:")
    guard ids.count <= 336 else { return "" }
    var result = ""
    var offset: Int32 = 0
    for _ in 0..<64 {
      try Task.checkCancellation()
      let id = sol_function(pointer, ids, Int32(ids.count), offset, functionWeights)
      guard id >= 0 else { throw SolError("Function decoding failed.") }
      if id == 50256 { return result.trimmingCharacters(in: .whitespaces) }
      result += tok.decode(id)
      offset += Int32(ids.count)
      ids = [id]
    }
    return ""  // Never dispatch a truncated sequence.
  }

  func plan(
    _ request: Call, history: [Turn], pinned: Passage?, draft: Bool, automatic: Bool,
    infer: Bool = true, legacyEvidence: Bool = false
  ) throws
    -> ReplyPlan
  {
    var call = request
    var trace: String?
    if infer && automatic && !call.explicit && !draft && pinned == nil {
      let decoded = try predict(call.question)
      if call.applyPrediction(decoded) {
        trace = decoded
      } else {
        trace = "Invalid call discarded · default search"
      }
    }
    let q = call.question
    if request.cache || call.guide {
      if q.isEmpty && request.cache && call.sections.isEmpty {
        return .cached(Guide.full, "Sol README")
      }
      if guideIndex == nil { guideIndex = try Index(Guide.sections, tok, pointer) }
      // README names the collection. Do not rank chapters on their shared title.
      // Keep the original request intact in the actual generation prompt.
      let topic = terms(q).filter {
        !["readme", "sol", "guide", "full", "entire", "complete"].contains($0)
      }
      let query = topic.joined(separator: " ")
      let selected = call.sections.compactMap { index in
        guideIndex?.rows.first { $0.file == Guide.sections[index].name }
      }
      guard selected.count == call.sections.count else { throw SolError("Missing guide section.") }
      let hit =
        selected.first
        ?? (q.isEmpty || (!call.cache && topic.isEmpty)
          ? guideIndex?.rows.first
          : guideIndex?.search(query, semantic: call.search == "semantic", automatic: true).first)
      if request.cache {
        guard let hit, let chapter = Guide.sections.first(where: { $0.name == hit.file }) else {
          return .miss
        }
        return .cached(chapter.text, chapter.name)
      }
      if legacyEvidence {
        let note = selected.count == 2
          ? selected.map { $0.text.split(whereSeparator: { $0.isWhitespace }).prefix(40).joined(separator: " ") }.joined(separator: " / ")
          : hit?.text
        var input = try prepare(call.raw, history: history, note: note, draft: draft, action: "readme")
        input.decodedCall = trace
        if selected.count == 2 { input.citations = selected.map(\.citation).joined(separator: " · ") }
        return .generate(input, hit)
      }
      var chosen = [Span]()
      if !call.sections.isEmpty, call.sections != [0] {
        let groups = call.sections.map { index -> [Span] in
          let ranked = Span.ranked(index, q)
          // The paired projection is sensitive to sentence order. Preserve nearby
          // authored context around the top hit for workflow instructions.
          if Set(call.sections) == [4, 5], !Intent.facts(q).contains(.privacy),
            let best = ranked.first
          {
            let rows = Span.chapter(index)
            let start = max(0, (rows.firstIndex(of: best) ?? 0) - 1)
            return Array(rows.dropFirst(start).prefix(5))
          }
          return ranked
        }
        var buckets = groups.map { _ in [Span]() }
        func join(_ lists: [[Span]]) -> String {
          lists.map { $0.map(\.sentence).joined(separator: " ") }.joined(separator: " / ")
        }
        for rank in 0..<6 {
          for i in groups.indices where rank < groups[i].count {
            var trial = buckets
            trial[i].append(groups[i][rank])
            if let test = try? prepare(
              call.raw, history: [], note: join(trial), draft: draft, action: "readme"),
              !test.shortened
            {
              buckets = trial
            }
          }
        }
        guard buckets.allSatisfy({ !$0.isEmpty }) else {
          throw SolError("Shorten the request to fit evidence from each chapter.")
        }
        chosen = buckets.flatMap { $0 }
        var input = try prepare(
          call.raw, history: history, note: join(buckets), draft: draft, action: "readme",
          protectEvidence: true)
        input.decodedCall = trace
        var seen = Set<String>()
        input.citations = chosen.map(\.ref).filter { seen.insert($0).inserted }.joined(
          separator: " · ")
        return .generate(input, hit)
      }
      var input = try prepare(
        call.raw, history: history, note: hit?.text, draft: draft, action: "readme")
      input.decodedCall = trace
      return .generate(input, hit)
    }
    guard !q.isEmpty else { throw SolError("Add a question after /ask.") }
    let (_, source) = try chatInput(
      q, history: history, pinned: pinned, draft: draft,
      automatic: call.search.map { $0 != "off" } ?? automatic, semantic: call.search == "semantic")
    let action = pinned != nil ? "pinned" : source != nil ? (call.search ?? "hybrid") : "chat"
    var input = try prepare(
      call.raw, history: history, note: source?.text, draft: draft, action: action)
    input.decodedCall = trace
    return .generate(input, source)
  }
}
