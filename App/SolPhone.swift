import SwiftUI
import UniformTypeIdentifiers

extension Color {
  static let sun = Color(red: 1, green: 0.72, blue: 0.41)
  static let sea = Color(red: 0.42, green: 0.85, blue: 0.76)
  static let night = Color(red: 0.048, green: 0.078, blue: 0.12)
  static let slate = Color(red: 0.089, green: 0.137, blue: 0.193)
}
@main struct SolPhone: App {
  @StateObject private var store = Store()
  var body: some Scene {
    WindowGroup {
      TabView(selection: $store.tab) {
        Conversation().tabItem { Label("Chat", systemImage: "bubble.left.and.bubble.right") }.tag(0)
        LibraryView().tabItem { Label("Library", systemImage: "books.vertical") }.tag(1)
        LabEditor().tabItem {
          Label("Sandbox", systemImage: "chevron.left.forwardslash.chevron.right")
        }.tag(3)
        Node().tabItem { Label("Node", systemImage: "waveform.path.ecg") }.tag(2)
      }
      .environmentObject(store).preferredColorScheme(.dark).tint(.sun)
      .task { await store.start() }
      .alert(
        "Sol",
        isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })
      ) {
        Button("OK") { store.problem = nil }
      } message: {
        Text(store.problem ?? "")
      }
    }
  }
}
private struct ModeBar: View {
  @EnvironmentObject var s: Store
  @Environment(\.dynamicTypeSize) private var typeSize
  var body: some View {
    VStack(spacing: 6) {
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3),
                               count: typeSize >= .xxLarge ? 2 : 4), spacing: 3) {
        ForEach(Mode.allCases) { mode in
          let active = s.mode == mode
          Button { s.switchMode(mode) } label: {
            Text(mode.label).font(.subheadline.weight(.semibold))
              .lineLimit(typeSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.8)
              .frame(maxWidth: .infinity, minHeight: 44)
              .foregroundStyle(active ? Color.night : Color.white)
              .background(active ? Color.sun : Color.clear, in: RoundedRectangle(cornerRadius: 10))
              .contentShape(Rectangle())
          }.buttonStyle(.plain)
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityHint(mode.summary)
        }
      }.padding(3).background(Color.slate, in: RoundedRectangle(cornerRadius: 13))
      Text(s.mode.summary).font(.caption).foregroundStyle(.secondary)
    }.padding(.horizontal)
  }
}
struct Conversation: View {
  @EnvironmentObject var s: Store
  @State private var archive = false
  @State private var confirm = false
  @State private var target = Mode.tuned
  @FocusState private var focused: Bool
  var call: Call? { try? Call(s.message) }
  var body: some View {
    NavigationStack {
      VStack(spacing: 10) {
        ModeBar().disabled(s.working)
        HStack {
          if s.mode != .draft && s.selected == nil {
            Toggle("Auto search", isOn: $s.automatic)
              .disabled(call?.guide == true || call?.cache == true || call?.search != nil)
          }
          Spacer()
          Toggle(
            "Cache only",
            isOn: Binding(
              get: { call?.cache == true },
              set: { flag in
                if let call { s.message = call.settingCache(flag) }
              })
          ).disabled(call == nil)
        }.font(.footnote).toggleStyle(.button).padding(.horizontal).disabled(s.working)
        if let note = s.selected {
          HStack {
            Image(systemName: "paperclip")
            Text(note.citation).lineLimit(2)
            Spacer()
            Button("Detach", systemImage: "xmark.circle.fill") { s.selected = nil }.labelStyle(
              .iconOnly
            ).disabled(s.working)
          }.font(.caption).foregroundStyle(Color.sea).padding(.horizontal)
        }
        ScrollViewReader { scroll in
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
              if s.turns.isEmpty && s.pending.isEmpty { intro }
              ForEach(s.turns) { turn in
                Message(
                  question: turn.request ?? turn.question, answer: turn.answer, prompt: turn.prompt,
                  caption: [turn.source, turn.reason].compactMap { $0 }.joined(separator: " · "),
                  action: turn.action, details: turn
                ).id(turn.id)
              }
              if !s.pending.isEmpty {
                Message(
                  question: s.pending, answer: s.partial.isEmpty ? "…" : s.partial,
                  prompt: s.liveInput, caption: s.status)
              }
              Color.clear.frame(height: 1).id("end")
            }.padding()
          }.scrollDismissesKeyboard(.interactively)
            .onChange(of: s.partial) { _, _ in scroll.scrollTo("end", anchor: .bottom) }
            .onChange(of: s.turns.count) { _, _ in
              if let last = s.turns.last, last.prompt.isEmpty {
                scroll.scrollTo(last.id, anchor: .top)
              } else {
                scroll.scrollTo("end", anchor: .bottom)
              }
            }
        }
        HStack {
          Circle().fill(s.engine == nil ? Color.sun : Color.sea).frame(width: 6, height: 6)
          Text("On device · " + s.status).font(.caption).foregroundStyle(.secondary)
          Spacer()
        }.padding(.horizontal)
        HStack(alignment: .bottom) {
          TextField(
            s.mode == .draft ? "Begin a draft" : "Message Sol", text: $s.message, axis: .vertical
          )
          .autocorrectionDisabled().textInputAutocapitalization(.never).focused($focused).lineLimit(
            1...5
          ).padding(12).background(
            Color.slate, in: RoundedRectangle(cornerRadius: 17)
          ).disabled(s.working)
          Button {
            focused = false
            if s.pending.isEmpty { s.send() } else { s.stop() }
          } label: {
            Image(systemName: s.pending.isEmpty ? "arrow.up.circle.fill" : "stop.circle.fill").font(
              .system(size: 39)
            ).frame(width: 44, height: 44)
          }
          .accessibilityLabel(s.pending.isEmpty ? "Send" : "Stop")
          .disabled(
            (s.pending.isEmpty
              && (s.working || s.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
          )
        }.padding(.horizontal).padding(.bottom, 6)
      }.background(Color.night).navigationTitle("Sol").navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .topBarLeading) {
            Button("Saved", systemImage: "clock.arrow.circlepath") { archive = true }.disabled(
              s.working)
          }
          ToolbarItem(placement: .topBarTrailing) {
            Button("Read guide", systemImage: "book") {
              s.message = Call.starters[0].1
              focused = true
            }
            .disabled(s.working || !s.message.isEmpty)
          }
          ToolbarItem(placement: .topBarTrailing) {
            Menu {
              Button("Check battery") { s.message = "/battery" }
              Button("Sandbox") { s.tab = 3 }
              NavigationLink("Unified Clock") { ClockPanel() }
              NavigationLink("Cloud reasoning") { CloudPanel() }
              Button("Save conversation", systemImage: "bookmark") { s.snapshot() }.disabled(
                s.turns.isEmpty || s.history.count >= 30)
              Button("New conversation", systemImage: "square.and.pencil") {
                target = s.mode
                confirm = true
              }
            } label: {
              Image(systemName: "ellipsis.circle")
            }.disabled(s.working)
          }
        }
        .confirmationDialog(
          "Start a new conversation? Unsaved turns will be cleared.", isPresented: $confirm,
          titleVisibility: .visible
        ) {
          Button("Start new chat", role: .destructive) { s.reset(target) }
        }
        .sheet(isPresented: $archive) { SavedView() }
    }
  }
  var intro: some View {
    VStack(alignment: .leading, spacing: 16) {
      Image(systemName: "sun.max.fill").font(.system(size: 46)).foregroundStyle(Color.sun)
      Text(s.mode == .draft ? "Continue a thought" : "Start a conversation").font(.title2.bold())
      Text(
        "Ask me directly, or edit a starter before sending. Try “Please show the full README”. Cache only reads complete guide answers."
      ).font(.subheadline).foregroundStyle(.secondary)
      if s.mode == .tuned && s.automatic && s.selected == nil {
        Button("Battery and where to find it") {
          s.message =
            "How much battery do you have remaining, and where can I see that information?"
          focused = true
        }
        Text(
          "Auto uses local rules for device reads and selected guide topics. Try /capabilities. Cloud requests require review."
        ).font(.caption)
      }
      ForEach(Array(Call.starters.indices), id: \.self) { i in
        let starter = Call.starters[i]
        Button {
          s.message = starter.1
          focused = true
        } label: {
          HStack {
            VStack(alignment: .leading, spacing: 6) {
              Text(starter.0).font(.headline)
              Text(starter.1).font(.caption.monospaced()).foregroundStyle(.white)
            }.multilineTextAlignment(.leading)
            Spacer()
            Image(systemName: "arrow.up.left")
          }.padding(12).background(Color.slate, in: RoundedRectangle(cornerRadius: 15))
        }.disabled(s.working)
      }
      if s.mode == .draft {
        Button("Continue a draft") {
          s.message = "Mike is quick. He moves"
          focused = true
        }
      }
      Text("Experimental spreadsheet GPT-2 can invent details. Verify answers against the source.")
        .font(.footnote).foregroundStyle(.secondary)
    }.padding(.top, 12)
  }
}
struct Message: View {
  let question: String, answer: String, prompt: String, caption: String
  var action: String? = nil
  var details: Turn? = nil
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(verbatim: question).textSelection(.enabled).padding(13).background(
        Color.slate, in: RoundedRectangle(cornerRadius: 16)
      )
      .frame(maxWidth: .infinity, alignment: .trailing)
      HStack {
        Label("SOL", systemImage: "sun.max.fill").font(.caption.bold()).foregroundStyle(Color.sun)
        if action == "cache only" {
          Text("Cache only").font(.caption).foregroundStyle(Color.sea)
        } else if details?.observations != nil {
          Text("Local controller").font(.caption).foregroundStyle(Color.sea)
        } else if details?.reason == "Reviewed cloud response" {
          Text("SOL-37").font(.caption).foregroundStyle(Color.sun)
        } else if !prompt.isEmpty && action != nil {
          Text("Generated reply").font(.caption).foregroundStyle(.secondary)
        }
      }
      Text(verbatim: answer).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
      DisclosureGroup("Reply details") {
        VStack(alignment: .leading, spacing: 8) {
          Text(caption).foregroundStyle(Color.sea)
          if let action { Text("Function · " + action) }
          if let id = details?.modeID, let mode = Mode(rawValue: id) { Text(mode.label) }
          if let details, !details.prompt.isEmpty {
            Text(details.tuned ? "SAAYN · dialogue-v61-pairs" : "SAAYN · original")
          }
          if let observations = details?.observations {
            ForEach(observations, id: \.callID) { obs in
              Text(obs.provider + " · " + obs.target + " · " + obs.source + " · " + obs.unit)
              Text("Captured " + obs.capturedAt.formatted() + " · " + obs.status.rawValue)
            }
          }
          if !prompt.isEmpty {
            DisclosureGroup("Exact input sent to the model") {
              Text(verbatim: prompt).font(.footnote.monospaced()).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                .background(Color.slate, in: RoundedRectangle(cornerRadius: 10))
            }
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
      }.font(.caption)
    }
  }
}
struct SavedView: View {
  @EnvironmentObject var s: Store
  @Environment(\.dismiss) var dismiss
  var body: some View {
    NavigationStack {
      List {
        Section("Local snapshots · \(s.history.count) of 30") {
          ForEach(s.history) { item in
            NavigationLink {
              ScrollView {
                VStack(spacing: 20) {
                  Button("Resume a copy in Chat") {
                    s.reset(Mode(rawValue: item.mode) ?? .tuned)
                    s.turns = item.turns
                    dismiss()
                  }.disabled(s.working || !s.turns.isEmpty)
                  if !s.turns.isEmpty { Text("Save or clear Chat before resuming a snapshot.") }
                  ForEach(item.turns) { t in
                    Message(
                      question: t.request ?? t.question, answer: t.answer, prompt: t.prompt,
                      caption: [t.source, t.reason].compactMap { $0 }.joined(separator: " · "),
                      action: t.action, details: t)
                  }
                }.padding()
              }
              .navigationTitle(Mode(rawValue: item.mode)?.label ?? item.mode)
            } label: {
              VStack(alignment: .leading) {
                Text(item.turns.first?.request ?? item.turns.first?.question ?? "Conversation")
                  .lineLimit(2)
                Text(item.date, style: .date).font(.caption).foregroundStyle(.secondary)
              }
            }
          }.onDelete(perform: s.delete)
        }
        Text(
          "Saved chats include model inputs and any attached excerpts. Swipe a snapshot to delete it."
        ).font(.footnote)
      }.navigationTitle("Saved chats").toolbar { Button("Done") { dismiss() } }
    }
  }
}
