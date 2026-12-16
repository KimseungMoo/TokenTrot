#if HISTORY_TEST
import Foundation
@main struct HistoryTests {
    static func main() throws {
        let fm=FileManager.default
        let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at:root) }
        let dir=root.appendingPathComponent(logRoots[2])
        try fm.createDirectory(at:dir,withIntermediateDirectories:true)
        let file=dir.appendingPathComponent("test.jsonl")
        let store=HistoryStore(root:root)
        let on=[false,false,true,false]
        var data=Data()
        func event(_ type:String,_ payload:Object) throws {
            data.append(try JSONSerialization.data(withJSONObject:["type":type,"payload":payload,"timestamp":"2026-12-15T03:00:00Z"]))
            data.append(10)
        }
        func count(_ i:Int,_ o:Int) throws {
            try event("event_msg",["type":"token_count","info":["total_token_usage":["input_tokens":i,"cached_input_tokens":i/2,"output_tokens":o]]])
        }
        try event("turn_context",["model":"example","cwd":"/workspace/Example"])
        try event("response_item",["role":"user","type":"message","content":[["text":"문서 작성 sk-example\nPRIVATE"]]])
        try event("response_item",["type":"function_call","name":"read","arguments":"PRIVATE"])
        try count(80,20); try count(80,20)
        try data.write(to:file)
        let (first,_)=try store.load(on)
        precondition(first.count==1 && first[0].total==100 && first[0].tools==["read":1])
        precondition(first[0].project=="Example" && first[0].request=="문서 작성 [비공개]")
        try event("event_msg",["type":"user_message","message":"두 번째"])
        try count(120,30); try count(10,2)
        try data.write(to:file)
        for _ in 0..<2 {
            let (rows,failed)=try store.load(on)
            precondition(failed==0 && rows.count==2 && rows[1].total==62 && rows[1].cached==25)
            precondition(rows[1].request=="두 번째")
        }
        try fm.removeItem(at:file)
        let hidden=try store.load([false,false,false,false])
        let retained=try store.load(on)
        precondition(hidden.0.isEmpty && retained.0.count==2)
        _=try store.load(on,clear:true)
        let cleared=try store.load(on)
        precondition(cleared.0.isEmpty)
        let brief=Brief("입력이 큽니다.\n범위를 좁히세요.\n\n자료는 일부입니다.\n\n분석 사용량 · 150 토큰")
        precondition(brief.action=="범위를 좁히세요." && brief.detail=="자료는 일부입니다." && brief.usage.hasSuffix("150 토큰"))
        precondition(Brief("한 줄만 반환").action.isEmpty)
        var sample=first[0]
        sample.tools=["5000":5,"false":7,"read_file":2]
        precondition(sample.calls=="read_file ×2" && sample.uncached==40)
        print("History checks passed")
    }
}
#endif
