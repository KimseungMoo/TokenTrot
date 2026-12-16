import SwiftUI
import ServiceManagement

let sources = ["agy CLI · 직접 실행","Antigravity","Codex","Orca · agy"]
let metrics = ["출력","입력","전체"]
let formats = ["자동 전환","오늘 누계","초당 토큰","누계와 속도","말만 표시"]

struct Options: Codable, Equatable {
    var enabled = [true,true,true,true]
    var metric = 0
    var interval = 2
    var window = 10
    var motion = 1.0
    var format = 0

    static func load(_ defaults:UserDefaults = .standard) -> Options {
        guard let data = defaults.data(forKey:"options"),
              let o = try? JSONDecoder().decode(Options.self,from:data),
              o.enabled.count == sources.count, metrics.indices.contains(o.metric),
              formats.indices.contains(o.format), [1,2,5].contains(o.interval),
              [10,30,60].contains(o.window), [0,0.5,1,2].contains(o.motion)
        else { return Options() }
        return o
    }
    func save(_ defaults:UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(self),forKey:"options")
    }
}

final class Preferences: ObservableObject {
    var changed: () -> Void = {}
    @Published var options = Options.load() {
        didSet { options.save(); changed() }
    }
}

struct SettingsView: View {
    @ObservedObject var prefs: Preferences
    @State private var status = SMAppService.mainApp.status
    @State private var failure = ""

    var body: some View {
        Form {
            Section("집계 대상") {
                ForEach([3,0,1,2], id: \.self) { i in
                    Toggle(sources[i], isOn: $prefs.options.enabled[i])
                }
            }
            Section {
                Picker("토큰 기준", selection:$prefs.options.metric) {
                    ForEach(metrics.indices,id: \.self) { Text(metrics[$0]).tag($0) }
                }.pickerStyle(.segmented)
                Picker("갱신 주기",selection:$prefs.options.interval) {
                    ForEach([1,2,5], id: \.self) { Text("\($0)초").tag($0) }
                }
                Picker("평균 구간",selection:$prefs.options.window) {
                    ForEach([10,30,60], id: \.self) { Text("\($0)초").tag($0) }
                }
            } footer: {
                Text("입력에는 캐시 읽기, 출력에는 추론이 포함됩니다.")
            }
            Section("메뉴 막대") {
                Picker("표시 형식",selection:$prefs.options.format) {
                    ForEach(formats.indices,id: \.self) { Text(formats[$0]).tag($0) }
                }
                Picker("말 애니메이션",selection:$prefs.options.motion) {
                    Text("끄기").tag(0.0)
                    Text("느리게").tag(0.5)
                    Text("보통").tag(1.0)
                    Text("빠르게").tag(2.0)
                }
            }
            Section {
                Toggle("로그인 시 TokenTrot 실행",isOn: Binding(get:{
                    status == .enabled || status == .requiresApproval
                },set:{ on in
                    failure=""
                    do {
                        if on { try SMAppService.mainApp.register() }
                        else { try SMAppService.mainApp.unregister() }
                    } catch { failure=error.localizedDescription }
                    status=SMAppService.mainApp.status
                }))
                if status == .requiresApproval {
                    Button("시스템 설정에서 로그인 항목 허용") {
                        SMAppService.openSystemSettingsLoginItems()
                    }
                }
                if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
            }
        }.formStyle(.grouped).frame(width:430,height:580)
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in
            status=SMAppService.mainApp.status
        }
    }
}
