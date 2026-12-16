import SwiftUI
import Cocoa
import SQLite3

let logRoots = [".gemini/antigravity-cli/conversations",".gemini/antigravity/conversations",".codex/sessions","Library/Application Support/orca/agy-sessions"]
// Read only selected varint and length-delimited fields.
struct Wire {
    var numbers = [Int:Int]()
    var bytes = [Int:Data]()
    init(_ data: Data) {
        var i = 0
        func read() -> Int? {
            var n = 0
            for shift in stride(from:0,to:64,by:7) {
                guard i < data.count else { return nil }
                let b = data[i]
                i += 1
                n |= Int(b & 127) << shift
                if b < 128 { return n }
            }
            return nil
        }
        while let key = read(), key > 0 {
            let id = key >> 3
            switch key & 7 {
            case 0: numbers[id] = read()
            case 2:
                guard let n = read(), n >= 0, n <= data.count-i else { return }
                bytes[id] = data.subdata(in:i..<i+n)
                i += n
            case 1: i += 8
            case 5: i += 4
            default: return
            }
        }
    }
}
func agy(_ path:String, _ start:Int, _ metric:Int, _ record: ((Int,Int,Int,Int,Int,String)->Void)? = nil) -> Int? {
    var db:OpaquePointer?, stmt:OpaquePointer?
    defer { sqlite3_finalize(stmt); sqlite3_close(db) }
    guard sqlite3_open_v2(FileManager.default.fileExists(atPath:path+"-wal") ? path : URL(fileURLWithPath:path).absoluteString+"?immutable=1",&db,SQLITE_OPEN_READONLY | SQLITE_OPEN_URI,nil) == SQLITE_OK else { return nil }
    guard sqlite3_prepare_v2(db,"SELECT data FROM gen_metadata",-1,&stmt,nil)==SQLITE_OK else { return nil }
    var step:OpaquePointer?
    defer { sqlite3_finalize(step) }
    guard sqlite3_prepare_v2(db,"SELECT metadata FROM steps WHERE idx=?",-1,&step,nil)==SQLITE_OK else { return nil }
    func blob(_ s:OpaquePointer?) -> Wire {
        guard let p = sqlite3_column_blob(s,0) else { return Wire(Data()) }
        return Wire(Data(bytes:p,count:Int(sqlite3_column_bytes(s,0))))
    }
    var sum = 0
    while true {
        let rc = sqlite3_step(stmt)
        if rc == SQLITE_DONE { return sum }
        guard rc == SQLITE_ROW else { return nil }
        let row = blob(stmt)
        guard let info = row.bytes[1], let usage = Wire(info).bytes[4],
              let ids = row.bytes[2] else { continue }
        let details = Wire(usage)
        let fields = details.numbers
        guard [2,3,5].allSatisfy({ (0...1_000_000_000).contains(fields[$0] ?? 0) }) else { continue }
        let input = (fields[2] ?? 0) + (fields[5] ?? 0)
        let output = fields[3] ?? 0
        let count = [output,input,input+output][metric]
        var index = 0
        for (i,b) in ids.prefix(5).enumerated() {
            index |= Int(b & 127) << (7*i)
            if b < 128 { break }
        }
        sqlite3_reset(step)
        sqlite3_bind_int64(step,1,Int64(index))
        guard sqlite3_step(step)==SQLITE_ROW, let time = blob(step).bytes[1],
              let stamp = Wire(time).numbers[1] else { continue }
        if stamp >= start {
            sum += count
            record?(index,stamp,input,output,fields[5] ?? 0,Wire(info).bytes[19].flatMap{String(data:$0,encoding:.utf8)} ?? "알 수 없음")
        }
    }
}

