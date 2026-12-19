import Foundation

enum Op: String, Codable, CaseIterable {
  case list = "android.capabilities"
  case status = "device.status"
  case battery = "device.battery"
  case storage = "device.storage"
  case network = "device.network"
  case model = "inference.status"
  case display = "device.display"
  case features = "device.features"
  case sensors = "sensors.list"
  case audio = "phone.audio.status"
  case loud = "phone.audio.near_max"
  case app = "apps.info"
  case last = "assistant.last_run"
  case permissions = "android.permissions"
  case location = "location.providers"
  case speech = "phone.speech.status"
}
enum Caller { case user, model, script, peer }
struct Access {
  var caller: Caller = .user
  var target = "local"
  var consent = true
  var allowed: Set<Op> = Set(Op.allCases)
  var visible: [Op] {
    Op.allCases.filter { op in
      guard target == "local", consent, allowed.contains(op) else { return false }
      switch caller {
      case .peer: return false
      case .script: return [.list, .battery, .storage, .network, .status].contains(op)
      case .model: return [.list, .status, .model].contains(op)
      case .user: return true
      }
    }
  }
}
enum ReadingStatus: String, Codable {
  case ok, absent, stale, unavailable, denied, timedOut, cancelled, unknown
}
enum Reading: Codable {
  case battery(Double, String)
  case bytes(Int64)
  case text(String)
  case failure(ReadingStatus)
  var unit: String {
    switch self {
    case .battery: return "fraction"
    case .bytes: return "bytes"
    default: return "text"
    }
  }
  var status: ReadingStatus {
    switch self {
    case .failure(let s): return s == .ok ? .unknown : s
    case .battery(let n, _): return (0...1).contains(n) ? .ok : .unavailable
    case .bytes(let n): return n >= 0 ? .ok : .unavailable
    case .text(let t): return t.isEmpty ? .absent : .ok
    }
  }
  var description: String {
    guard status == .ok else { return status.rawValue }
    switch self {
    case .battery(let n, let state): return "Battery \(Int((100*n).rounded()))% · \(state)"
    case .bytes(let n):
      return ByteCountFormatter.string(fromByteCount: n, countStyle: .file) + " free"
    case .text(let t): return t
    default: return status.rawValue
    }
  }
}
struct Sample {
  var value: Reading
  var source: String
  var time = Date()
  var simulated = false
}
protocol Provider: Sendable { func sample(_ op: Op) async -> Sample }
struct Observation: Codable {
  let version: Int, requestID: UUID, callID: UUID, operation: Op, target: String, provider: String,
    capturedAt: Date, status: ReadingStatus, value: Reading?, unit: String, freshness: Double,
    source: String, error: String?, simulated: Bool
  var line: String {
    "\(simulated ? "Simulation · ":"")\(value?.description ?? "\(operation.rawValue) · \(status.rawValue)")\n\(source) · \(capturedAt.formatted(date:.abbreviated,time:.standard))"
  }
}
enum Fact: String, CaseIterable {
  case search, history, imports, privacy, node, battery, storage, network
  var chapter: Int? {
    switch self {
    case .search: return 3
    case .history: return 5
    case .imports, .privacy: return 4
    case .node: return 6
    default: return nil
    }
  }
  var operation: Op? {
    switch self {
    case .battery: return .battery
    case .storage: return .storage
    case .network: return .network
    default: return nil
    }
  }
  var anchors: [String] {
    switch self {
    case .history: return ["Open the menu", "Open Saved"]
    case .imports: return ["In Library, tap Import"]
    case .privacy:
      return [
        "Inference and indexing", "File providers", "Imported notes and saved", "The app package",
      ]
    case .node: return ["Open Node"]
    case .search: return ["Hybrid combines", "Semantic compares"]
    default: return []
    }
  }
}
struct Span: Hashable {
  let sentence: String, ref: String
  static func chapter(_ index: Int) -> [Span] {
    let note = Guide.sections[index]
    return note.text.components(separatedBy: "\n").enumerated().flatMap { n, line -> [Span] in
      line.components(separatedBy: ". ").filter { !$0.isEmpty }.map {
        Span(
          sentence: $0.hasSuffix(".") || $0.hasSuffix("?") ? $0 : $0 + ".",
          ref: "\(note.name) L\(n+1)")
      }
    }
  }
  static func evidence(_ fact: Fact) -> [Span] {
    guard let index = fact.chapter else { return [] }
    let rows = chapter(index)
    return fact.anchors.compactMap { anchor in rows.first { $0.sentence.hasPrefix(anchor) } }
  }
  static func ranked(_ index: Int, _ query: String) -> [Span] {
    let focus = Intent.facts(query).filter { $0.chapter == index }.flatMap(evidence)
    let keys = Set(terms(query))
    let rows = chapter(index)
    let scores = rows.map { keys.intersection(terms($0.sentence)).count }
    var seen = Set<String>()
    return (focus + rows.indices.sorted { scores[$0] > scores[$1] }.map { rows[$0] }).filter {
      seen.insert($0.sentence).inserted
    }
  }
}
enum Intent {
  case read(Op)
  case answer([Fact])
  static func facts(_ input: String) -> [Fact] {
    let q = input.lowercased()
    let words = q.components(separatedBy: CharacterSet.alphanumerics.inverted).filter {
      !$0.isEmpty
    }
    func has(_ options: String) -> Bool {
      options.split(separator: " ").contains { words.contains(String($0)) }
    }
    var found = [(Int, Fact)]()
    func add(_ f: Fact, _ tokens: String) {
      if let i = words.firstIndex(where: { tokens.split(separator: " ").contains(Substring($0)) }) {
        found.append((i, f))
      }
    }
    if has("modes options compare") || (has("explain describe") && has("search hybrid semantic")) {
      add(.search, "search hybrid semantic")
    }
    if has("chat chats conversation conversations history snapshots") {
      add(.history, "history snapshots save saved keep previous")
    }
    if has("file files notes document documents imports importing") {
      add(.imports, "import importing imports load")
    }
    if has("files file import imports notes offline local") { add(.privacy, "privacy") }
    let guide =
      has("where displayed display locate") || q.contains("how can i") || q.contains("how do i")
    let live =
      has("remaining left now current currently much charging") || q.hasPrefix("what is my")
      || q.hasPrefix("what is the charge") || q.contains("what's my") || q.contains("how full")
      || q.contains("check my") || q.contains("read my")
    if has("battery charge network connectivity")
      || (has("storage") && !has("import imports files notes privacy"))
    {
      if guide { add(.node, "where displayed display how locate") }
      if live || (!guide && (words.count <= 2 || has("what show read report check"))) {
        add(.battery, "battery charge")
        add(.storage, "storage")
        add(.network, "network connectivity")
      }
    }
    return found.sorted { $0.0 < $1.0 }.map { $0.1 }
  }
  static func parse(_ input: String, automatic: Bool) throws -> Intent? {
    let q = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = q.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    let commands: [String: Op] = [
      "/battery": .battery, "/network": .network, "/storage": .storage, "/saayn": .model,
      "/status": .status, "/capabilities": .list,
    ]
    if let first = parts.first, let op = commands[first] {
      guard parts.count == 1 else { throw SolError("This read accepts no arguments.") }
      return .read(op)
    }
    if parts.first == "/android" {
      guard parts.count == 2, let op = Op(rawValue: parts[1]) else {
        throw SolError(
          "Use /android followed by one ID from /capabilities. No arguments or peer targets.")
      }
      return .read(op)
    }
    guard automatic, !q.hasPrefix("/"), !q.contains("cache_only"), q.count <= 500 else {
      return nil
    }
    let items = facts(q)
    return items.isEmpty ? nil : .answer(items)
  }
}
actor Coordinator {
  private var running = Set<UUID>()
  private var finished = [UUID]()
  func run(
    _ question: String, _ plan: Intent, provider: any Provider, access: Access = Access(),
    id: UUID = UUID(), deadline: Date = Date().addingTimeInterval(8)
  ) async throws -> Turn {
    guard access.consent, access.target == "local", access.caller != .peer else {
      throw SolError("Unauthorized target")
    }
    guard !finished.contains(id), running.insert(id).inserted else {
      throw SolError("Duplicate request")
    }
    defer {
      running.remove(id)
      finished = Array((finished + [id]).suffix(128))
    }
    var answers = [String]()
    var refs = [String]()
    var calls = [String]()
    var pending = [String]()
    var seen = Set<String>()
    var observations = [Observation]()
    var ops = [Op]()
    var facts = [Fact]()
    switch plan {
    case .read(let op): ops = [op]
    case .answer(let items): facts = items
    }
    var attempts = 0
    func check() throws {
      try Task.checkCancellation()
      guard Date() < deadline else { throw SolError("Request timed out") }
    }
    try check()
    for f in facts {
      if let op = f.operation {
        ops.append(op)
        continue
      }
      guard let c = f.chapter else { continue }
      let spans = Span.evidence(f)
      if spans.count != f.anchors.count { pending.append(f.rawValue) }
      let key = "guide(\(c))"
      if !calls.contains(key) {
        guard calls.count < 3 else {
          pending.append(f.rawValue)
          continue
        }
        calls.append(key)
      }
      for span in spans where seen.insert(span.sentence).inserted {
        answers.append(span.sentence)
        if !refs.contains(span.ref) { refs.append(span.ref) }
      }
    }
    for op in ops {
      guard access.visible.contains(op) else { throw SolError("Denied for this caller or target") }
      guard !calls.contains(op.rawValue), calls.count + attempts < 3 else {
        pending.append(op.rawValue)
        continue
      }
      calls.append(op.rawValue)
      var sample =
        op == .list
        ? Sample(
          value: .text(access.visible.map(\.rawValue).joined(separator: "\n")),
          source: "Local registry") : await provider.sample(op)
      try check()
      if sample.value.status == .unavailable && calls.count + attempts < 3 {
        attempts += 1
        sample = await provider.sample(op)
        try check()
      }
      let age = Date().timeIntervalSince(sample.time)
      let status: ReadingStatus
      switch (op, sample.value) {
      case (_, .failure), (.battery, .battery), (.storage, .bytes):
        status = age > 30 || age < -1 ? .stale : sample.value.status
      case (.battery, _), (.storage, _), (_, .battery), (_, .bytes): status = .unknown
      default: status = age > 30 || age < -1 ? .stale : sample.value.status
      }
      let obs = Observation(
        version: 1, requestID: id, callID: UUID(), operation: op, target: access.target,
        provider: String(describing: type(of: provider)), capturedAt: sample.time, status: status,
        value: status == .ok ? sample.value : nil, unit: sample.value.unit, freshness: age,
        source: sample.source, error: status == .ok ? nil : status.rawValue,
        simulated: sample.simulated)
      observations.append(obs)
      answers.append(obs.line)
      if status != .ok { pending.append(op.rawValue) }
    }
    let completed = facts.map(\.rawValue).filter {
      !pending.contains($0) && !pending.contains("device." + $0)
    }
    let requested = facts.isEmpty ? ops.map(\.rawValue) : facts.map(\.rawValue)
    let satisfied = facts.isEmpty ? requested.filter { !pending.contains($0) } : completed
    let trace =
      "Local controller · \(id) · \(access.target)\nRequested \(requested.joined(separator:", "))\nCompleted \(satisfied.joined(separator:", "))\nAccepted \(calls.joined(separator:" → ")) · retries \(attempts)\nUnsupported \(pending.isEmpty ? "none":pending.joined(separator:", "))"
    let details =
      trace
      + observations.map {
        "\n" + $0.operation.rawValue + " · " + $0.callID.uuidString + " · " + $0.status.rawValue
      }.joined()
    return Turn(
      id: id, question: question, answer: answers.joined(separator: "\n\n"),
      source: refs.isEmpty ? nil : refs.joined(separator: " · "), prompt: "",
      reason: pending.isEmpty ? "Local evidence" : "Incomplete evidence", tuned: false,
      draft: false, action: details, observations: observations)
  }
}
