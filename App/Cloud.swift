import SwiftUI

private final class Direct: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}
@MainActor final class CloudJob: ObservableObject {
  @Published var body = CloudBody(
    message: "", session: UUID().uuidString, profile: "text_fast", persist: false)
  @Published var review: Review?
  @Published var result = ""
  @Published var status = "No data sent"
  var work: Task<Void, Never>?
  var busy: Bool { review?.phase == .active }
  func cancel() {
    work?.cancel()
    review?.end(.cancelled)
    status = "Cancelled · partial replies may be incomplete"
  }
  func prepare() {
    do {
      review = Review(data: try body.encoded())
      status = "Ready for review"
      result = ""
    } catch {
      review = nil
      status = error.localizedDescription
    }
  }
  func send(_ store: Store) {
    guard work == nil, store.cloudRecord?.phase != .sending,
      let data = try? review?.authorize(body.encoded())
    else { return }
    var job = JobRecord()
    do { try store.record(job) } catch {
      review?.end(.failed)
      status = error.localizedDescription
      return
    }
    status = "Checking service"
    let submitted = body
    work = Task {
      defer {
        job.phase = Task.isCancelled ? .cancelled : review?.phase == .complete ? .complete : .failed
        do { try store.record(job) } catch { store.problem = error.localizedDescription }
        work = nil
      }
      let config = URLSessionConfiguration.ephemeral
      config.httpShouldSetCookies = false
      config.urlCredentialStorage = nil
      config.urlCache = nil
      config.timeoutIntervalForRequest = 25
      config.timeoutIntervalForResource = 90
      let client = URLSession(configuration: config, delegate: Direct(), delegateQueue: nil)
      defer { client.invalidateAndCancel() }
      do {
        let url = URL(string: "https://sol.system42.one/api/chat")!
        let (healthBytes, response) = try await client.bytes(
          from: url.appendingPathComponent("health"))
        var health = Data()
        for try await byte in healthBytes {
          guard health.count < 65536 else { throw SolError("Oversized health response") }
          health.append(byte)
        }
        guard (response as? HTTPURLResponse)?.statusCode == 200, health.count < 65536,
          let info = try JSONSerialization.jsonObject(with: health) as? [String: Any],
          info["ok"] as? Bool == true
        else { throw SolError("Could not verify service. Message withheld.") }
        try Task.checkCancellation()
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = data
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        let (bytes, r) = try await client.bytes(for: req)
        guard (r as? HTTPURLResponse)?.statusCode == 200, r.mimeType == "text/event-stream" else {
          throw SolError("Expected a chat stream")
        }
        var reader = StreamReader()
        for try await b in bytes {
          try Task.checkCancellation()
          try reader.feed(b)
          if b == 10 {
            status = reader.state
            result = reader.answer
          }
          if reader.done { break }
        }
        try reader.finish()
        try Task.checkCancellation()
        review?.end(.complete)
        store.turns.append(
          Turn(
            question: submitted.message, answer: result, source: "SOL-37 · \(submitted.profile)",
            prompt: "", reason: "Reviewed cloud response", tuned: false, draft: false,
            action: "Public chat · session \(submitted.session) · persistence \(submitted.persist)")
        )
      } catch {
        if !Task.isCancelled {
          review?.end(.failed)
          status = "Incomplete · " + error.localizedDescription
        }
      }
    }
  }
}
struct CloudPanel: View {
  @EnvironmentObject var s: Store
  @StateObject var job = CloudJob()
  var body: some View {
    Form {
      Section("External · sol.system42.one") {
        Text(
          "Only the JSON shown below goes to chat. Server retention may apply. No device actions.")
        TextField("Question", text: $job.body.message, axis: .vertical).lineLimit(3...12)
        Picker("Profile", selection: $job.body.profile) {
          Text("Fast").tag("text_fast")
          Text("Reasoning").tag("reasoning")
        }
        Toggle("Ask server to persist", isOn: $job.body.persist)
        Button("New server session") { job.body.session = UUID().uuidString }
        if let last = s.turns.last {
          Button("Append last exchange") {
            job.body.message += "\nUser: " + last.question + "\nAssistant: " + last.answer
          }
          if let obs = last.observations?.filter({ $0.status == .ok && !$0.simulated }),
            !obs.isEmpty
          {
            Button("Append last successful readings") {
              job.body.message += "\n" + obs.map(\.line).joined(separator: "\n")
            }
          }
        }
        Button("Preview exact JSON") { job.prepare() }
      }.disabled(job.busy)
      if let preview = job.review, preview.phase == .preview {
        Text(verbatim: String(decoding: preview.data, as: UTF8.self)).font(.caption.monospaced())
        Button("Verify endpoint and send once") { job.send(s) }.disabled(
          preview.data != (try? job.body.encoded()) || s.working)
      }
      if job.busy || job.review?.phase == .preview {
        Button("Cancel", role: .destructive) { job.cancel() }
      }
      if let last = s.cloudRecord {
        Text(
          "Last submission · " + last.phase.rawValue + " · " + last.date.formatted()
            + ". No automatic retry."
        ).font(.caption)
      }
      Text(job.status)
      Text(verbatim: job.result).textSelection(.enabled)
    }.navigationTitle("Cloud reasoning").onAppear { job.body.message = s.message }.onDisappear {
      if job.busy { job.cancel() }
    }
  }
}
