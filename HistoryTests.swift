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
        let numeric=try store.load(on,numericOnly:true).0
        precondition(numeric.count==2 && numeric[0].total==100 && numeric.allSatisfy{$0.tools.isEmpty && $0.request.isEmpty && $0.session.isEmpty && $0.project=="미분류"})
        try fm.removeItem(at:file)
        let hidden=try store.load([false,false,false,false])
        let retained=try store.load(on)
        precondition(hidden.0.isEmpty && retained.0.count==2)
        _=try store.load(on,clear:true)
        let cleared=try store.load(on)
        let clearedPulse=try store.load(on,numericOnly:true)
        precondition(cleared.0.isEmpty && clearedPulse.0.isEmpty)
        let brief=Brief("입력이 큽니다.\n범위를 좁히세요.\n\n자료는 일부입니다.\n\n분석 사용량 · 150 토큰")
        precondition(brief.action=="범위를 좁히세요." && brief.detail=="자료는 일부입니다." && brief.usage.hasSuffix("150 토큰"))
        precondition(Brief("한 줄만 반환").action.isEmpty)
        let offer="짧은 질문은 새 대화에서 시작해 볼까요?"
        precondition(Brief("요약\n"+offer+"\n근거").notification==offer)
        let long=Brief("요약\n"+String(repeating:"긴 문장 ",count:20)+"해 볼까요?\n근거")
        precondition(long.notification.count<=42 && long.notification.hasSuffix("?") && long.action.count>42)
        precondition(Brief("관찰\n필요한 파일만 지정한다.").notification.hasSuffix("?"))
        var sample=first[0]
        sample.tools=["5000":5,"false":7,"read_file":2]
        precondition(sample.calls=="read_file ×2" && sample.uncached==40)
        let calendar=Calendar.current
        let noon=calendar.date(bySettingHour:12,minute:0,second:0,of:Date())!
        func task(_ daysAgo:Int,_ input:Int,_ output:Int=1000,late:Bool=false)->Usage {
            let day=calendar.date(byAdding:.day,value:-daysAgo,to:noon)!
            return Usage(date:day.addingTimeInterval(late ? 3600 : -60),source:2,session:"secret",request:"private",input:input+90000,output:output,cached:90000)
        }
        let baseline=[task(1,50000),task(2,50000),task(3,800000),task(2,900000,late:true)]
        let pulse=UsagePulse(baseline+[task(0,100000)],now:noon)
        precondition(pulse.input==100000 && pulse.spike != nil && !pulse.summary.contains("private"))
        precondition(UsagePulse([task(1,50000),task(2,50000),task(0,200000)],now:noon).spike==nil)
        precondition(UsagePulse(baseline+[task(0,99999)],now:noon).spike==nil)
        precondition(UsagePulse(baseline+[task(0,1,6000)],now:noon).spike?.contains("출력")==true)
        var schedule=AlertSchedule(last:noon.addingTimeInterval(-10800))
        precondition(schedule.next(pulse,now:noon,hours:3,spikes:true)?.1==pulse.spike)
        let saved=try JSONEncoder().encode(schedule)
        schedule=try JSONDecoder().decode(AlertSchedule.self,from:saved)
        let later=noon.addingTimeInterval(10800)
        precondition(schedule.next(pulse,now:later,hours:3,spikes:true)==nil)
        let bigger=UsagePulse(baseline+[task(0,120000)],now:later)
        precondition(schedule.next(bigger,now:later,hours:0,spikes:true)==nil)
        precondition(schedule.next(bigger,now:later,hours:3,spikes:true)?.1==bigger.summary)
        print("History and alert checks passed")
    }
}
#endif
