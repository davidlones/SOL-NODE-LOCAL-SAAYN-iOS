import Foundation

let root = URL(fileURLWithPath:"Build/v62")
func read<T:Decodable>(_ file:String) throws -> T {
  try JSONDecoder().decode(T.self,from: Data(contentsOf:root.appendingPathComponent(file)))
}
struct Scenario: Decodable {
  let id, group, first:String
  let codes,req:[String]
  let swapped:Bool
}
struct Question: Decodable {
  let prompt,target:String
  let ids:[Int32]
}
func log(_ obj:[String:Any]) throws {
  print(String(decoding:try JSONSerialization.data(withJSONObject:obj,options:[.sortedKeys]),as:UTF8.self))
  fflush(stdout)
}
extension Engine {
  // A single synthetic action plus EOS. No live function execution.
  func action(_ prompt:String,_ weights:[Float]) throws -> (String,[Int32]) {
    let ids=try tok.encode(prompt)
    let first=sol_function(pointer,ids,Int32(ids.count),0,weights)
    guard first>=0 && first != 50256 else { return ("invalid",[first]) }
    let end=sol_function(pointer,[first],1,Int32(ids.count),weights)
    return (end==50256 ? clean(tok.decode(first)) : "invalid",[first,end])
  }
  func run(_ task:Scenario, _ mode:String, _ weights:[Float]) throws {
    let c=task.codes
    let ask=task.swapped ? "BAX" : c[0], receive=task.swapped ? "ROV" : c[1]
    let complete=task.swapped ? "PEZ" : c[3], next=task.swapped ? "WIM" : c[4]
    var seen=[String](), issued=[String](), prompts=[String](), tokens=[[Int32]]()
    var observations=""
    var result="budget"
    for step in 0...task.req.count {
      let prefix=ask+": "+task.req.joined(separator:" ")+"."
      let summary=" "+complete+":"+task.req.filter { seen.contains($0) }.map { " "+$0 }.joined()+"."
      let prompt=prefix+(mode.contains("state") ? summary : observations)+" "+next+":"
      if step==0 && mode.contains("history") { precondition(prompt==task.first) }
      let (symbol,output)=try action(prompt,weights)
      var op=symbol
      if mode.hasPrefix("slot-") {
        if symbol=="done" { op=c[5] }
        else if let i=["A","B","C"].firstIndex(of:symbol), i<task.req.count { op=task.req[i] }
        else { op="invalid" }
      }
      prompts.append(prompt)
      tokens.append(output)
      issued.append(op)
      if op==c[5] {
        result=seen.count<task.req.count ? "early" : seen==task.req ? "ordered" : "reordered"
        break
      }
      guard task.req.contains(op) else { result="invalid"; break }
      guard !seen.contains(op) else { result="repeat"; break }
      seen.append(op)
      observations+=" "+receive+": "+op+" "+["red","green","blue"][step]+"."
    }
    try log(["id":task.id,"mode":mode,"group":task.group,"outcome":result,"issued":issued,
             "prompts":prompts,"tokens":tokens])
  }
  func speak(_ tests:[Question]) throws {
    for t in tests {
      let ids=try tok.encode(t.prompt)
      precondition(ids==t.ids)
      let input=Input(text:t.prompt,ids:ids,shortened:false)
      let (answer,stop)=try generate(input,tuned:true){_ in}
      try log(["mode":"dialogue","prompt":t.prompt,"target":t.target,"actual":answer,"stop":stop])
    }
  }
}
@main struct Lab {
  static func main() async throws {
    let engine=try Engine(folder:root.appendingPathComponent("native"))
    let tasks:[Scenario]=try read("rollouts.json")
    let tests:[Question]=try read("answers.json")
    let slots=CommandLine.arguments.last=="slots"
    if !slots { try await engine.speak(tests) }
    for variant in ["history61","state61","history97","state97"] {
      let mode=(slots ? "slot-" : "long-")+variant
      let data=try Data(contentsOf:root.appendingPathComponent(mode+".bin"))
      precondition(data.count==3072*768*4)
      var weights=[Float](repeating:0,count:3072*768)
      _=weights.withUnsafeMutableBytes {data.copyBytes(to:$0)}
      for t in tasks { try await engine.run(t,mode,weights) }
    }
  }
}
