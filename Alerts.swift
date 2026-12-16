import SwiftUI
import UserNotifications

// Notification Center can cache a generic app icon. A thumbnail also identifies the sender.
func tokenTrotNotification() -> UNMutableNotificationContent {
    let content=UNMutableNotificationContent()
    guard let source=Bundle.main.url(forResource:"AppIcon",withExtension:"png") else { return content }
    let temp=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".png")
    do {
        try FileManager.default.copyItem(at:source,to:temp)
        content.attachments=[try UNNotificationAttachment(identifier:"horse",url:temp)]
    } catch { try? FileManager.default.removeItem(at:temp) }
    return content
}

struct UsagePulse {
    var input=0, output=0
    var spike:String?
    var total:Int { input+output }
    var summary:String { "오늘 새 입력 \(Self.short(input)) · 출력 \(Self.short(output)) 토큰" }
    static func short(_ n:Int)->String {
        n<10000 ? n.formatted() : (Double(n)/10000).formatted(.number.precision(.fractionLength(0...1)))+"만"
    }
    init(_ rows:[Usage],now:Date,calendar:Calendar = .current) {
        let start=calendar.startOfDay(for:now)
        var previous=[Date:(Int,Int)]()
        let cutoff=calendar.date(byAdding:.day,value:-7,to:start)!
        for row in rows where row.date>=cutoff && row.date<=now {
            let day=calendar.startOfDay(for:row.date)
            if day==start {
                input+=row.uncached; output+=row.output
            } else if let end=calendar.date(bySettingHour:calendar.component(.hour,from:now),minute:calendar.component(.minute,from:now),second:calendar.component(.second,from:now),of:day), row.date<=end {
                previous[day,default:(0,0)].0+=row.uncached
                previous[day,default:(0,0)].1+=row.output
            }
        }
        var largest=0.0
        for (name,value,samples,floor) in [("새 입력",input,previous.values.map{$0.0},50000),("출력",output,previous.values.map{$0.1},5000)] {
            let sorted=samples.filter{$0>0}.sorted()
            guard sorted.count>=3 else { continue }
            let typical=(sorted[(sorted.count-1)/2]+sorted[sorted.count/2])/2
            let ratio=Double(value)/Double(typical)
            if ratio>=2 && value-typical>=floor && ratio>largest {
                largest=ratio
                spike="오늘 \(name) \(Self.short(value)) 토큰 · 평소 같은 시각의 \(ratio.formatted(.number.precision(.fractionLength(1))))배"
            }
        }
    }
}

struct AlertSchedule:Codable {
    var last:Date
    var total=0
    var spikeDate:Date?
    var lastDiagnosis:Date?
    var lastDiagnosisTotal:Int?
    mutating func next(_ pulse:UsagePulse,now:Date,hours:Int,spikes:Bool) -> (String,String)? {
        let sameDay=Calendar.current.isDate(last,inSameDayAs:now)
        let alert:(String,String)
        if spikes,let body=pulse.spike,spikeDate.map({Calendar.current.isDate($0,inSameDayAs:now)}) != true {
            spikeDate=now
            alert=("평소보다 사용량이 늘었어요",body)
        } else if hours>0, now.timeIntervalSince(last)>=Double(hours)*3600, pulse.total>(sameDay ? total : 0) {
            alert=("오늘 사용량이에요",pulse.summary)
        } else { return nil }
        if lastDiagnosis == nil { lastDiagnosis=last }
        last=now; total=pulse.total
        return alert
    }
    func shouldDiagnose(_ pulse:UsagePulse,now:Date,hours:Int) -> Bool {
        guard hours>0 else { return false }
        let anchor=lastDiagnosis ?? last
        let sameDay=Calendar.current.isDate(anchor,inSameDayAs:now)
        let prevTotal=sameDay ? (lastDiagnosisTotal ?? 0) : 0
        return now.timeIntervalSince(anchor)>=Double(hours)*3600 && pulse.total>prevTotal
    }
    mutating func markDiagnosed(_ pulse:UsagePulse,now:Date) {
        lastDiagnosis=now
        lastDiagnosisTotal=pulse.total
    }
}

