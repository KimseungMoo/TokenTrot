import SwiftUI
import Charts

import UserNotifications

struct Brief {
    let headline:String
    let action:String
    let detail:String
    let usage:String
    var notification:String {
        // Keep the complete suggestion in the result if it does not fit the banner.
        guard action.count<=42, action.hasSuffix("까요?") || action.hasSuffix("어때요?") else {
            return "이번 작업에서 눈에 띈 점을 함께 살펴볼까요?"
        }
        return action
    }
    init(_ text:String) {
        let lines=text.split(whereSeparator:\.isNewline).map { $0.trimmingCharacters(in:.whitespaces) }.filter{ !$0.isEmpty }
        usage=(lines.last?.hasPrefix("분석 사용량 ·") == true || lines.last?.hasPrefix("분석 방식 ·") == true) ? lines.last! : ""
        let content=usage.isEmpty ? lines : Array(lines.dropLast())
        headline=content.first ?? "분석 완료"
        action=content.dropFirst().first ?? ""
        detail=content.dropFirst(2).joined(separator:"\n")
    }
}

// Kept by the menu bar app so closing the window doesn't lose an in-flight result.
final class AnalysisRun:NSObject,ObservableObject,UNUserNotificationCenterDelegate {
    @Published var running=false
    @Published var result:Brief?
    @Published var error=""
    @Published var scope=""
    @Published var stage=""
    @Published var engine=""
    @Published var startedAt:Date?
    @Published var items=[Usage]()
    @Published var notify=false
    @Published var notice=""
    private var generation=0
    private var activeProcess:Process?
    func cancel() {
        generation+=1
        if let proc=activeProcess, proc.isRunning { proc.terminate() }
        activeProcess=nil
        running=false; stage=""; startedAt=nil; error=""
    }
    func discard() {
        generation+=1
        if let proc=activeProcess, proc.isRunning { proc.terminate() }
        activeProcess=nil
        running=false; stage=""; startedAt=nil; items=[]
        result=nil; error=""; notice=""
        if Bundle.main.bundleIdentifier != nil {
            let center=UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers:["latest-analysis"])
            center.removeDeliveredNotifications(withIdentifiers:["latest-analysis"])

        }
    }
    var open:(()->Void)?
    func setNotifications(_ enabled:Bool) {
        notice=""
        if !enabled { notify=false; return }
        let center=UNUserNotificationCenter.current()
        center.delegate=self
        center.getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .authorized, .provisional:
                DispatchQueue.main.async { self.notify=true; self.notice="" }
            case .denied:
                DispatchQueue.main.async {
                    self.notify=false
                    self.notice="macOS 알림 권한이 꺼져 있어요. 시스템 설정에서 TokenTrot 알림을 허용해 주세요."
                }
            default:
                center.requestAuthorization(options:[.alert]) { allowed,_ in
                    DispatchQueue.main.async {
                        self.notify=allowed
                        if !allowed { self.notice="macOS 알림 권한이 꺼져 있어요. 시스템 설정에서 TokenTrot 알림을 허용해 주세요." }
                    }
                }
            }
        }
    }
    func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification,withCompletionHandler completionHandler:@escaping (UNNotificationPresentationOptions)->Void) {
        completionHandler([.banner])
    }
    func userNotificationCenter(_ center:UNUserNotificationCenter,didReceive response:UNNotificationResponse,withCompletionHandler completionHandler:@escaping ()->Void) {
        DispatchQueue.main.async { self.open?(); completionHandler() }
    }
    func applyAutoResult(_ brief:Brief,scope:String,items:[Usage]) {
        guard !running else { return }
        self.result=brief; self.scope=scope; self.items=items; self.error=""
    }
    func send(_ draft:String,provider:Int,model:String,label:String,items:[Usage]=[]) {
        guard !running else { return }
        discard()
        let ticket=generation
        running=true; scope=label; startedAt=Date(); self.items=items
        engine=provider==0 ? Advisor.onDeviceLabel : "\(Advisor.providers[provider]) · \(model.isEmpty ? "기본 모델" : model)"
        stage=provider==0 ? "로컬 패턴 진단 중" : "\(Advisor.providers[provider]) 실행 준비 중"
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let answer=Result {
                try Advisor.analyze(draft,provider:provider,model:model,onStart:{ proc in
                    DispatchQueue.main.async {
                        guard let self, self.generation==ticket, self.running else {
                            if proc.isRunning { proc.terminate() }
                            return
                        }
                        self.activeProcess=proc
                    }
                },onStage:{ text in
                    DispatchQueue.main.async {
                        guard let self, self.generation==ticket, self.running else { return }
                        self.stage=text
                    }
                })
            }
            DispatchQueue.main.async {
                guard let self, self.generation==ticket else { return }
                self.running=false; self.stage=""; self.startedAt=nil; self.activeProcess=nil
                switch answer {
                case .failure(let failure): self.error=failure.localizedDescription
                case .success(let text):
                    let brief=Brief(text)
                    self.result=brief
                    guard self.notify else { return }
                    let content=tokenTrotNotification()
                    content.title="TokenTrot · 분석을 마쳤어요"
                    content.body=brief.notification
                    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:"latest-analysis",content:content,trigger:nil)) { error in
                        if error != nil { DispatchQueue.main.async { self.notice="알림을 보내지 못했습니다. 결과는 이력에서 확인하세요." } }
                    }
                }
            }
        }
    }
}

