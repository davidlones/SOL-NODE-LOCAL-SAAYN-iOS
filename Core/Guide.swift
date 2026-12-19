import Foundation

enum Guide {
  static let sections: [Note] = [
    Note(
      name: "Sol README · Getting started",
      text: """
        Here’s how I can help on your iPhone.

        Ask me a question in Chat, explore the documents in Library or check your device in Node. Try the memory question on the start screen. A starter fills the message box. Edit the question or its settings, then tap the arrow to send. Tap the square to stop a running generation. The current inference step may finish first.

        I can look up a passage before I answer. Look below the answer for the file and line range. Open Reply details to see the exact excerpt and recent dialogue the model received. A citation tells you where the input came from. Check the actual passage before relying on a claim.

        You can read this entire guide offline. Open the book in Chat and send the prepared call. Scroll through the reply or select text to copy it. The book is available even after the starter cards disappear.
        """),
    Note(
      name: "Sol README · Function calls and cache only",
      text: """
        You can tell me exactly how to answer.

        With the default model and Auto search on, ask me directly. I use a separate fine-tuned projection to write a search call or request up to two guide sections. For example, ask about importing notes and saving chats. You can also type /readme(section=imports) yourself. Sections are overview, calls, models, search, imports, history and node. Only an explicit cache_only=true call returns a saved reply. I can misread a request. To choose yourself, type a call at the beginning of a message. Leave the question outside the parentheses. The Cache only switch edits the same text that you can type. Each setting applies to one message. Nothing runs until you press Send.

        /readme(cache_only=true)
        Returns this complete guide, including every section, as a single saved-text reply.

        /readme(cache_only=true) Explain function calls
        Finds a matching section and returns the full text. The cache contains authored guide answers. It does not mine your saved chats or turn private notes into canned replies. If I can’t find a match, I’ll tell you. I won’t generate a substitute.

        /readme() What does cache only mean?
        I’ll find a guide passage and use it to write a reply. Omitting cache_only is equivalent to false. With Cache only off, I show the generated reply even if it is incomplete. Open Reply details to check which path I took. You can also use /readme alone for a generated overview.

        /ask(search=hybrid, cache_only=false) Explain the search parameter
        Searches the local library. Replace hybrid with semantic for meaning alone, or off to skip automatic retrieval. A pinned passage takes precedence in Ask. Readme always uses the guide. Cache-only always restricts results to the guide. Calls are local shortcuts and cannot execute code.
        """),
    Note(
      name: "Sol README · Models and drafts",
      text: """
        I have three modes. Here’s how I’d choose between them.

        The tuned model is the default for conversation. It uses the spreadsheet-derived GPT-2 weights with a trained replacement for the final transformer block’s feed-forward output projection. Original uses the unchanged weights. Both use the same token embeddings for retrieval. Switch modes at the top of Chat without clearing the conversation. The previous version uses build 9 routing and guide excerpts. Both tuned modes share the same weights.

        Draft continues your text with the original model. Use a sentence fragment and see how it continues. Prior turns are excluded. You can attach a passage manually to draft against a source. An explicit Readme request can also supply a guide passage.

        Generation uses at most 336 input tokens and 176 new tokens. Tokens are pieces of text. Long excerpts can be shortened and older turns dropped. Input works best in printable English. End of text, a new speaker, repeated phrases, an unmapped token or the length limit can end a reply. A complete cached chapter bypasses this generation budget.
        """),
    Note(
      name: "Sol README · Library and hybrid search",
      text: """
        I can search by meaning alone or combine meaning with keywords.

        Open Library, enter a phrase and tap Find. Hybrid combines keyword matching, title clues and similarity between vectors made from spreadsheet token embeddings. Use it when you know a document name or an exact term. Semantic compares vectors alone. Try wireless transmissions to look for related vocabulary such as radio. Similar words can still lead to unrelated passages.

        Results show a file name and line numbers. Open one to read the passage, expand the full note or choose Use in chat. That pins the excerpt until you detach it or reset the conversation. A title-only hit has no passage to attach. The results list shows up to twelve nonoverlapping matches.

        Ordinary chat can choose a passage automatically. Greetings and name recall usually skip lookup. For help about the app, use Readme to restrict the search to these chapters. The guide is also indexed in Library alongside your Sol files.
        """),
    Note(
      name: "Sol README · Importing notes and privacy",
      text: """
        Here’s how to import notes from Files so I can search them.

        In Library, tap Import and select UTF-8 Markdown, plain text or a Sol JSON export. The export is an array of objects with name and text fields. The bundled documents are a snapshot from build time. Editing a file on the Mac does not update this copy. Import changed files or rebuild to refresh the snapshot.

        The index accepts up to 500 notes, 5 MB of text, 12,000 passages and 65,000 distinct indexed terms, including bundled material. Try a smaller group if an import fails. Removing imports keeps the built-in library, original files and any excerpts already copied into saved conversations.

        Inference and indexing run locally. File providers may download a selected file. Imported notes and saved chats use protected application storage excluded from backup. The app package itself contains readable copies of the bundled notes. Keep it private and keep independent copies of important documents.
        """),
    Note(
      name: "Sol README · Saving chats and conversation history",
      text: """
        Here’s how to save chats and start a new conversation.

        Open the menu in Chat and choose Save conversation. Open Saved to read a snapshot. Swipe a snapshot to delete it. You can keep up to 30. Each includes the visible answers, citations, calls and any model inputs, which may contain private excerpts. Snapshots are read-only. Opening one does not put it back into the model.

        To test short-term recall, say Hello! My name is Alex. Then ask What is my name? Expand Reply details to check whether the introduction is still present. Only recent eligible turns fit in the prompt. Cached chapters are excluded from dialogue history so a long guide does not crowd out your question. Ask a Readme question to retrieve the relevant part again.

        New conversation clears unsaved turns and detaches the current excerpt. It does not erase Library or your snapshots. Sol saves your active chat on this phone. Save a snapshot before clearing Chat. To continue a copy, open Saved from an empty Chat and tap Resume. This is temporary prompt history, not ongoing weight training.
        """),
    Note(
      name: "Sol README · Node and troubleshooting",
      text: """
        You can check how I’m running on this phone.

        Open Node to change the node label and inspect connectivity, battery level, available storage and physical memory. The connection indicator describes the phone’s network status. Chat can run offline. Node does not give a remote operator control of the phone.

        In the next-token diagnostic, use Hello and run the check. The original weights should predict token 11, a comma. This checks one prediction independently of conversation tuning. It does not measure answer quality.

        If Chat asks for a source, try a more specific phrase, check the automatic search setting or pin a Library result. If you want the exact instructions in this guide, use Cache only. If a response stops abruptly, look at the stop reason, shorten the question or detach a long source. During startup, wait for indexing to finish. A new launch rebuilds the local index.\n\n        In Sol, try /battery, /storage, /network, /status, /saayn or /capabilities. Use /android device.battery to address a local read. Auto can combine guide text with live readings. Reply details distinguish controller answers from generated replies. Cloud reasoning requires a separate review. Sandbox saves code without running it. Open Node for Services, Camera and display, and Unified Clock.
        """),
  ]
  static let full =
    "I’m Sol. Let me show you around.\n\n"
    + sections.enumerated().map {
      "\($0.offset+1). " + $0.element.name.replacingOccurrences(of: "Sol README · ", with: "")
        + "\n\n" + $0.element.text
    }.joined(separator: "\n\n")
}