final class UsageAlerts:ObservableObject {
    let prefs:Preferences
    let defaults=UserDefaults.standard
    @Published var hours:Int { didSet { defaults.set(hours,forKey:"digestHours"); restart() } }
    @Published var spikes:Bool { didSet { defaults.set(spikes,forKey:"spikeAlerts"); restart() } }
    @Published var autoDiagnose:Bool { didSet { defaults.set(autoDiagnose,forKey:"autoDiagnose") } }
    @Published var dailyCoachHours:Int { didSet { defaults.set(dailyCoachHours,forKey:"dailyCoachHours"); restart() } }
    @Published var status="아직 점검하지 않았습니다."
    @Published var permission=""
    @Published var checking=false
    var onDiagnosis:((Brief,String,[Usage])->Void)?
    private var timer:Timer?
    private var generation=0
    private var schedule:AlertSchedule
    private let identifier="usage-pulse"
    init(_ prefs:Preferences) {
        self.prefs=prefs
        let d=UserDefaults.standard
        hours=d.object(forKey:"digestHours") as? Int ?? 3
        spikes=d.object(forKey:"spikeAlerts") as? Bool ?? true
        autoDiagnose=d.object(forKey:"autoDiagnose") as? Bool ?? true
        dailyCoachHours=d.object(forKey:"dailyCoachHours") as? Int ?? 24
        schedule=d.data(forKey:"alertSchedule").flatMap{try? JSONDecoder().decode(AlertSchedule.self,from:$0)} ?? AlertSchedule(last:Date())
    }
    var enabled:Bool { hours>0 || spikes || dailyCoachHours>0 }
    func reset() {
        generation+=1
        checking=false
        schedule=AlertSchedule(last:Date(),spikeDate:schedule.spikeDate)
        save()
        let center=UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers:[identifier])
        center.removeDeliveredNotifications(withIdentifiers:[identifier])
    }
    func restart() {
        timer?.invalidate()
        generation+=1; checking=false
        guard enabled,defaults.bool(forKey:"setupDone") else {
            status="자동 점검 꺼짐"; permission=""
            if !enabled { reset() }
            return
        }
        if defaults.data(forKey:"alertSchedule")==nil { save() }
        authorize()
        timer=Timer.scheduledTimer(withTimeInterval:900,repeats:true) { [weak self] _ in self?.check() }
        timer?.tolerance=30
    }
    func testNotification() {
        let center=UNUserNotificationCenter.current()
        center.requestAuthorization(options:[.alert]) { allowed,_ in
            guard allowed else {
                DispatchQueue.main.async { self.permission="시스템 설정에서 TokenTrot 알림을 허용하세요." }
                return
            }
            center.removeDeliveredNotifications(withIdentifiers:["icon-test"])
            let content=tokenTrotNotification()
            content.title="TokenTrot"
            content.body="알림 아이콘 표시 테스트입니다."
            let request=UNNotificationRequest(identifier:"icon-test",content:content,trigger:UNTimeIntervalNotificationTrigger(timeInterval:1,repeats:false))
            center.add(request) { error in
                if let error { DispatchQueue.main.async { self.permission=error.localizedDescription } }
            }
        }
    }
    func authorize() {
        let center=UNUserNotificationCenter.current()
        center.requestAuthorization(options:[.alert]) { allowed,_ in
            DispatchQueue.main.async {
                self.permission=allowed ? "" : "시스템 설정에서 TokenTrot 알림을 허용하세요."
                if allowed { self.check() }
            }
        }
    }
    private func save() {
        defaults.set(try? JSONEncoder().encode(schedule),forKey:"alertSchedule")
    }
    func check() {
        guard enabled,!checking,defaults.bool(forKey:"setupDone") else { return }
        let ticket=generation, flags=prefs.options.enabled
        checking=true
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                guard ticket==self.generation else { return }
                guard settings.authorizationStatus == .authorized else {
                    self.checking=false
                    self.permission="시스템 설정에서 TokenTrot 알림을 허용하세요."
                    return
                }
                self.permission=""
                self.collect(ticket,flags)
            }
        }
    }
    private func collect(_ ticket:Int,_ flags:[Bool]) {
        let baseSchedule=schedule
        let digestHours=hours, spikeOn=spikes, autoDiagOn=autoDiagnose, coachHours=dailyCoachHours
        historyQueue.async {
            let now=Date()
            let result=Result { () throws -> (UsagePulse,Int,AlertSchedule,(String,String)?,(Brief,String,[Usage])?) in
                let (rows,failures)=try HistoryStore().load(flags,numericOnly:true)
                let pulse=UsagePulse(rows,now:now)
                var next=baseSchedule
                let coachDue=failures==0 && baseSchedule.shouldDiagnose(pulse,now:now,hours:coachHours)
                var alert=next.next(pulse,now:now,hours:digestHours,spikes:spikeOn && failures==0)
                let isSpike=alert?.0 == "평소보다 사용량이 늘었어요"
                let runSpikeDiag=isSpike && autoDiagOn && failures==0
                let runCoachDiag = !runSpikeDiag && coachDue
                var diagnosis:(Brief,String,[Usage])?
                if runSpikeDiag || runCoachDiag {
                    if let (fullRows,fullFail)=try? HistoryStore().load(flags,numericOnly:false), fullFail==0 {
                        let cal=Calendar.current
                        let windowStart = runSpikeDiag
                            ? cal.startOfDay(for:now)
                            : now.addingTimeInterval(-Double(max(24,coachHours))*3600)
                        let candidates=Array(fullRows.filter {
                            $0.date>=windowStart && !$0.request.hasPrefix("TokenTrot 분석.")
                        }.sorted { $0.uncached>$1.uncached }.prefix(10))
                        if !candidates.isEmpty {
                            let brief=Advisor.localDiagnose(candidates:candidates,allRows:fullRows)
                            let label=runSpikeDiag ? "오늘 급증 자동 진단 · 상위 \(candidates.count)건" : "정기 로컬 진단 · 상위 \(candidates.count)건"
                            diagnosis=(brief,label,candidates)
                            next.markDiagnosed(pulse,now:now)
                            if let current=alert {
                                alert=(current.0, current.1+"\n"+brief.notification)
                            } else {
                                alert=("로컬 사용 진단이에요", brief.notification)
                            }
                        }
                    }
                }
                return (pulse,failures,next,alert,diagnosis)
            }
            DispatchQueue.main.async {
                guard self.generation==ticket else { return }
                guard case .success(let (pulse,failures,updated,alert,diagnosis))=result else {
                    self.checking=false; self.status="이력 읽기 실패 · 다음 점검에서 재시도합니다."; return
                }
                self.status=now.formatted(date:.omitted,time:.shortened)+" 점검 · "+(failures>0 ? "일부 기록 누락 · 급증 판단 보류" : (pulse.spike ?? pulse.summary))
                if let (brief,scope,items)=diagnosis {
                    self.onDiagnosis?(brief,scope,items)
                }
                guard let (title,body)=alert else {
                    self.checking=false; return
                }
                let content=tokenTrotNotification()
                content.title="TokenTrot · "+title
                content.body=(failures>0 ? "일부 기록 기준 · " : "")+body
                UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:self.identifier,content:content,trigger:nil)) { error in
                    DispatchQueue.main.async {
                        guard ticket==self.generation else { return }
                        self.checking=false
                        if error==nil { self.schedule=updated; self.save() }
                        else { self.permission="알림 전송 실패 · 시스템 알림 설정을 확인하세요." }
                    }
                }
            }
        }
    }
}