typealias Object = [String:Any]
final class Reader {
    let options:Options
    init(_ options:Options = Options()) { self.options=options }
    let fm = FileManager.default
    let home = NSHomeDirectory()
    var cache = [String:(Date,Int)]()
    var offsets = [String:(UInt64,Int,Int)]()
    var day = 0
    func modified(_ p:String) -> Date {
        (try? fm.attributesOfItem(atPath:p)[.modificationDate] as? Date) ?? .distantPast
    }
    func codex(_ p:String) -> Int? {
        guard let file = FileHandle(forReadingAtPath:p) else { return nil }
        defer { try? file.close() }
        var (offset,last,sum) = offsets[p] ?? (0,0,0)
        if file.seekToEndOfFile() < offset { offset=0; last=0; sum=0 }
        file.seek(toFileOffset:offset)
        let data = file.readDataToEndOfFile()
        guard let end = data.lastIndex(of:10) else { return sum }
        let fmt = ISO8601DateFormatter()
        fmt.formatOptions.insert(.withFractionalSeconds)
        for line in data[..<end].split(separator:10) where line.range(of:Data("\"token_count\"".utf8)) != nil {
            guard let obj = try? JSONSerialization.jsonObject(with:line) as? Object,
                  let payload = obj["payload"] as? Object, payload["type"] as? String == "token_count",
                  let info = payload["info"] as? Object, let total = info["total_token_usage"] as? Object,
                  let output = total["output_tokens"] as? Int, let ts = obj["timestamp"] as? String,
                  let date = fmt.date(from:ts) ?? ISO8601DateFormatter().date(from:ts) else { continue }
            let input = total["input_tokens"] as? Int ?? 0
            let n = [output,input,input+output][options.metric]
            if Int(date.timeIntervalSince1970) >= day { sum += n >= last ? n-last : n }
            last=n
        }
        offsets[p]=(offset+UInt64(end+1),last,sum)
        return sum
    }
    func sample() -> [Int] {
        let start = Calendar.current.startOfDay(for:Date())
        if day != Int(start.timeIntervalSince1970) {
            day=Int(start.timeIntervalSince1970)
            cache.removeAll(); offsets.removeAll()
        }
        var totals = [0,0,0,0]
        var seen = Set<String>()
        for (kind,dir) in logRoots.enumerated() {
            guard options.enabled[kind] else { continue }
            let root = home+"/"+dir
            guard let files = fm.enumerator(atPath:root) else { continue }
            for case let name as String in files where name.hasSuffix(kind==2 ? ".jsonl" : ".db") {
                if kind == 3 {
                    let parts = name.split(separator:"/")
                    guard parts.count == 3, parts[1] == "conversations" else { continue }
                }
                let path = root+"/"+name
                var date = modified(path)
                if kind != 2 { date=max(date,modified(path+"-wal")) }
                guard date >= start else { continue }
                if cache[path]?.0 != date, let value = kind==2 ? codex(path) : agy(path,day,options.metric) {
                    cache[path]=(date,value)
                }
                guard let value = cache[path]?.1 else { continue }
                if kind != 2 && !seen.insert((name as NSString).lastPathComponent).inserted { continue }
                totals[kind] += value
            }
        }
        return totals
    }
}

