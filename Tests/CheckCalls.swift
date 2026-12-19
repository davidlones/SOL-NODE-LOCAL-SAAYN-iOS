import Foundation

// Parser checks runnable on a fresh checkout without the private model bundle.
@main struct CheckCalls {
  static func main() throws {
    for starter in Call.starters { _ = try Call(starter.1) }
    for raw in ["Show the full README", "cache_only=true", "/readme How do I import?",
                "/readme(cache_only=false) Show the guide", "/ask(search=semantic) memory"] {
      let call = try Call(raw)
      precondition(!call.cache && call.raw == raw)
    }
    let enabled = try Call("/readme(cache_only=true) How do I import?")
    let disabled = try Call(enabled.settingCache(false))
    precondition(enabled.cache && !disabled.cache && disabled.question == enabled.question)
    for raw in ["/exec()", "/ask(cache_only=true,cache_only=false)", "/readme(cache_only=1)"] {
      do { _ = try Call(raw); fatalError("Unexpectedly accepted an invalid call") }
      catch is SolError {}
    }
    print("PASS starter syntax, explicit cache control, prompt preservation and invalid calls")
  }
}
