import SwiftUI
import Charts

final class Insights {
    let prefs:Preferences
    init(prefs:Preferences) { self.prefs=prefs }
    var window:NSWindow?
    func open() {
        if window == nil {
            let w=NSWindow(contentViewController:NSHostingController(rootView:HistoryView(prefs:prefs)))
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

private let historyQueue=DispatchQueue(label:"local.sunmoo.TokenTrot.history",qos:.utility)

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
    @State var analyzing=false
    @State var confirm=false
    @State var message=""
    @State var secret=""
    @State var draft=""
    @State var report=""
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
        let previous=matching.filter{$0.date>=start && $0.date<=end}.reduce(0){$0+$1.total}
        guard previous>0 else { return "이전 기간 기록 없음" }
        let difference=Double(sum-previous)/Double(previous)
        return "직전 동기간 대비 " + (difference>0 ? "+" : "") + difference.formatted(.percent.precision(.fractionLength(1)))
    }
    var selected:[Usage] {
        let cal=Calendar.current
        let start=cal.date(byAdding:.day,value:1-days,to:cal.startOfDay(for:Date()))!
        return matching.filter { days==0 || $0.date>=start }.sorted{$0.total>$1.total}
    }
    func refresh(clear:Bool=false) {
        guard !busy,done else { return }
        busy=true; message=""
        let flags=prefs.options.enabled
        historyQueue.async {
            do {
                let (data,errors)=try HistoryStore().load(flags,clear:clear)
                DispatchQueue.main.async {
                    rows=data; busy=false
                    message=clear ? "삭제했습니다. 새로고침하면 원본 로그를 다시 읽습니다." : errors>0 ? "\(errors)개 파일 읽기 실패" : ""
                }
            } catch { DispatchQueue.main.async { busy=false; message="이력 데이터베이스를 읽을 수 없습니다." } }
        }
    }
    var body:some View {
        VStack(spacing:14) {
            if setup || !done { connection }
            else if analysis { review }
            else { dashboard(selected) }
            if !message.isEmpty { Text(message).foregroundStyle(.secondary).textSelection(.enabled) }
        }.padding(22).frame(minWidth:780,minHeight:600)
        .onAppear { refresh() }
        .onReceive(NotificationCenter.default.publisher(for:.refreshHistory)) { _ in refresh() }
        .onChange(of:prefs.options.enabled) { _ in draft=""; report=""; refresh() }
        .alert("저장한 이력을 삭제할까요?",isPresented:$confirm) {
            Button("삭제",role:.destructive) { rows=[]; draft=""; report=""; refresh(clear:true) }
            Button("취소",role:.cancel) {}
        } message: { Text("원본 로그는 유지됩니다. 이력 창을 다시 열면 다시 집계합니다.") }
    }
    var connection:some View {
        VStack(alignment:.leading,spacing:18) {
            Image(systemName:"chart.bar.xaxis").font(.largeTitle).foregroundStyle(.blue)
            Text("사용 이력과 AI 연결").font(.title.bold())
            Text("이력 창을 열면 활성화한 서비스의 기존 로그에서 토큰 수, 요청 첫 줄 일부(최대 120자), 도구 이름·횟수, 모델과 프로젝트명을 이 Mac에 저장합니다. 민감한 내용이 포함될 수 있습니다.")
            Picker("분석 방법",selection:$provider) {
                ForEach(Advisor.providers.indices,id:\.self) { i in Text(Advisor.providers[i]).tag(i) }
            }.onChange(of:provider) { _ in model=""; secret=""; message="" }
            if provider>0 {
                Text(provider==4 ? "로컬 Codex CLI가 필요합니다. 키는 macOS 키체인에 보관하며 API 사용료가 발생합니다." : "해당 CLI에 먼저 로그인하세요. 분석 시 선택한 서비스에 데이터가 전송되고 사용량이 차감됩니다.")
                TextField("모델 이름 (비우면 CLI 기본값)",text:$model)
                if provider==4 { SecureField("OpenAI API 키 (저장한 키 사용 시 비워 두세요)",text:$secret) }
            }
            Text("분석은 전송 버튼을 누를 때만 실행합니다. 연결하지 않아도 이력을 확인할 수 있습니다.").foregroundStyle(.secondary)
            HStack {
                Button("저장한 키 삭제") { do { try Advisor.save(""); secret=""; message="저장한 키를 삭제했습니다." } catch { message=error.localizedDescription } }
                Spacer()
                Button("연결 건너뛰기") { provider=0; finish() }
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
        done=true; setup=false; message=""; secret=""; report=""; draft=""
        DispatchQueue.main.async { refresh() }
    }
    func prepare(_ data:[Usage]) {
        if provider==0 { setup=true; return }
        let candidates=data.filter{ !$0.request.hasPrefix("TokenTrot 분석.") }
        guard !candidates.isEmpty else { message="이전 분석 요청은 재분석에서 제외합니다."; return }
        draft=candidates.prefix(10).enumerated().map { n,u in
            "\(n+1). \(sources[u.source]) · \(u.model) · \(u.title)\n입력 \(u.input) (캐시 \(u.cached)) · 출력 \(u.output) · \(u.calls)"
        }.joined(separator:"\n\n")
        report=""; message=""; analysis=true
    }
    var review:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Button("‹ 이력") { analysis=false }.disabled(analyzing)
                Text("\(Advisor.providers[provider]) · \(model.isEmpty ? "기본 모델" : model)").bold()
                Spacer()
                Button("분석 요청 보내기") {
                    let text=draft, p=provider, m=model.trimmingCharacters(in:.whitespacesAndNewlines)
                    analyzing=true; report=""
                    DispatchQueue.global().async {
                        let result:String
                        do { result=try Advisor.analyze(text,provider:p,model:m) } catch { result=error.localizedDescription }
                        DispatchQueue.main.async { report=result; analyzing=false }
                    }
                }.buttonStyle(.borderedProminent).disabled(analyzing || draft.isEmpty || provider==0)
            }
            Text("아래 내용을 검토하고 민감한 부분을 지우세요. CLI가 자체 지침을 추가하거나 대화를 저장할 수 있습니다.").foregroundStyle(.secondary)
            if provider==3 { Text("Antigravity 계획 모드에서는 도구로 추가 파일을 읽을 수 있습니다.").foregroundStyle(.orange) }
            TextEditor(text:$draft).font(.body.monospaced()).frame(maxHeight:report.isEmpty ? .infinity : 150).disabled(analyzing)
            if analyzing { ProgressView("분석 중…") }
            if !report.isEmpty { ScrollView { Text(report).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) } }
        }
    }
    func dashboard(_ data:[Usage]) -> some View {
        let sum=data.reduce(0){$0+$1.total}
        let daily=Dictionary(grouping:data){Calendar.current.startOfDay(for:$0.date)}.mapValues{$0.reduce(0){$0+$1.total}}
        let grouped=Dictionary(grouping:data){u in [u.title,u.project,u.model,u.category,u.session,sources[u.source]][group]}
        let ranking=grouped.mapValues{$0.reduce(0){$0+$1.total}}.sorted{$0.value>$1.value}
        return VStack(alignment:.leading,spacing:12) {
            HStack {
                Picker("",selection:$days) {
                    Text("오늘").tag(1); Text("7일").tag(7); Text("30일").tag(30); Text("전체").tag(0)
                }.labelsHidden().pickerStyle(.segmented).frame(width:230)
                Spacer()
                if busy { ProgressView().controlSize(.small) }
                Button("새로고침") { refresh() }.disabled(busy)
                Button("AI 연결") { setup=true; message="" }
                Button("이력 삭제") { confirm=true }.disabled(busy)
            }
            HStack(alignment:.firstTextBaseline) {
                Text("\(sum.formatted()) 토큰").font(.largeTitle.bold()).monospacedDigit()
                Text(comparison(sum)).foregroundStyle(.secondary)
            }
            Text("입력 \(data.reduce(0){$0+$1.input}.formatted())  ·  캐시 포함 \(data.reduce(0){$0+$1.cached}.formatted())  ·  출력 \(data.reduce(0){$0+$1.output}.formatted())  ·  \(Set(data.map(\.session)).count)개 세션").foregroundStyle(.secondary)
            Chart(daily.keys.sorted(),id:\.self) { date in
                BarMark(x:.value("날짜",date,unit:.day),y:.value("토큰",daily[date] ?? 0)).cornerRadius(3)
            }.frame(height:115)
            HStack {
                Picker("",selection:$group) { ForEach(groups.indices,id:\.self) { i in Text(groups[i]).tag(i) } }.labelsHidden().frame(width:120)
                TextField("요청, 프로젝트, 모델, 세션 검색",text:$search)
                Button("상위 작업 10건 분석") { prepare(data) }.disabled(data.isEmpty).buttonStyle(.borderedProminent)
                if !report.isEmpty { Button("결과 보기") { analysis=true } }
            }
            Text("요청별 추정치 · 반복 호출은 검토 후보입니다. 캐시와 추론은 각각 입력과 출력에 포함됩니다.").font(.caption).foregroundStyle(.secondary)
            List {
                if data.isEmpty { Text(busy ? "기존 로그를 읽고 있습니다…" : "표시할 기록이 없습니다.") }
                if group==0 {
                    ForEach(0..<min(data.count,limit),id:\.self) { i in
                        let u=data[i]
                        HStack {
                            VStack(alignment:.leading,spacing:4) {
                                Text(u.title).lineLimit(1).help(u.title)
                                Text("\(u.date.formatted()) · \(sources[u.source]) · \(u.project) · \(u.model) · \(u.session)").font(.caption).foregroundStyle(.secondary)
                                if !u.signal.isEmpty { Text(u.signal).font(.caption).foregroundStyle(.orange) }
                            }
                            Spacer()
                            VStack(alignment:.trailing) {
                                Text(u.total.formatted()).bold()
                                Text("입력 \(u.input.formatted()) · 출력 \(u.output.formatted())").font(.caption)
                            }.monospacedDigit()
                            Button("분석") { prepare([u]) }.buttonStyle(.bordered)
                        }.padding(.vertical,4).help(u.calls)
                    }
                } else {
                    ForEach(ranking.prefix(limit),id:\.key) { entry in
                        HStack { Text(entry.key); Spacer(); Text(entry.value.formatted()).monospacedDigit() }
                        ProgressView(value:Double(entry.value),total:Double(max(1,sum)))
                    }
                }
                if (group==0 ? data.count : ranking.count)>limit { Button("더 보기") { limit+=40 } }
            }.listStyle(.inset)
        }
    }
}
