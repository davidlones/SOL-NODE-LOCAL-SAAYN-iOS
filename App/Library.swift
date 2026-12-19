import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
  @EnvironmentObject var s: Store
  @State private var importing = false
  @State private var reset = false
  @State private var path = [Passage]()
  @FocusState private var focused: Bool
  var body: some View {
    NavigationStack(path: $path) {
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          Text("Sol library").bold()
          Spacer()
          Text("\(s.notes.count) files · \(s.count) entries").foregroundStyle(Color.sea)
        }.font(.footnote)
        HStack {
          Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
          TextField("Search passages", text: $s.query).submitLabel(.search).focused($focused)
            .onSubmit { find() }.onChange(of: s.query) { _, _ in s.hits = [] }
          Button("Find") { find() }.disabled(s.query.trimmingCharacters(in: .whitespaces).isEmpty)
        }.padding(12).background(Color.slate, in: RoundedRectangle(cornerRadius: 15))
        Picker("Search type", selection: $s.semantic) {
          Text("Hybrid").tag(false)
          Text("Semantic").tag(true)
        }.pickerStyle(.segmented).onChange(of: s.semantic) { _, _ in if !s.query.isEmpty { find() }
        }
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 14) {
            if s.hits.isEmpty {
              if s.imported.isEmpty {
                Text(
                  "Desktop Sol is included. Import Markdown or plain text to add local notes."
                ).font(.callout).foregroundStyle(.secondary)
              }
              if s.status == "No matches" {
                Text("No matches. Try another phrase.").foregroundStyle(Color.sun)
              }
              ForEach(s.notes, id: \.name) { note in
                NavigationLink {
                  ScrollView { Text(note.text).textSelection(.enabled).padding() }.navigationTitle(
                    note.name)
                } label: {
                  Label(note.name, systemImage: "doc.text").multilineTextAlignment(.leading)
                    .padding(.vertical, 5)
                }
              }
            } else {
              ForEach(s.hits) { hit in
                NavigationLink(value: hit) {
                  VStack(alignment: .leading, spacing: 8) {
                    Text(hit.file).font(.headline).foregroundStyle(Color.sun)
                    Text(hit.text.isEmpty ? "Title only" : hit.text).lineLimit(4).foregroundStyle(
                      .white)
                    Text("Lines \(hit.start)–\(hit.end)").font(.caption).foregroundStyle(Color.sea)
                  }.multilineTextAlignment(.leading).padding().frame(
                    maxWidth: .infinity, alignment: .leading
                  )
                  .background(Color.slate, in: RoundedRectangle(cornerRadius: 16))
                }
              }
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }.scrollDismissesKeyboard(.interactively)
        if s.working { ProgressView(s.status).font(.caption) }
      }.padding(.horizontal).background(Color.night).navigationTitle("Library")
        .disabled(s.working || s.engine == nil)
        .toolbar {
          Button("Import", systemImage: "square.and.arrow.down") { importing = true }.disabled(
            s.working || s.engine == nil)
          Menu {
            Button("Remove imported notes", role: .destructive) { reset = true }.disabled(
              s.imported.isEmpty)
          } label: {
            Image(systemName: "ellipsis.circle")
          }.disabled(s.working)
        }
        .navigationDestination(for: Passage.self) { hit in
          ScrollView {
            VStack(alignment: .leading, spacing: 18) {
              Text(hit.citation).font(.subheadline).foregroundStyle(Color.sea)
              Text(hit.text.isEmpty ? "No passage available." : hit.text).textSelection(.enabled)
                .lineSpacing(5)
              if let full = s.notes.first(where: { $0.name == hit.file }) {
                DisclosureGroup("Full note") { Text(full.text).textSelection(.enabled) }
              }
            }.padding()
          }.navigationTitle("Excerpt").safeAreaInset(edge: .bottom) {
            Button("Use in chat") {
              s.selected = hit
              s.message = s.query
              path.removeAll()
              s.tab = 0
            }.buttonStyle(.borderedProminent).disabled(hit.text.isEmpty || s.working).padding()
          }
        }
        .fileImporter(
          isPresented: $importing,
          allowedContentTypes: [.json, .plainText, UTType(filenameExtension: "md") ?? .text],
          allowsMultipleSelection: true
        ) { result in
          switch result {
          case .success(let urls): Task { await s.importFiles(urls) }
          case .failure(let error): s.problem = error.localizedDescription
          }
        }
        .confirmationDialog(
          "Remove the app’s imported notes and keep the bundled Sol library? Original files and chat snapshots are unchanged.",
          isPresented: $reset, titleVisibility: .visible
        ) {
          Button("Remove imported notes", role: .destructive) { Task { await s.resetNotes() } }
        }
    }
  }
  func find() {
    focused = false
    Task { await s.search() }
  }
}

struct Node: View {
  @EnvironmentObject var s: Store
  @State private var prompt = "Hello"
  @AppStorage("nodeLabel") private var nodeLabel = "Sol • iPhone"
  var body: some View {
    NavigationStack {
      List {
        Section("Local node") {
          TextField("Node label", text: $nodeLabel)
          LabeledContent(
            "Device", value: UIDevice.current.model + " · iOS " + UIDevice.current.systemVersion)
          LabeledContent("Connection", value: s.network)
          TimelineView(.periodic(from: .now, by: 10)) { _ in
            let charge = UIDevice.current.batteryLevel
            LabeledContent("Battery", value: charge < 0 ? "Unavailable" : "\(Int(charge*100))%")
            let free =
              try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())[
                .systemFreeSize] as? NSNumber
            LabeledContent(
              "Storage free",
              value: ByteCountFormatter.string(
                fromByteCount: free?.int64Value ?? 0, countStyle: .file))
          }
          LabeledContent(
            "Physical RAM",
            value: ByteCountFormatter.string(
              fromByteCount: Int64(ProcessInfo.processInfo.physicalMemory), countStyle: .memory))
        }
        Section("Original model · Next token") {
          TextField("Prompt", text: $prompt).textInputAutocapitalization(.never)
            .autocorrectionDisabled()
          Button("Run diagnostic") { Task { await s.runProbe(prompt) } }.disabled(
            s.working || s.engine == nil)
          if !s.diagnostic.isEmpty { Text(s.diagnostic).foregroundStyle(Color.sea) }
        }
        Section("Runtime") {
          let info = Bundle.main.infoDictionary
          let version = info?["CFBundleShortVersionString"] as? String ?? "?"
          let build = info?["CFBundleVersion"] as? String ?? "?"
          LabeledContent("Sol", value: version + " (build " + build + ")")
          LabeledContent("Model", value: "SAAYN GPT-2")
          LabeledContent("Context", value: "336 input + 176 output")
          Text(
            "Sol v6.1 combines dialogue-v61 with functions-v61 for local function selection. Original and Draft use the unmodified spreadsheet weights. All inference and search run on this device."
          ).font(.callout)
          Text(
            "No cloud chat, remote actions or automatic uploads. Saved chats and imported notes live in app storage."
          ).font(.footnote).foregroundStyle(.secondary)
        }
      }.navigationTitle("Node")
    }
  }
}
