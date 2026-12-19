import Foundation

func check(_ ok: Bool, _ label: String) throws {
  if !ok { throw SolError("FAIL " + label) }
  print("PASS", label)
}

@main struct Host {
  static func main() async throws {
    setbuf(stdout, nil)
    let folder = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "Resources")
    let e = try Engine(folder: folder)
    try check(
      sol_open(folder.appendingPathComponent("tokenizer.json").path) == nil,
      "reject truncated weights")
    try check(try await e.diagnostic("Hello").hasPrefix("Token 11 "), "Hello → comma")
    try check(
      try await e.diagnostic("Mike is quick. He moves").hasPrefix("Token 2952 "), "Mike → quickly")
    let tokenizer = e.tok
    try check(try tokenizer.encode("42") == [19, 17], "digit fallback")
    let ids = try tokenizer.encode("Mike is quick. He moves")
    _ = try await e.next(Array(ids.dropLast()))
    try check(
      try await e.next([ids.last!], offset: ids.count - 1) == 2952,
      "cached step agrees with full input")
    do {
      _ = try await e.next([1], offset: ids.count, tuned: true)
      fatalError()
    } catch is SolError {}
    do {
      _ = try await e.next([50257])
      fatalError()
    } catch is SolError {}
    do {
      _ = try await e.prepare(
        String(repeating: " a", count: 400), history: [], note: nil, draft: false)
      fatalError()
    } catch is SolError {}
    print("PASS invalid cache, token and context rejected")
    let first = "Hello! My name is Alex."
    let p = try await e.prepare(first, history: [], note: nil, draft: false)
    let (a, r) = try await e.generate(p, tuned: true) { _ in }
    let t = Turn(
      question: first, answer: a, source: nil, prompt: p.text, reason: r, tuned: true, draft: false)
    let history = try JSONDecoder().decode([Turn].self, from: JSONEncoder().encode([t]))
    let q = "What is my name?"
    let follow = try await e.prepare(q, history: history, note: nil, draft: false)
    print("Greeting", a, r)
    try check(
      follow.text.contains(first) && follow.text.contains(a), "serialized conversation in follow-up"
    )
    let answer = try await e.generate(follow, tuned: true) { _ in }
    print("Follow-up", answer)
    try check(answer.0.contains("Alex"), "name recall example")
    let original = try await e.generate(follow, tuned: false) { _ in }
    print("Original comparison", original)
    try check(original.0 != answer.0, "projection switch changes generation")
    try check(
      try await e.prepare(q, history: [], note: nil, draft: false).text == "User: " + q
        + " Assistant:", "reset")
    try check(
      try await e.prepare(q, history: history, note: nil, draft: true).text == q,
      "independent draft")
    let long = try await e.prepare(
      q, history: [], note: String(repeating: "word ", count: 350), draft: false)
    try check(long.shortened && long.ids.count <= 336, "bounded source")
    let job = Task { try await e.generate(long, tuned: false) { _ in } }
    job.cancel()
    do {
      _ = try await job.value
      fatalError()
    } catch is CancellationError { print("PASS cancel") }
    let title = Note(name: "42.md", text: "")
    _ = try await e.rebuild([title, Note(name: "radio.md", text: "radio antenna")])
    do {
      _ = try await e.rebuild([title, title])
      fatalError()
    } catch is SolError {}
    try check(
      await e.search("42").first?.file == title.name, "duplicate rejection preserves title index")
    let notes = try bundledNotes(in: folder) + Guide.sections
    let other = Note(name: notes[0].name, text: "imported copy")
    try check(
      combinedNotes(notes, imports: [notes[0], other]).count == notes.count + 1,
      "merge and deduplicate")
    print(notes.count, "notes", try await e.rebuild(notes), "passages")
    try check((1...12).contains(await e.search("memory").count), "hybrid result count")
    let radio = await e.search("wireless transmissions", semantic: true)
    try check(radio.first?.file.contains("FM Radio") == true, "semantic radio retrieval")
    let question = "What memory systems does Sol use?"
    let hits = await e.search(question)
    try check(hits.first?.text.lowercased().contains("episodic") == true, "memory passage")
    let (input, found) = try await e.chatInput(
      question, history: [], pinned: nil, draft: false, automatic: true)
    try check(
      found == hits.first && input.text.hasPrefix("Source: "), "automatic hybrid attachment")
    for text in ["Hello! My name is Alex.", "What is my name?", "Hello"] {
      try check(
        try await e.chatInput(text, history: [], pinned: nil, draft: false, automatic: true).1
          == nil, "social chat bypass")
    }
    try check(
      try await e.chatInput(question, history: [], pinned: nil, draft: true, automatic: true).1
        == nil, "draft bypass")
    try check(
      try await e.chatInput(question, history: [], pinned: nil, draft: false, automatic: false).1
        == nil, "toggle off")
    try check(
      try await e.chatInput(
        question, history: [], pinned: radio.first, draft: false, automatic: true
      ).1 == radio.first, "pinned override")
    let ungrounded = try await e.prepare(question, history: [], note: nil, draft: false)
    print("Without retrieval", try await e.generate(ungrounded, tuned: true) { _ in })
    let result = try await e.generate(input, tuned: true) { _ in }
    print("Grounded", result)
    try check(
      ["episodic", "semantic", "procedural"].allSatisfy(result.0.lowercased().contains),
      "three memory types")
    try check(try await e.diagnostic("Hello").hasPrefix("Token 11 "), "original after tuned")
    func route(_ text: String) async throws -> ReplyPlan {
      try await e.plan(Call(text), history: [], pinned: nil, draft: false, automatic: true)
    }
    for starter in Call.starters { _ = try Call(starter.1) }
    for bad in [
      "/readme(cache_only=maybe)", "/ask(cache_only=true,cache_only=false) x", "/exec()",
      "/readme(cache_only=true",
    ] {
      do {
        _ = try Call(bad)
        fatalError()
      } catch is SolError {}
    }
    try check(
      try Call(Call("/readme(cache_only=true) hello").settingCache(false)).cache == false,
      "cache switch")
    guard case .cached(let body, _) = try await route(Call.starters[0].1) else { fatalError() }
    try check(body == Guide.full && body.count > 5000, "full untruncated readme")
    guard case .cached(let chapter, let name) = try await route(Call.starters[2].1) else {
      fatalError()
    }
    print("Chapter", name)
    try check(chapter.contains("UTF-8"), "cached import instructions")
    guard case .miss = try await route("/ask(cache_only=true) zxqvplm92173") else {
      fatalError("cache miss")
    }
    print("PASS miss without generation")
    for query in [
      "/readme How do I import notes?", "/readme(cache_only=false) How do I save chats?",
      "/readme()", "/readme What can you do?",
    ] {
      guard case .generate(let p, let hit) = try await route(query) else { fatalError() }
      let (raw, why) = try await e.generate(p, tuned: true) { _ in }
      let reply = (raw, why)
      let expected =
        query.contains("import")
        ? "Importing" : query.contains("save") ? "Saving" : "Getting started"
      print("Guide match", hit?.file ?? "none", reply)
      try check(
        p.text.hasPrefix("Function: readme Source: ")
          && p.text.hasSuffix("User: " + query + " Assistant:")
          && hit?.file.contains(expected) == true, "guide in generation")
      try check(
        !reply.0.lowercased().contains("select a source") && reply.0.count > 20 && why == "End of text",
        "readable guide response")
    }
    guard
      case .generate(_, let source) = try await route(
        "/ask(search=off) What memory systems does Sol use?")
    else { fatalError() }
    try check(source == nil, "explicit off")
    guard
      case .generate(_, let semantic) = try await route(
        "/ask(search=semantic) wireless transmissions")
    else { fatalError() }
    try check(semantic?.file.contains("FM Radio") == true, "explicit semantic")
    try check(
      await e.search("importing notes and privacy").contains { $0.file.contains("Sol README") },
      "guide visible in Library")
    for query in ["readme", "README", "/readme(cache_only=false)", "Please show the full README"] {
      guard case .generate(let input, let source) = try await route(query) else {
        fatalError("Unexpected cached overview")
      }
      try check(
        source?.file == Guide.sections.first?.name
          && input.text.hasSuffix("User: " + query + " Assistant:"),
        "overview source and unchanged request")
      let (answer, stop) = try await e.generate(input, tuned: true) { _ in }
      print("Overview", query, answer, stop)
      try check(
        answer.contains("search") && answer.contains(". ") && stop == "End of text",
        "multi-sentence generated overview")
    }
    guard case .generate(_, let specific) = try await route("/readme How do I save chats?") else {
      fatalError()
    }
    try check(specific?.file.contains("Saving chats") == true, "specific guide request")
    for bad in ["/readme(cache_only=true)", "/readme(section=node) /readme(section=node)",
                "/readme(section=node) /readme(", "/ask(search=off) /readme()", ""] {
      var call = try Call("Hello")
      try check(!call.applyPrediction(bad) && !call.cache && !call.guide && call.search == nil,
                "invalid sequence leaves settings unchanged")
    }
    guard case .generate(let pair, _) = try await route("How can I import notes and save chats?") else {
      fatalError("Expected two generated calls")
    }
    try check(pair.decodedCall == "/readme(section=imports) /readme(section=history)"
              && pair.citations?.contains("Saving") == true && pair.citations?.contains("Importing") == true
              && pair.text.contains(" / "), "two learned section calls")
    guard case .generate(let previous, _) = try await e.plan(
      Call("How can I import notes and save chats?"), history: [], pinned: nil,
      draft: false, automatic: true, legacyEvidence: true)
    else { fatalError("Expected legacy paired prompt") }
    try check(previous.decodedCall == pair.decodedCall && previous.text != pair.text
      && previous.text.contains(" / ") && previous.citations?.contains("lines") == true,
      "6.1 and 6.2 share routing weights but use distinct excerpts")
    let (both, reason) = try await e.generate(pair, tuned: true) { _ in }
    print("Double", both, reason)
    try check(both.contains("Library") && both.contains("Import") && both.contains("Save conversation") && !both.contains("Import conversation") && reason == "End of text", "two topics")
    if let data = try? Data(contentsOf: URL(fileURLWithPath: "Build/decoded.json")) {
      let rows = try JSONDecoder().decode([[String]].self, from: data)
      var match = 0
      for row in rows {
        let actual = try await e.predict(row[0])
        if actual == row[2] { match += 1 } else { print("Mismatch",row,actual) }
      }
      print("Python/native sequence parity", match, rows.count)
      try check(match == rows.count && rows.count >= 53, "Python and native function parity")
    }
    for request in [
      "Please show the full README", "Show only cached instructions for importing files",
      "/readme(cache_only=false) Show the whole guide", "/readme()",
      "/ask(cache_only=false) Give me a cached answer", "cache_only=true",
    ] {
      guard case .generate(let p, _) = try await route(request) else {
        fatalError("Cache without an explicit call")
      }
      try check(p.text.hasSuffix("User: " + request + " Assistant:"), "exact non-cache request")
    }
    guard case .generate = try await route("/ask(search=off) Please show the full README") else {
      fatalError()
    }
    print("PASS manual function override")
    guard
      case .generate(_, let help) = try await route("Can you explain how to save a conversation?")
    else { fatalError() }
    try check(help?.file.contains("Saving chats") == true, "natural guide question")
    for (door, object) in [("red", "door"), ("green", "door"), ("green", "flag"), ("pink", "door")]
    {
      let note = Passage(
        file: "Test", start: 1, end: 1, text: "The door is " + door + ". The flag is white.")
      let q = "What color is the " + object + "?"
      guard
        case .generate(let input, _) = try await e.plan(
          Call(q), history: [], pinned: note, draft: false, automatic: true)
      else { fatalError() }
      let response = try await e.generate(input, tuned: true) { _ in }
      print("Controlled", door, object, response)
    }
    for q in ["Hello! My name is Alex.", "What is my name?", "What memory systems does Sol use?"] {
      try check(try await e.predict(q).hasPrefix("/ask("), "natural chat route")
    }
  }
}
