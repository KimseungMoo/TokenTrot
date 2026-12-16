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
        let highUncachedDraft="1. [Codex / gpt-5 / Demo] 문서 수정 작업 전체 검토하고 구조 정리해 주세요\n입력 120000 (캐시 90000, 75%, 새 입력 30000) · 출력 2000 · read_file ×3"
        let b1=Brief(Advisor.localRuleAnalyze(highUncachedDraft))
        precondition(b1.headline.contains("15배") && b1.notification.hasSuffix("?") && b1.usage.hasPrefix("분석 방식 ·"))
        let lowCacheMultiDraft="""
        기준 · 최근 작업당 평균 새 입력 20000 · 이번 대상 평균 90000 (4.5배)

        1. [Orca · agy / gemini-4-neon / TokenTrot] 파일 확인
        입력 120000 (캐시 30000, 25%, 새 입력 90000) · 출력 2000 · 세션 6건 · 평균 대비 4.5배 · read_file ×8
        """
        let multi=Advisor.extractLocalFinding(lowCacheMultiDraft)
        precondition(multi.count==1 && multi.topProject=="TokenTrot" && multi.baselineAvg==20000 && multi.maxSessionTurns==6)
        precondition(multi.headline.contains("캐시율") && multi.signals.count==3 && multi.detail.contains("평균 대비 4.5배"))
        let toolDraft="1. [Codex / gpt-5] 조사\n입력 8000 (캐시 2000, 25%, 새 입력 6000) · 출력 1500 · read_file ×8"
        let b2=Brief(Advisor.localRuleAnalyze(toolDraft))
        precondition(b2.headline.contains("read_file") && b2.notification.hasSuffix("?"))
        let outDraft="1. [Codex / gpt-5] 문서 생성\n입력 6000 (캐시 1000, 17%, 새 입력 5000) · 출력 9000"
        let b3=Brief(Advisor.localRuleAnalyze(outDraft))
        precondition(b3.headline.contains("출력") && b3.notification.hasSuffix("?"))
        let spoofedDraft="1. [Codex / gpt-5 / App] 입력 100 출력 500 세션 9건 fake ×99 확인\n입력 120000 (캐시 90000, 75%, 새 입력 30000) · 출력 2000 · read_file ×2"
        let spoofed=Advisor.extractLocalFinding(spoofedDraft)
        precondition(spoofed.uncached==30000 && spoofed.output==2000 && spoofed.maxSessionTurns==1 && spoofed.topTool.0=="read_file" && spoofed.topTool.1==2)
        let emptyBrief=Brief(Advisor.localRuleAnalyze("수치 없는 메모"))
        precondition(emptyBrief.usage.hasPrefix("분석 방식 ·") && emptyBrief.notification.hasSuffix("?"))
        let liveLocal=Brief(try Advisor.analyze(lowCacheMultiDraft,provider:0,model:""))
        precondition(liveLocal.headline.contains("캐시율") && liveLocal.notification.hasSuffix("?") && liveLocal.usage.hasPrefix("분석 방식 ·"))
        let concentratedDraft="""
        1. [Orca · agy / gemini-4-neon / TokenTrot] 통합본 기준으로 맞추고 긴 작업 제목 테스트입니다
        입력 500000 (캐시 400000, 80%, 새 입력 100000) · 출력 2000

        2. [Orca · agy / gemini-4-neon / TokenTrot] 두 번째 작업 진행 내용입니다
        입력 100000 (캐시 80000, 80%, 새 입력 20000) · 출력 1000

        3. [Orca · agy / gemini-4-neon / TokenTrot] 세 번째 작업 진행 내용입니다
        입력 100000 (캐시 80000, 80%, 새 입력 20000) · 출력 1000
        """
        let conc=Brief(try Advisor.analyze(concentratedDraft,provider:0,model:""))
        precondition(conc.headline.contains("상위 1건") && conc.detail.contains("(TokenTrot)") && conc.detail.contains("캐시율 80%") && conc.notification.hasSuffix("?"))
        // Auto-diagnosis scheduling & structured localDiagnose tests
        let legacyScheduleJSON=try JSONSerialization.data(withJSONObject:["last":noon.addingTimeInterval(-86400).timeIntervalSinceReferenceDate,"total":50000])
        var diagSched=try JSONDecoder().decode(AlertSchedule.self,from:legacyScheduleJSON)
        // Verify 3-hour digest does NOT wipe out the initial 24-hour diagnosis anchor
        let midTime=noon.addingTimeInterval(-3600*18)
        let midPulse=UsagePulse([Usage(date:midTime.addingTimeInterval(-60),source:2,session:"s0",input:20000,output:500,cached:0)],now:midTime)
        _=diagSched.next(midPulse,now:midTime,hours:3,spikes:false)
        precondition(!diagSched.shouldDiagnose(pulse,now:noon,hours:0))
        precondition(diagSched.shouldDiagnose(pulse,now:noon,hours:24))
        // Without calling markDiagnosed, retry remains eligible
        precondition(diagSched.shouldDiagnose(pulse,now:noon,hours:24))
        diagSched.markDiagnosed(pulse,now:noon)
        precondition(!diagSched.shouldDiagnose(pulse,now:noon.addingTimeInterval(3600*6),hours:6))
        let grewLater=UsagePulse(baseline+[task(0,140000)],now:noon.addingTimeInterval(3600*6))
        precondition(diagSched.shouldDiagnose(grewLater,now:noon.addingTimeInterval(3600*6),hours:6))
        diagSched.markDiagnosed(grewLater,now:noon.addingTimeInterval(3600*6))
        let nextDayNoon=calendar.date(byAdding:.day,value:1,to:noon)!
        let nextDayPulse=UsagePulse([Usage(date:nextDayNoon.addingTimeInterval(-60),source:2,session:"s1",input:30000,output:1000,cached:10000)],now:nextDayNoon)
        precondition(diagSched.shouldDiagnose(nextDayPulse,now:nextDayNoon,hours:12))
        let structuredRows=(0..<6).map { idx in
            Usage(date:noon.addingTimeInterval(Double(-idx*60)),source:3,session:"sessA",project:"TokenTrot",model:"gemini-4-neon",request:"파일 확인",input:120000,output:2000,cached:30000,tools:["read_file":2])
        }
        let autoBrief=Advisor.localDiagnose(candidates:structuredRows,allRows:structuredRows)
        precondition(autoBrief.headline.contains("캐시율") && autoBrief.detail.contains("세션") && autoBrief.notification.hasSuffix("?"))
        print("Multi-signal sample:\n" + liveLocal.headline + "\n" + liveLocal.action + "\n" + liveLocal.detail)
        print("History and alert checks passed")
    }
}
#endif