func horse(_ frame:Int) -> NSImage {
    let image = NSImage(size:NSSize(width:27,height:19),flipped:false) { _ in
        NSColor.black.set()
        let lift:CGFloat = [0,1,0.6,0,-0.5,-0.4,0,0.5,0.9][frame]
        func p(_ x:CGFloat,_ y:CGFloat) -> NSPoint { NSPoint(x:x,y:y+lift) }
        // Each pair of points describes a knee or hock, then a hoof.
        let strides:[[CGFloat]] = [
            [6,5,5.5,1, 10,5,12,1, 15,5,14,1, 18,5,18.5,1],
            [5,5,1,4, 8,4,4,2, 19,5,22,2, 21,6,25,6],
            [5,5,2,3, 8,4,6,1, 18,5,20,1, 21,6,24,4],
            [6,5,4,2, 9,4,10,1, 16,5,16,1, 20,5,22,1],
            [7,5,7,1, 10,5,12,2, 15,5,14,2, 18,5,18,1],
            [8,5,10,1, 11,5,13,2, 18,5,15,4, 18,4,16,1],
            [8,5,11,2, 11,5,14,1, 20,6,18,4, 17,5,15,3],
            [8,5,10,1, 11,4,12,1, 20,7,22,4, 18,5,15,4],
            [6,5,4,1, 9,4,8,1, 21,7,25,5, 19,5,18,2]
        ]
        let pose=strides[frame]
        for (i,x) in [8.0,10,16,17.5].enumerated() {
            let j=i*4
            let leg=NSBezierPath()
            leg.move(to:p(x,9))
            leg.line(to:p(pose[j],pose[j+1]))
            leg.line(to:NSPoint(x:pose[j+2],y:pose[j+3]))
            leg.lineWidth=1.45
            leg.lineJoinStyle = .round
            leg.lineCapStyle = .round
            leg.stroke()
        }
        let body=NSBezierPath()
        func line(_ x:CGFloat,_ y:CGFloat) { body.line(to:p(x,y)) }
        func curve(_ a:CGFloat,_ b:CGFloat,_ c:CGFloat,_ d:CGFloat,_ x:CGFloat,_ y:CGFloat) {
            body.curve(to:p(x,y),controlPoint1:p(a,b),controlPoint2:p(c,d))
        }
        body.move(to:p(7,11))
        if frame==0 {
            curve(3,12,5,6,1,4)
            curve(6,4,4,9,7,9)
        } else {
            curve(4,13,3,10+lift,0.3,11+lift)
            curve(2,7,5,11,7,9)
        }
        curve(6,7,8,5,11,7)
        curve(14,6,18,5,19,9)
        line(21,12)
        line(24.6,10.6)
        curve(25.6,10.5,26.4,12,25.6,12.8)
        line(22,16); line(22.2,18); line(20,16.4)
        curve(17,16.7,16,14,13,14)
        line(16,13.4); line(12.5,12); line(15,12)
        curve(13,10,9,14,7,11)
        body.close()
        body.fill()
        NSGraphicsContext.current?.cgContext.clear(CGRect(x:21.1,y:13.8+lift,width:1,height:1))
        return true
    }
    image.isTemplate=true
    return image
}

