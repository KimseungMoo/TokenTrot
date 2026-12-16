import Cocoa
import SQLite3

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
func agy(_ path:String, _ start:Int) -> Int? {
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
              let count = Wire(usage).numbers[3], let ids = row.bytes[2] else { continue }
        var index = 0
        for (i,b) in ids.prefix(5).enumerated() {
            index |= Int(b & 127) << (7*i)
            if b < 128 { break }
        }
        sqlite3_reset(step)
        sqlite3_bind_int64(step,1,Int64(index))
        guard sqlite3_step(step)==SQLITE_ROW, let time = blob(step).bytes[1],
              let stamp = Wire(time).numbers[1] else { continue }
        if stamp >= start { sum += count }
    }
}

typealias Object = [String:Any]
final class Reader {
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
                  let n = total["output_tokens"] as? Int, let ts = obj["timestamp"] as? String,
                  let date = fmt.date(from:ts) ?? ISO8601DateFormatter().date(from:ts) else { continue }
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
        for (kind,dir) in [".gemini/antigravity-cli/conversations",".gemini/antigravity/conversations",".codex/sessions","Library/Application Support/orca/agy-sessions"].enumerated() {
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
                if cache[path]?.0 != date, let value = kind==2 ? codex(path) : agy(path,day) {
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
        NSColor.black.setFill()
        let y = frame == 2 ? 1 : 0
        func rect(_ x:Int,_ h:Int,_ w:Int,_ z:Int) {
            NSRect(x:x,y:h+y,width:w,height:z).fill()
        }
        rect(6,7,13,6); rect(8,6,8,1)
        rect(16,10,5,5); rect(18,14,5,2); rect(18,16,1,2)
        rect(21,12,4,2); rect(23,11,2,1)
        rect(15,13,2,1); rect(14,12,2,1)
        for i in 0..<5 { rect(5-i,11-i*(frame==0 ? 1:0),1,2) }
        let poses = [[-1,1,0,2],[-4,-2,2,5],[-5,0,-2,4],[0,3,-4,0],[3,-2,-3,3]]
        for (j,x) in [7,10,15,17].enumerated() {
            let dx = poses[frame][j]
            let length = frame==0 ? 6 : 6-abs(dx)/2
            for i in 0...length { rect(x+dx*i/length,7-i,2,1) }
        }
        return true
    }
    image.isTemplate=true
    return image
}

final class Meter:NSObject {
    let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
    let reader=Reader()
    let frames=(0...4).map(horse)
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
        menu.addItem(withTitle:"TokenTrot 종료",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        item.menu=menu
        item.button?.imagePosition = .imageLeading
        item.button?.font = .monospacedDigitSystemFont(ofSize:12,weight:.medium)
        item.button?.image=frames[0]
        rows[0].title="오늘 출력량 확인 중…"
        poll()
        Timer.scheduledTimer(withTimeInterval:2,repeats:true) { _ in self.poll() }
    }
    func poll() {
        guard !busy else { return }
        busy=true
        DispatchQueue.global(qos:.utility).async {
            let values=self.reader.sample()
            DispatchQueue.main.async {
                self.busy=false
                self.update(values)
            }
        }
    }
    func update(_ v:[Int]) {
        let now=Date(), total=v.reduce(0,+)
        history.removeAll { now.timeIntervalSince($0.0)>10.8 || $0.1>total }
        history.append((now,total))
        speed=Double(total-history[0].1)/10
        if speed>0 && timer==nil {
            timer=Timer.scheduledTimer(withTimeInterval:0.08,repeats:true) { _ in
                self.phase += min(1,0.22+sqrt(self.speed)/12)
                self.item.button?.image=self.frames[1+Int(self.phase)%4]
            }
        } else if speed==0 {
            timer?.invalidate(); timer=nil
            item.button?.image=frames[0]
        }
        let rate=String(format:"%.1f",speed)
        let amount=total<10000 ? total.formatted() : String(format:"%.1fk",Double(total)/1000)
        item.button?.title = speed>0 ? " \(rate) t/s" : " "+amount
        let titles=["오늘 출력  ·  \(total.formatted()) 토큰","Orca · agy    \(v[3].formatted())","agy CLI · 직접 실행    \(v[0].formatted())","Antigravity    \(v[1].formatted())","Codex    \(v[2].formatted())","최근 10초 평균    \(rate) 토큰/초","추론 포함  ·  로컬 기록 기준"]
        for (row,title) in zip(rows,titles) { row.title=title }
        item.button?.toolTip=titles[0]+"\n"+titles[4]
    }
}
if CommandLine.arguments.contains("--check") { print(Reader().sample()); exit(0) }
let app=NSApplication.shared
app.setActivationPolicy(.accessory)
let meter=Meter()
meter.start()
app.run()