struct AlertOptions:View {
    @ObservedObject var alerts:UsageAlerts
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            Label("자동 알림",systemImage:"bell.badge").font(.headline)
            Picker("사용량 요약",selection:$alerts.hours) {
                Text("끔").tag(0)
                ForEach([1,3,6,12,24],id:\.self) { Text("\($0)시간마다").tag($0) }
            }
            Toggle("사용량 급증 시 알림",isOn:$alerts.spikes)
            Text("최근 7일 중 기록이 있는 3일 이상의 같은 시각까지 누계를 비교합니다. 중앙값의 2배 이상이고 새 입력이 5만 또는 출력이 5천 토큰 이상 더 많으면 하루 한 번 알립니다.").font(.caption).foregroundStyle(.secondary)
            Divider()
            Label("자동 로컬 진단 (무료)",systemImage:"sparkles").font(.subheadline.bold())
            Toggle("급증 알림에 로컬 진단·제안 포함",isOn:$alerts.autoDiagnose)
            Picker("정기 로컬 진단",selection:$alerts.dailyCoachHours) {
                Text("끔").tag(0)
                Text("6시간마다").tag(6)
                Text("12시간마다").tag(12)
                Text("하루 1회").tag(24)
            }
            Text("앱 내 로컬 규칙만 실행하며 외부 AI 호출이나 데이터 전송은 없습니다. 알림을 누르면 이력 창에서 원인 상세를 확인할 수 있어요.").font(.caption).foregroundStyle(.secondary)
            Divider()
            Text(alerts.status).font(.callout)
            if !alerts.permission.isEmpty { Text(alerts.permission).foregroundStyle(.orange) }
            HStack {
                Button("알림 설정 열기") { if let url=URL(string:"x-apple.systempreferences:com.apple.Notifications-Settings.extension") { NSWorkspace.shared.open(url) } }
                Spacer()
                Button(alerts.checking ? "점검 중…" : "지금 점검") { alerts.check() }.disabled(!alerts.enabled || alerts.checking)
            }
        }.fixedSize(horizontal:false,vertical:true).padding(18).frame(width:380)

    }
}