final class Meter:NSObject {
    let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    let prefs=Preferences()
    lazy var insights=Insights(prefs:prefs)
    @objc func showHistory() { insights.open() }
    lazy var reader=Reader(prefs.options)
    var polling:Timer?
    lazy var window:NSWindow = {
        let panel = NSWindow(contentViewController:NSHostingController(rootView:SettingsView(prefs:prefs)))
        panel.title="TokenTrot 설정"
        panel.styleMask=[.titled,.closable]
        panel.isReleasedWhenClosed=false
        panel.center()
        return panel
    }()
    @objc func showSettings() {
        NSApp.activate(ignoringOtherApps:true)
        window.makeKeyAndOrderFront(nil)
    }
    func configure() {
        polling?.invalidate()
        timer?.invalidate()
        timer=nil
        item.button?.image=frames[0]
        if reader.options.enabled != prefs.options.enabled || reader.options.metric != prefs.options.metric {
            history.removeAll()
            reader=Reader(prefs.options)
        }
        poll()
        polling=Timer.scheduledTimer(withTimeInterval:Double(prefs.options.interval),repeats:true) { [weak self] _ in self?.poll() }
    }
    let frames=(0...8).map(horse)
    var history=[(Date,Int)]()
    var speed=0.0
    var phase=0.0
    var busy=false
    var timer:Timer?
    let rows = (0..<7).map { _ in NSMenuItem() }
    func start() {
        let menu=NSMenu()
        for (i,row) in rows.enumerated() {
            if i==1 || i==5 { menu.addItem(.separator()) }
            menu.addItem(row)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle:"사용 이력 및 AI 분석…",action:#selector(showHistory),keyEquivalent:"h").target=self
        menu.addItem(withTitle:"설정…",action:#selector(showSettings),keyEquivalent:",").target=self
        menu.addItem(withTitle:"TokenTrot 종료",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        item.menu=menu
        item.button?.imagePosition = .imageLeading
        item.button?.font = .monospacedDigitSystemFont(ofSize:12,weight:.medium)
        item.button?.image=frames[0]
        rows[0].title="오늘 출력량 확인 중…"
        prefs.changed = { [weak self] in self?.insights.checkSources(); self?.configure() }
        configure()
    }
    func poll() {
        guard !busy else { return }
        busy=true
        let current=reader
        DispatchQueue.global(qos:.utility).async {
            let values=current.sample()
            DispatchQueue.main.async {
                self.busy=false
                guard current === self.reader else { self.poll(); return }
                self.update(values)
            }
        }
    }
    func update(_ v:[Int]) {
        let o=prefs.options
        let seconds=Double(o.window)
        let now=Date(), total=v.reduce(0,+)
        history.removeAll { now.timeIntervalSince($0.0)>seconds+0.5 || $0.1>total }
        history.append((now,total))
        speed=Double(total-history[0].1)/seconds
        if speed>0 && o.motion>0 && timer==nil {
            timer=Timer.scheduledTimer(withTimeInterval:0.04/o.motion,repeats:true) { _ in
                self.phase += min(1,0.22+sqrt(self.speed)/12)
                self.item.button?.image=self.frames[1+Int(self.phase)%(self.frames.count-1)]
            }
        } else if speed==0 {
            timer?.invalidate(); timer=nil
            item.button?.image=frames[0]
        }
        let rate=String(format:"%.1f",speed)
        let amount=total<10000 ? total.formatted() : String(format:"%.1fk",Double(total)/1000)
        let perSecond="\(rate) t/s"
        let label=[speed>0 ? perSecond : amount,amount,perSecond,amount+" · "+perSecond,""][o.format]
        item.button?.title = label.isEmpty ? "" : " "+label
        let heading=o.enabled.contains(true) ? "오늘 \(metrics[o.metric])  ·  \(total.formatted()) 토큰" : "설정에서 집계 대상을 선택하세요"
        let average="최근 \(o.window)초 평균    \(rate) 토큰/초"
        rows[0].title=heading
        for (row,i) in [3,0,1,2].enumerated() {
            rows[row+1].title=sources[i]+"    "+(o.enabled[i] ? v[i].formatted() : "끔")
        }
        rows[5].title=average
        rows[6].title=["추론 포함","캐시 읽기 포함","입력 + 출력"][o.metric]+"  ·  로컬 기록 기준"
        item.button?.toolTip=heading+"\n"+average
    }
}
#if !HISTORY_TEST
@main
struct TokenTrot {
    static func migrateLegacyDefaults() {
        let d=UserDefaults.standard
        guard !d.bool(forKey:"migratedFromLocal") else { return }
        if let old=UserDefaults(suiteName:"local.sunmoo.TokenTrot") {
            for key in ["options","advisor","advisorModel","setupDone","digestHours","spikeAlerts","alertSchedule"] {
                if d.object(forKey:key) == nil, let value=old.object(forKey:key) { d.set(value,forKey:key) }
            }
        }
        d.set(true,forKey:"migratedFromLocal")
    }
    static func main() {
        migrateLegacyDefaults()
        if CommandLine.arguments.contains("--check") { print(Reader(.load()).sample()); return }
        let app=NSApplication.shared
        app.setActivationPolicy(.accessory)
        let meter=Meter()
        meter.start()
        meter.insights.alerts.restart()
        if CommandLine.arguments.contains("--test-notification") {
            meter.insights.alerts.testNotification()
        }
        if CommandLine.arguments.contains("--history") || (!UserDefaults.standard.bool(forKey:"setupDone") && !CommandLine.arguments.contains("--settings")) {
            DispatchQueue.main.async { meter.showHistory() }
        } else if CommandLine.arguments.contains("--settings") {
            DispatchQueue.main.async { meter.showSettings() }
        }
        withExtendedLifetime(meter) { app.run() }
    }
}

#endif
