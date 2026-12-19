import Foundation

// Generate training inputs using the shipping tokenizer, passages and prompt builder.
// Only authored guide chapters and synthetic facts enter this file.
@main struct Examples {
  static func main() async throws {
    let engine = try Engine(folder: URL(fileURLWithPath: "Resources"))
    let groups: [(Int, String, [String])] = [
      (
        0, " I can search your notes, answer questions and help you draft text.",
        [
          "What can you do?", "Show me the full README", "What can Sol do?",
          "Give me an overview of Sol",
        ]
      ),
      (
        1, " Turn on Cache only to read a saved guide answer without generation.",
        [
          "What does cache only mean?", "How do I get a cached reply?",
          "How can I skip generation?", "How do I read a saved guide answer?",
        ]
      ),
      (
        2, " Draft continues your text with the original model without chat history.",
        [
          "What does Draft do?", "How does Draft work?", "What is draft mode?",
          "Does Draft remember previous turns?",
        ]
      ),
      (
        3, " Hybrid uses keywords and meaning. Semantic uses meaning alone.",
        [
          "How does hybrid search work?", "What is semantic search?",
          "How do the two search modes differ?", "Compare hybrid and semantic search.",
        ]
      ),
      (
        4, " Open Library, tap Import and choose your files.",
        [
          "How do I import notes?", "How can I add text files?", "Where do I import Markdown?",
          "How do I bring in documents?",
        ]
      ),
      (
        5, " Open the Chat menu and choose Save conversation.",
        [
          "How do I save chats?", "How do I save a conversation?", "Where is the save button?",
          "How can I keep our chat?",
        ]
      ),
      (
        6, " Open Node and run the Hello diagnostic. Expect token 11, a comma.",
        [
          "How do I test the model?", "How do I run the diagnostic?",
          "How can I check the local model?", "What does the Hello test predict?",
        ]
      ),
    ]
    var train = [[String]]()
    var valid = [[String]]()
    for (chapter, answer, questions) in groups {
      let first = Guide.sections[chapter].text.split(whereSeparator: { $0.isWhitespace }).prefix(90)
        .joined(separator: " ")
      for (i, q) in questions.enumerated() {
        let prefixes =
          i == 0 ? ["/readme(cache_only=false) ", "", "/readme "] : [i == 1 ? "/readme " : ""]
        for prefix in prefixes {
          let text = try await engine.prepare(
            prefix + q, history: [], note: first, draft: false, action: "readme"
          ).text
          if i == 3 { valid.append([text, answer]) } else { train.append([text, answer]) }
        }
      }
    }
    for prefix in ["/readme", "/readme()", "/readme(cache_only=false)"] {
      guard
        case .generate(let input, _) = try await engine.plan(
          Call(prefix), history: [], pinned: nil, draft: false, automatic: true)
      else { fatalError() }
      train.append([input.text, groups[0].1])
    }
    // Train on the actual excerpts selected by the shipping index.
    for (i, answer, questions) in groups {
      for q in questions.prefix(3) {
        for prefix in ["/readme ", "/readme(cache_only=false) ", ""] {
          let request = try Call(prefix + q)
          guard case .generate(let input, let source) = try await engine.plan(
            request, history: [], pinned: nil, draft: false, automatic: true),
            source?.file == Guide.sections[i].name else { continue }
          train.append([input.text, answer])
        }
      }
    }
    for q in ["Explain importing notes and saving chats", "How can I import notes and save chats?", "Tell me about importing notes and saved conversations"] {
      guard case .generate(let input, _) = try await engine.plan(
        Call(q), history: [], pinned: nil, draft: false, automatic: true),
        input.citations?.contains("Importing") == true,
        input.citations?.contains("Saving") == true else { continue }
      train.append([input.text, " To import notes, open Library and tap Import. To save our chat, open the Chat menu and choose Save conversation."])
    }
    for action in ["hybrid", "semantic", "pinned"] {
      for q in [
        "What memory systems does Sol use?",
        "/ask(search=hybrid, cache_only=false) What memory systems does Sol use?",
      ] {
        let text = try await engine.prepare(
          q, history: [], note: "The design lists episodic, semantic and procedural memory.",
          draft: false, action: action
        ).text
        train.append([text, " The design lists episodic, semantic and procedural memory."])
      }
    }
    try JSONEncoder().encode([train, valid]).write(
      to: URL(fileURLWithPath: "Build/dialogue-data.json"))
  }
}