final class Insights {
    let run=AnalysisRun()
    let prefs:Preferences
    private var flags:[Bool]
    let alerts:UsageAlerts
    init(prefs:Preferences) {
        self.prefs=prefs; flags=prefs.options.enabled
        alerts=UsageAlerts(prefs)
        run.open={ [weak self] in self?.open() }
        alerts.onDiagnosis={ [weak self] brief,scope,items in
            self?.run.applyAutoResult(brief,scope:scope,items:items)
        }
        UNUserNotificationCenter.current().delegate=run
    }
    func checkSources() {
        if flags != prefs.options.enabled { flags=prefs.options.enabled; run.discard(); alerts.reset(); alerts.restart() }
    }
    var window:NSWindow?
    func open() {
        if window == nil {
            let w=NSWindow(contentViewController:NSHostingController(rootView:HistoryView(prefs:prefs,run:run,alerts:alerts)))
            w.title="TokenTrot · 사용 이력 및 AI 분석"
            w.styleMask=[.titled,.closable,.resizable,.miniaturizable]
            w.setContentSize(NSSize(width:850,height:660)); w.center()
            w.isReleasedWhenClosed=false
            w.delegate=delegate
            window=w
        }
        NSApp.activate(ignoringOtherApps:true)
        window?.makeKeyAndOrderFront(nil)
        NotificationCenter.default.post(name:.refreshHistory,object:nil)
    }
    lazy var delegate=Closer { [weak self] in self?.window=nil }
    final class Closer:NSObject,NSWindowDelegate {
        let close:()->Void
        init(_ close:@escaping ()->Void) { self.close=close }
        func windowWillClose(_ notification:Notification) { close() }
    }
}
extension Notification.Name { static let refreshHistory=Notification.Name("refreshHistory") }

let historyQueue=DispatchQueue(label:"dev.sunmoo.TokenTrot.history",qos:.utility)

