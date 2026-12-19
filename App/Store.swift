import Network
import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor final class Store: ObservableObject, Provider {
  let coordinator = Coordinator()
  let services = Services()
  var networkTime: Date?
  var canSave = false
  @Published var cloudRecord: JobRecord?
  func record(_ entry: JobRecord) throws {
    try write(entry, "last-cloud-v1.json")
    cloudRecord = entry
  }
  @Published var tab = 0
  @Published var mode = Mode.tuned
  @Published var turns = [Turn]() {
    didSet {
      guard canSave else { return }
      do {
        try write(
          Active(version: 1, session: Saved(mode: mode.rawValue, turns: turns)), "active-v62.json")
      } catch { problem = error.localizedDescription }
    }
  }
  @Published var message = ""
  @Published var partial = ""
  @Published var pending = ""
  @Published var status = "Opening local model…"
  @Published var problem: String?
  @Published var working = false
  @Published var notes = [Note]()
  @Published var hits = [Passage]()
  @Published var query = ""
  @Published var semantic = false
  @Published var selected: Passage?
  @Published var count = 0
  @Published var history = [Saved]()
  @Published var diagnostic = ""
  @Published var liveInput = ""
  @Published var network = "Checking connection"
  @Published var engine: Engine?
  private var request: Task<Void, Never>?
  private var monitor = NWPathMonitor()
  private let directory = URL.applicationSupportDirectory.appendingPathComponent(
    "Sol", isDirectory: true)
  @Published var automatic = true
  @Published private(set) var imported = [Note]()
  private var bundled = [Note]()
  init() {
    UIDevice.current.isBatteryMonitoringEnabled = true
    monitor.pathUpdateHandler = { [weak self] path in
      let type =
        path.status != .satisfied
        ? "Offline"
        : path.usesInterfaceType(.wifi)
          ? "Wi-Fi" : path.usesInterfaceType(.cellular) ? "Cellular" : "Connected"
      Task { @MainActor in
        self?.network = type
        self?.networkTime = Date()
      }
    }
    monitor.start(queue: DispatchQueue(label: "sol.network.status"))
  }
  func start() async {
    guard engine == nil else { return }
    do {
      var dir = directory
      try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      var flags = URLResourceValues()
      flags.isExcludedFromBackup = true
      try dir.setResourceValues(flags)
      if var entry: JobRecord = try read("last-cloud-v1.json") {
        entry.reconcile()
        try record(entry)
      }
      history = try read("history.json") ?? []
      if let active: Active = try read("active-v62.json") {
        guard active.version == 1 else { throw SolError("Unsupported session version") }
        mode = Mode(rawValue: active.session.mode) ?? .tuned
        turns = active.session.turns
      }
      canSave = true
      guard let resources = Bundle.main.resourceURL else { throw SolError("Bundle unavailable") }
      guard
        FileManager.default.fileExists(atPath: resources.appendingPathComponent("model.bin").path)
      else {
        status = "Device tools only · /capabilities"
        return
      }
      let e = try await Task.detached { try Engine(folder: resources) }.value
      engine = e
      let saved: [Note]? = try read("notes.json")
      bundled = try bundledNotes(in: resources) + Guide.sections
      let extras = (saved ?? []).filter { !bundled.contains($0) }
      do { try await setNotes(extras, save: false) } catch {
        try await setNotes([], save: false)
        problem =
          "Loaded bundled notes only. Saved imports remain on disk. " + error.localizedDescription
      }
      if ProcessInfo.processInfo.arguments.contains("--sol-smoke") {
        working = true
        defer { working = false }
        status = "Checking on-device search…"
        let hits = await e.search("memory")
        guard
          case .generate(let prompt, let passage) = try await e.plan(
            Call("What memory systems does Sol use?"),
            history: [], pinned: nil, draft: false, automatic: true)
        else { throw SolError("Expected generation") }
        let (answer, _) = try await e.generate(prompt, tuned: true) { _ in }
        let complete = ["episodic", "semantic", "procedural"].allSatisfy(
          answer.lowercased().contains)
        let cached = try await e.plan(
          Call("/readme(cache_only=true)"), history: [], pinned: nil, draft: false, automatic: true)
        let guide = try await e.plan(
          Call("/readme How do I import notes?"), history: [], pinned: nil, draft: false,
          automatic: true)
        var full = false
        var context = false
        if case .cached(let body, _) = cached { full = body == Guide.full }
        if case .generate(let input, let hit) = guide {
          context = input.text.contains("Source:") && hit?.file.contains("Importing") == true
        }
        let direct = try await e.plan(
          Call("Please show the full README"), history: [], pinned: nil, draft: false,
          automatic: true)
        var routed = false
        if case .generate(let input, _) = direct {
          routed =
            input.action == "readme"
            && input.text.contains("User: Please show the full README Assistant:")
        }
        var importAnswer = false
        if case .generate(let input, _) = guide {
          let (response, _) = try await e.generate(input, tuned: true) { _ in }
          importAnswer =
            input.text.contains("User: /readme How do I import notes? Assistant:")
            && response.contains("Library") && response.contains("Import")
        }
        var overview = false
        var multiSentence = false
        if case .generate(let input, let source) = try await e.plan(
          Call("readme"), history: [], pinned: nil, draft: false, automatic: true)
        {
          let (text, stop) = try await e.generate(input, tuned: true) { _ in }
          overview =
            source?.file == Guide.sections.first?.name
            && input.text.hasSuffix("User: readme Assistant:") && text.contains("search")
            && stop == "End of text"
          multiSentence = text.components(separatedBy: ". ").count >= 2
        }
        var chained = false
        if case .generate(let input, _) = try await e.plan(
          Call("How can I import notes and save chats?"), history: [], pinned: nil, draft: false,
          automatic: true)
        {
          chained =
            input.decodedCall == "/readme(section=imports) /readme(section=history)"
            && input.citations?.contains("Importing") == true
            && input.citations?.contains("Saving") == true
        }
        // Record counts and checks only. Never export prompts or note content.
        try write(
          [
            "twoCalls": chained ? 1 : 0, "readmeOverview": overview ? 1 : 0,
            "multiSentence": multiSentence ? 1 : 0,
            "generatedImport": importAnswer ? 1 : 0, "directCall": routed ? 1 : 0,
            "fullGuide": full ? 1 : 0,
            "guideContext": context ? 1 : 0, "bundled": bundled.count,
            "entries": count, "memoryHits": hits.count,
            "attached": passage == nil ? 0 : 1, "threeTypes": complete ? 1 : 0,
          ], "smoke-unified-v62.json")
        status = "Ready"
      }
    } catch { fail(error) }
  }
  func read<T: Decodable>(_ file: String) throws -> T? {
    let u = directory.appendingPathComponent(file)
    guard FileManager.default.fileExists(atPath: u.path) else { return nil }
    return try JSONDecoder().decode(T.self, from: Data(contentsOf: u))
  }
  func write<T: Encodable>(_ value: T, _ file: String) throws {
    try JSONEncoder().encode(value).write(
      to: directory.appendingPathComponent(file), options: [.atomic, .completeFileProtection])
  }
  func fail(_ e: Error) {
    problem = e.localizedDescription
    status = "Could not finish"
    working = false
  }
  func setNotes(_ incoming: [Note], save: Bool = true) async throws {
    guard let e = engine else { throw SolError("Model unavailable") }
    working = true
    status = "Indexing notes…"
    let merged = combinedNotes(bundled, imports: incoming)
    let n = try await e.rebuild(merged)
    if save {
      do { try write(incoming, "notes.json") } catch {
        _ = try? await e.rebuild(notes)
        throw error
      }
    }
    imported = incoming
    notes = merged
    count = n
    hits = []
    selected = nil
    query = ""
    working = false
    status = "Ready"
  }
  func importFiles(_ files: [URL]) async {
    guard !working else { return }
    do {
      var incoming = imported
      var bytes = incoming.reduce(0) { $0 + $1.text.utf8.count }
      for file in files {
        let access = file.startAccessingSecurityScopedResource()
        defer { if access { file.stopAccessingSecurityScopedResource() } }
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= 12_000_000 else { throw SolError("File too large. Choose a smaller export.") }
        let data = try Data(contentsOf: file)
        let before = incoming.count
        if file.pathExtension.lowercased() == "json" {
          incoming += try JSONDecoder().decode([Note].self, from: data)
        } else if let text = String(data: data, encoding: .utf8) {
          incoming.append(Note(name: file.lastPathComponent, text: text))
        } else {
          throw SolError("Choose UTF-8 text or a Sol notes export.")
        }
        bytes += incoming.dropFirst(before).reduce(0) { $0 + $1.text.utf8.count }
        guard bytes <= 5_000_000, incoming.count <= 500 else {
          throw SolError("Choose up to 500 notes and 5 MB of text.")
        }
      }
      guard !incoming.isEmpty, incoming.allSatisfy({ !$0.name.isEmpty && $0.name.count < 512 })
      else { throw SolError("Invalid note names or empty import.") }
      try await setNotes(incoming)
    } catch { fail(error) }
  }
  func resetNotes() async {
    do { try await setNotes([]) } catch { fail(error) }
  }
  func search() async {
    guard let engine, !working else { return }
    working = true
    status = "Searching…"
    hits = await engine.search(String(query.prefix(512)), semantic: semantic)
    working = false
    status = hits.isEmpty ? "No matches" : "Ready"
  }
  func switchMode(_ next: Mode) {
    guard !working, next != mode else { return }
    mode = next
    liveInput = ""
    if canSave {
      do {
        try write(Active(version: 1, session: Saved(mode: mode.rawValue, turns: turns)), "active-v62.json")
      } catch { problem = error.localizedDescription }
    }
  }
  func reset(_ newMode: Mode) {
    guard !working else { return }
    mode = newMode
    turns = []
    selected = nil
    message = ""
    status = "Ready"
    liveInput = ""
  }
  func snapshot() {
    guard canSave, !turns.isEmpty else { return }
    let updated = Array(([Saved(mode: mode.rawValue, turns: turns)] + history).prefix(30))
    do {
      try write(updated, "history.json")
      history = updated
      status = "Saved on this iPhone"
    } catch { fail(error) }
  }
  func delete(_ offsets: IndexSet) {
    guard canSave else { return }
    var updated = history
    updated.remove(atOffsets: offsets)
    do {
      try write(updated, "history.json")
      history = updated
    } catch { fail(error) }
  }
  func runProbe(_ text: String) async {
    guard let engine, !working else { return }
    working = true
    status = "Checking original weights…"
    do {
      diagnostic = try await engine.diagnostic(text)
      working = false
      status = "Ready"
    } catch { fail(error) }
  }
  func stop() { request?.cancel() }
  func send() {
    guard !working else { return }
    let q = message
    if q == "/python" {
      tab = 3
      message = ""
      return
    }
    do {
      if let intent = try Intent.parse(q, automatic: automatic && mode == .tuned && selected == nil)
      {
        working = true
        message = ""
        pending = q
        partial = ""
        liveInput = ""
        status = "Reading locally…"
        request = Task {
          defer {
            working = false
            pending = ""
            request = nil
          }
          do {
            let reply = try await coordinator.run(q, intent, provider: self)
            try Task.checkCancellation()
            turns.append(reply)
            status = reply.reason
          } catch is CancellationError {
            message = q
            status = "Stopped"
          } catch {
            message = q
            fail(error)
          }
        }
        return
      }
    } catch {
      problem = error.localizedDescription
      return
    }
    guard let e = engine else {
      problem = "Model unavailable. Try /capabilities for local reads."
      return
    }
    guard !q.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    let call: Call
    do { call = try Call(q) } catch {
      problem = error.localizedDescription
      return
    }
    let pinned = selected
    let draft = mode == .draft
    let activeMode = mode
    let tuned = activeMode.usesProjection
    pending = q
    partial = ""
    working = true
    message = ""
    liveInput = ""
    status = "Preparing…"
    request = Task {
      defer {
        working = false
        pending = ""
        partial = ""
        request = nil
      }
      do {
        let plan = try await e.plan(
          call, history: turns, pinned: pinned, draft: draft, automatic: automatic, infer: tuned,
          legacyEvidence: activeMode == .legacy)
        try Task.checkCancellation()
        let p: Input
        let source: Passage?
        switch plan {
        case .generate(let input, let passage):
          p = input
          source = passage
        case .cached, .miss:
          let reply: String
          let citation: String?
          if case .cached(let answer, let name) = plan {
            reply = answer
            citation = name
          } else {
            reply =
              call.cache
              ? "I don’t have a saved answer for that yet. Try asking about search, conversations, imports or the local model, or turn off Cache only so I can write a reply."
              : "I couldn’t find that in my guide. Try asking about search, saving a chat or importing notes."
            citation = nil
          }
          turns.append(
            Turn(
              question: q, answer: reply, source: citation, prompt: "",
              reason: citation == nil
                ? (call.cache ? "Cache miss" : "No guide match") : "Cached reply", tuned: false,
              draft: draft,
              action: "cache only"))
          status = "Ready"
          return
        }
        try Task.checkCancellation()
        liveInput = p.text
        status =
          p.action + " · " + "\(p.ids.count) input tokens" + (p.shortened ? " · shortened" : "")

        let (raw, stopReason) = try await e.generate(p, tuned: tuned) { [weak self] text in

          Task { @MainActor in
            if self?.pending == q && self?.working == true { self?.partial = text }
          }
        }
        try Task.checkCancellation()
        let answer = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !answer.isEmpty {
          turns.append(
            Turn(
              question: q, answer: answer, source: p.citations ?? source?.citation, prompt: p.text,
              reason: stopReason,
              tuned: tuned, draft: draft, action: p.decodedCall ?? p.action, modeID: activeMode.rawValue))
        } else {
          message = q
        }
        status = stopReason
      } catch is CancellationError {
        message = q
        status = "Stopped"
      } catch {
        message = q
        fail(error)
      }
    }
  }
}