struct HistoryView:View {
    @ObservedObject var prefs:Preferences
    @AppStorage("setupDone") var done=false
    @State var provider=min(4,max(0,UserDefaults.standard.integer(forKey:"advisor")))
    @State var model=UserDefaults.standard.string(forKey:"advisorModel") ?? ""
    @State var rows=[Usage]()
    @State var days=7
    @State var group=0
    @State var limit=40
    @State var setup=false
    @State var busy=false
    @ObservedObject var run:AnalysisRun
    let alerts:UsageAlerts
    @State var alertOptions=false
    @State var metric=0
    @State var scope=""
    @State var detail=false
    @State var inspected:Usage?
    @State var confirm=false
    @State var message=""
    @State var secret=""
    @State var draft=""
    @State var pendingItems=[Usage]()
    @State var search=""
    @State var analysis=false
    let groups=["작업","프로젝트","모델","유형 추정","세션","서비스"]
    var matching:[Usage] {
        rows.filter { u in
            prefs.options.enabled[u.source] && (search.isEmpty ||
            [u.title,u.project,u.model,u.session,u.category,sources[u.source]].contains{$0.localizedCaseInsensitiveContains(search)})
        }
    }
    func comparison(_ sum:Int) -> String {
        guard days>0 else { return "" }
        let cal=Calendar.current, now=Date()
        let end=cal.date(byAdding:.day,value:-days,to:now)!
        let start=cal.date(byAdding:.day,value:1-days,to:cal.startOfDay(for:end))!
        let previous=matching.filter{$0.date>=start && $0.date<=end}.reduce(0){$0+amount($1)}
        guard previous>0 else { return "이전 기간 기록 없음" }
        let difference=Double(sum-previous)/Double(previous)
        return "직전 동기간 대비 " + (difference>0 ? "+" : "") + difference.formatted(.percent.precision(.fractionLength(1)))
    }
    var selected:[Usage] {
        let cal=Calendar.current
        let start=cal.date(byAdding:.day,value:1-days,to:cal.startOfDay(for:Date()))!
        return matching.filter { days==0 || $0.date>=start }.sorted{amount($0)>amount($1)}
    }
    func refresh(clear:Bool=false) {
        guard !busy,done else { return }
        busy=true; message=""
        let flags=prefs.options.enabled
        historyQueue.async {
            do {
                let (data,errors)=try HistoryStore().load(flags,clear:clear)
                DispatchQueue.main.async {
                    busy=false
                    if flags != prefs.options.enabled && !clear { refresh(); return }
                    rows=data
                    message=clear ? "삭제했습니다. 새로고침하면 이력을 다시 불러옵니다." : errors>0 ? "\(errors)개 파일 읽기 실패" : ""
                }
            } catch { DispatchQueue.main.async { busy=false; message="이력 데이터베이스를 읽을 수 없습니다." } }
        }
    }
    var body:some View {
        VStack(spacing:14) {
            if setup || !done { connection }
            else if analysis { review }
            else { dashboard(selected) }
            if !run.notice.isEmpty && !analysis { Text(run.notice).foregroundStyle(.orange) }
            if !message.isEmpty { Text(message).foregroundStyle(.secondary).textSelection(.enabled) }
        }.padding(22).frame(minWidth:780,minHeight:600)
        .sheet(isPresented:Binding(get:{inspected != nil},set:{if !$0 { inspected=nil }})) {
            if let u=inspected {
                VStack(alignment:.leading,spacing:14) {
                    HStack { Text("작업 상세").bold(); Spacer(); Button("닫기") { inspected=nil }.keyboardShortcut(.cancelAction) }
                    Text(u.title).font(.title3.bold())
                    Text("\(u.date.formatted()) · \(u.project) · \(u.session)").foregroundStyle(.secondary)
                    Text("새 입력 \(u.uncached.formatted())   캐시 \(u.cached.formatted())   출력 \(u.output.formatted())")
                    if !u.signal.isEmpty { Text(u.signal).foregroundStyle(.orange) }
                    if !u.calls.isEmpty { Text(u.calls).font(.callout) }
                    Text("호출 횟수만으로 중복 여부를 판단할 수 없습니다.").font(.caption).foregroundStyle(.secondary)
                }.padding(24).frame(width:530).textSelection(.enabled)
            }
        }
        .onAppear { refresh() }
        .onReceive(NotificationCenter.default.publisher(for:.refreshHistory)) { _ in refresh() }
        .onChange(of:prefs.options.enabled) { _ in draft=""; pendingItems=[]; inspected=nil; analysis=false; refresh() }
        .alert("저장한 이력을 삭제할까요?",isPresented:$confirm) {
            Button("삭제",role:.destructive) { rows=[]; draft=""; pendingItems=[]; run.discard(); alerts.reset(); refresh(clear:true) }
            Button("취소",role:.cancel) {}
        } message: { Text("원본 로그는 유지됩니다. 다음 자동 점검이나 이력 창을 열 때 다시 집계합니다.") }
    }
    var connection:some View {
        VStack(alignment:.leading,spacing:18) {
            Image(systemName:"chart.bar.xaxis").font(.largeTitle).foregroundStyle(.blue)
            Text("사용 이력과 AI 연결").font(.title.bold())
            Text("이력 창을 열면 활성화한 서비스의 기존 로그에서 토큰 수, 요청 첫 줄 일부(최대 120자), 도구 이름·횟수, 모델과 프로젝트명을 이 Mac에 저장합니다. 민감한 내용이 포함될 수 있습니다.")
            Picker("분석 방법",selection:$provider) {
                ForEach(Advisor.providers.indices,id:\.self) { i in Text(Advisor.providers[i]).tag(i) }
            }.onChange(of:provider) { _ in model=""; secret=""; message="" }
            if provider==0 {
                Text("외부 연결 없이 이 Mac 안에서 캐시율·세션 누적·상위 편중·도구 반복 패턴을 즉시 진단해요. 데이터가 외부로 나가지 않고 요금도 들지 않아요.")
            } else {
                Text(provider==4 ? "로컬 Codex CLI로 실제 요청 문구와 작업 습관까지 심층 분석해요. 키는 macOS 키체인에 보관하며 API 사용료가 발생합니다." : "해당 CLI에 먼저 로그인하세요. 실제 요청 문구와 작업 습관의 맥락까지 심층 분석하며, 선택한 서비스로 데이터가 전송되고 사용량이 차감됩니다.")
                TextField("모델 이름 (비우면 CLI 기본값)",text:$model)
                if provider==4 { SecureField("OpenAI API 키 (저장한 키 사용 시 비워 두세요)",text:$secret) }
            }
            Text("알림을 허용하면 앱 실행 중 15분마다 수치를 집계합니다. 자동 알림에서 주기를 설정할 수 있습니다. 분석은 실행 버튼을 누를 때만 동작합니다.").foregroundStyle(.secondary)
            HStack {
                Button("저장한 키 삭제") { do { try Advisor.save(""); secret=""; message="저장한 키를 삭제했습니다." } catch { message=error.localizedDescription } }
                Spacer()
                Button("기본값으로 시작") { provider=0; finish() }
                Button("저장하고 이력 보기") {
                    do {
                        if provider>0 { _=try Advisor.executable(provider) }
                        if provider==4 && !secret.isEmpty && secret.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { throw AdviceError("API 키를 입력하세요.") }
                        if provider==4 {
                            if !secret.isEmpty { try Advisor.save(secret.trimmingCharacters(in:.whitespacesAndNewlines)) }
                            _=try Advisor.key()
                        }
                        finish()
                    } catch { message=error.localizedDescription }
                }.buttonStyle(.borderedProminent)
            }
        }.frame(maxWidth:560)
    }
    func finish() {
        UserDefaults.standard.set(provider,forKey:"advisor")
        UserDefaults.standard.set(model,forKey:"advisorModel")
        done=true; setup=false; message=""; secret=""; run.result=nil; draft=""; pendingItems=[]
        DispatchQueue.main.async { alerts.restart(); refresh() }
    }
    var measure:String { ["새 입력","전체","출력"][metric] }
    func amount(_ u:Usage)->Int { [u.uncached,u.total,u.output][metric] }
    func compact(_ n:Int)->String {
        if n>=10000 { return (Double(n)/10000).formatted(.number.precision(.fractionLength(0...1)))+"만" }
        return n.formatted()
    }
    func prepare(_ data:[Usage]) {
        let candidates=Array(data.filter{ !$0.request.hasPrefix("TokenTrot 분석.") }.prefix(10))
        guard !candidates.isEmpty else { message="이전 분석 요청은 재분석에서 제외합니다."; return }
        draft=Advisor.buildDraft(candidates:candidates,allRows:matching)
        pendingItems=candidates
        scope=(data.count==1 ? "선택한 작업 · "+data[0].date.formatted(date:.abbreviated,time:.shortened) : "\(days==0 ? "전체 기간" : "최근 \(days)일") · \(measure) 상위 \(candidates.count)건")
        message=""; analysis=true
    }
    var review:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Button("‹ 이력") { analysis=false }
                Text(scope).font(.headline)
                Spacer()
                Text(provider==0 ? "앱 내 분석 · \(Advisor.onDeviceLabel)" : "\(Advisor.providers[provider]) · \(model.isEmpty ? "기본 모델" : model)").foregroundStyle(.secondary)
            }
            Text(provider==0 ? "분석할 내용을 확인하세요" : "보낼 내용을 확인하세요").font(.title2.bold())
            Text(provider==0 ? "이 Mac 안에서만 분석하며 외부로 전송되지 않아요. 필요하면 내용을 편집할 수 있어요." : "민감한 내용은 지울 수 있습니다. CLI가 자체 지침을 추가하거나 대화를 저장할 수 있습니다.").foregroundStyle(.secondary)
            if provider==3 { Text("Antigravity 계획 모드에서는 도구로 추가 파일을 읽을 수 있습니다.").foregroundStyle(.orange) }
            TextEditor(text:$draft).font(.body).padding(8).background(.background,in:RoundedRectangle(cornerRadius:10))
            HStack {
                Toggle("완료 알림에 권장 행동 한 줄 표시",isOn:Binding(get:{run.notify},set:run.setNotifications))
                Spacer()
                Button(provider==0 ? "앱 내 분석 실행" : "분석 요청 보내기") {
                    run.send(draft,provider:provider,model:model.trimmingCharacters(in:.whitespacesAndNewlines),label:scope,items:pendingItems)
                    analysis=false
                }.buttonStyle(.borderedProminent).disabled(run.running || draft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }
            if !run.notice.isEmpty {
                HStack(spacing:10) {
                    Text(run.notice).font(.callout).foregroundStyle(.orange)
                    Spacer()
                    Button("알림 설정 열기") {
                        if let url=URL(string:"x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }.controlSize(.small)
                }
            }
            Text("알림에 작업 내용이 보일 수 있습니다. 이 설정은 앱을 종료하면 꺼집니다.").font(.caption).foregroundStyle(.secondary)
        }
    }
    @ViewBuilder var summary:some View {
        if run.running {
            VStack(alignment:.leading,spacing:6) {
                HStack(spacing:8) {
                    ProgressView().controlSize(.small)
                    Text(run.scope).font(.headline)
                    Spacer()
                    if let start=run.startedAt {
                        TimelineView(.periodic(from:start,by:1)) { ctx in
                            Text("\(max(0,Int(ctx.date.timeIntervalSince(start))))초 경과")
                                .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    Button("취소") { run.cancel() }.controlSize(.small)
                }
                Text("\(run.engine) · \(run.stage.isEmpty ? "분석 중" : run.stage) · 창을 닫아도 계속 진행돼요.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(12).background(Color.secondary.opacity(0.08),in:RoundedRectangle(cornerRadius:12))
        } else if !run.error.isEmpty {
            HStack { Text(run.error).foregroundStyle(.orange); Spacer(); Button("다시 검토") { analysis=true }.disabled(draft.isEmpty) }
        } else if let brief=run.result {
            VStack(alignment:.leading,spacing:7) {
                HStack {
                    Label(run.scope,systemImage:"sparkles").font(.caption.bold()).foregroundStyle(.secondary)
                    Spacer()
                    Button("상세 보기") { detail=true }.buttonStyle(.link)
                    Button { run.discard() } label:{ Image(systemName:"xmark") }.buttonStyle(.plain).help("결과 닫기")
                }
                Text(brief.headline).font(.headline).lineLimit(2)
                if !brief.action.isEmpty { Label(brief.action,systemImage:"arrow.right.circle.fill").foregroundStyle(Color.accentColor).lineLimit(2) }
            }.padding(14).background(Color.accentColor.opacity(0.09),in:RoundedRectangle(cornerRadius:12))
            .sheet(isPresented:$detail) {
                VStack(alignment:.leading,spacing:15) {
                    HStack { Text(run.scope).font(.headline); Spacer(); Button("닫기") { detail=false }.keyboardShortcut(.cancelAction) }
                    ScrollView {
                        VStack(alignment:.leading,spacing:14) {
                            Text(brief.headline).font(.title2.bold())
                            Text(brief.action).font(.headline).foregroundStyle(Color.accentColor)
                            Text(brief.detail).lineSpacing(4)
                            Text(brief.usage).font(.caption).foregroundStyle(.secondary)
                        }.frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
                    }
                    if let top=run.items.max(by:{ $0.uncached<$1.uncached }) {
                        Divider()
                        HStack {
                            Text("가장 큰 작업 · \(top.title)").font(.caption).lineLimit(1).foregroundStyle(.secondary)
                            Spacer()
                            Button("작업 상세 보기") {
                                detail=false
                                DispatchQueue.main.async { inspected=top }
                            }.controlSize(.small)
                        }
                    }
                }.padding(24).frame(width:580,height:400)
            }
        }
    }
    func dashboard(_ data:[Usage]) -> some View {
        let candidateCount=min(10,data.lazy.filter{!$0.request.hasPrefix("TokenTrot 분석.")}.count)
        let sum=data.reduce(0){$0+amount($1)}
        let input=data.reduce(0){$0+$1.input}
        let cached=data.reduce(0){$0+$1.cached}
        let daily=Dictionary(grouping:data){Calendar.current.startOfDay(for:$0.date)}.mapValues{$0.reduce(0){$0+amount($1)}}
        let grouped=group==0 ? [:] : Dictionary(grouping:data){u in [u.title,u.project,u.model,u.category,u.session,sources[u.source]][group]}
        let ranking=grouped.mapValues{$0.reduce(0){$0+amount($1)}}.sorted{$0.value>$1.value}
        return VStack(alignment:.leading,spacing:12) {
            HStack {
                Picker("",selection:$days) {
                    Text("오늘").tag(1); Text("7일").tag(7); Text("30일").tag(30); Text("전체").tag(0)
                }.labelsHidden().pickerStyle(.segmented).frame(width:210)
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button { refresh() } label:{Image(systemName:"arrow.clockwise")}.help("새로고침").disabled(busy)
                Button { alertOptions=true } label:{ Label("자동 알림",systemImage:"bell") }
                    .popover(isPresented:$alertOptions) { AlertOptions(alerts:alerts) }
                Button("분석 설정") { setup=true; message="" }.disabled(run.running)
                Menu {
                    Button("이력 삭제",role:.destructive) { confirm=true }.disabled(busy || run.running)
                } label:{ Image(systemName:"ellipsis.circle") }.frame(width:44)
            }
            summary
            HStack(spacing:24) {
                VStack(alignment:.leading,spacing:6) {
                    Picker("",selection:$metric) {
                        Text("새 입력").tag(0); Text("전체").tag(1); Text("출력").tag(2)
                    }.labelsHidden().pickerStyle(.segmented).frame(width:205)
                    Text("\(compact(sum)) 토큰").font(.title.bold()).monospacedDigit().help(sum.formatted())
                    Text(comparison(sum)).font(.caption).foregroundStyle(.secondary)
                }
                Chart(daily.keys.sorted(),id:\.self) { date in
                    BarMark(x:.value("날짜",date,unit:.day),y:.value("토큰",daily[date] ?? 0)).cornerRadius(3)
                }.frame(height:90)
            }
            Text("입력 중 캐시 \(Double(cached)/Double(max(1,input)),format:.percent.precision(.fractionLength(1)))  ·  새 입력은 캐시를 제외한 입력입니다. 전체는 캐시와 출력을 포함합니다.").font(.caption).foregroundStyle(.secondary)
            Divider()
            HStack {
                Picker("",selection:$group) { ForEach(groups.indices,id:\.self) { i in Text(groups[i]).tag(i) } }.labelsHidden().frame(width:105)
                TextField("작업, 프로젝트, 모델 검색",text:$search).textFieldStyle(.roundedBorder)
                Button("상위 작업 \(candidateCount)건 분석") { prepare(data) }.disabled(candidateCount==0 || run.running || busy).buttonStyle(.borderedProminent)
            }
            List {
                if data.isEmpty { Text(busy ? "로그를 읽고 있습니다…" : "표시할 기록이 없습니다.") }
                if group==0 {
                    ForEach(0..<min(data.count,limit),id:\.self) { i in
                        let u=data[i]
                        HStack(spacing:12) {
                            Text("\(i+1)").monospacedDigit().foregroundStyle(.secondary).frame(width:25)
                            VStack(alignment:.leading,spacing:4) {
                                Text(u.title).lineLimit(1).help(u.title)
                                Text("\(u.date.formatted(date:.abbreviated,time:.shortened)) · \(sources[u.source]) · \(u.model)").lineLimit(1).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(compact(amount(u))).font(.headline).monospacedDigit().help("\(measure) \(amount(u).formatted()) 토큰")
                            Button("상세") { inspected=u }.buttonStyle(.bordered)
                            Button("분석") { prepare([u]) }.buttonStyle(.bordered).disabled(run.running || u.request.hasPrefix("TokenTrot 분석."))
                        }.padding(.vertical,5)
                    }
                } else {
                    ForEach(ranking.prefix(limit),id:\.key) { entry in
                        VStack {
                            HStack { Text(entry.key); Spacer(); Text(entry.value.formatted()).monospacedDigit() }
                            ProgressView(value:Double(entry.value),total:Double(max(1,sum)))
                        }
                    }
                }
                if (group==0 ? data.count : ranking.count)>limit { Button("더 보기") { limit+=40 } }
            }.listStyle(.inset)
        }
    }
}
