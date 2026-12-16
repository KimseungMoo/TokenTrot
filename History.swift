import Foundation
import SQLite3
import CryptoKit

struct Usage: Codable {
    var date: Date
    var source: Int
    var session: String
    var project = "미분류"
    var model = "알 수 없음"
    var request = ""
    var input = 0, output = 0, cached = 0
    var tools = [String:Int]()
    var total: Int { input + output }
    var uncached: Int { max(0,input-cached) }
    var validTools:[String:Int] {
        tools.filter { name,_ in
            !["true","false","null"].contains(name.lowercased()) &&
            name.range(of:#"^[A-Za-z_][A-Za-z0-9_.-]{0,59}$"#,options:.regularExpression) != nil
        }
    }
    var title: String { request.isEmpty ? "세션 \(session)" : request }
    var category: String {
        if request.hasPrefix("TokenTrot 분석.") { return "AI 분석" }
        let s = request.lowercased()
        for (label,words) in [("문서",["문서","readme","가이드"]),("디버깅",["오류","bug","fix","수정","에러"]),("검토",["리뷰","review","검토"]),("조사",["조사","검색","분석","search"]),("개발",["구현","추가","개발","기능","build"])] {
            if words.contains(where:s.contains) { return label }
        }
        return "기타"
    }
    var calls: String { validTools.keys.sorted().map { "\($0) ×\(tools[$0]!)" }.joined(separator:", ") }
    var signal: String {
        if let top=validTools.max(by:{$0.value<$1.value}), top.value>=5 { return "\(top.key) \(top.value)회 · 반복 여부 확인" }
        if input-cached > max(10000,output*10) { return "비캐시 입력 비중 높음 · 문맥 범위 확인" }
        return ""
    }
}

func excerpt(_ raw:String) -> String {
    let line = String(raw.prefix(1500)).components(separatedBy:"```")[0]
        .split(whereSeparator:\.isNewline).first.map(String.init) ?? ""
    if line.hasPrefix("<") || line.hasPrefix("# AGENTS") || line.hasPrefix("{") { return "" }
    return String(line.replacingOccurrences(of:#"(?i)(?:\S*(?:password|secret|token|api[_-]?key|비밀번호)\s*[:=]\s*.*|(?:sk-|ghp_|github_pat_)\S+|[\w+/=-]{32,}|/Users/\S+|\S+@\S+)"#,with:"[비공개]",options:.regularExpression).prefix(120))
}

func codexHistory(_ path:String, _ id:String) throws -> [Usage] {
    let data=try Data(contentsOf:URL(fileURLWithPath:path),options:.mappedIfSafe)
    var rows=[Usage](), previous=[0,0,0]
    var model="알 수 없음", project="미분류", request="", tools=[String:Int]()
    var fresh=true
    let iso=ISO8601DateFormatter(), fractional=ISO8601DateFormatter()
    fractional.formatOptions.insert(.withFractionalSeconds)
    for line in data.split(separator:10) {
        guard line.prefix(250).range(of:Data("response_item".utf8)) == nil || line.prefix(500).range(of:Data("function_call\"".utf8)) != nil || line.prefix(500).range(of:Data("\"user\"".utf8)) != nil || line.prefix(500).range(of:Data("custom_tool_call\"".utf8)) != nil,
              let obj=try? JSONSerialization.jsonObject(with:line) as? Object, let p=obj["payload"] as? Object else { continue }
        switch obj["type"] as? String {
        case "session_meta","turn_context":
            if let dir=p["cwd"] as? String { project=(dir as NSString).lastPathComponent }
            if let m=p["model"] as? String { model=m }
        case "response_item":
            if p["role"] as? String=="user", let parts=p["content"] as? [Object],
               let text=parts.compactMap({$0["text"] as? String}).last {
                request=excerpt(text); fresh=true; tools=[:]
            }
            if ["function_call","custom_tool_call"].contains(p["type"] as? String ?? ""),let name=p["name"] as? String { tools[String(name.prefix(60)),default:0]+=1 }
        case "event_msg":
            if p["type"] as? String == "user_message" {
                request=excerpt(p["message"] as? String ?? ""); fresh=true; tools=[:]
            }
            guard p["type"] as? String == "token_count", let info=p["info"] as? Object,
                  let u=info["total_token_usage"] as? Object, let stamp=obj["timestamp"] as? String,
                  let date=fractional.date(from:stamp) ?? iso.date(from:stamp),
                  let input=u["input_tokens"] as? Int, let output=u["output_tokens"] as? Int else { continue }
            let now=[input,output,u["cached_input_tokens"] as? Int ?? 0]
            guard now.allSatisfy({ (0...1_000_000_000_000).contains($0) }) else { continue }
            let delta=zip(now,previous).map { $0 >= $1 ? $0-$1 : $0 }
            previous=now
            guard delta[0]+delta[1]>0 else { continue }
            if fresh || rows.last.map({ $0.model != model || !Calendar.current.isDate($0.date,inSameDayAs:date) }) != false {
                rows.append(Usage(date:date,source:2,session:id,project:project,model:model,request:request))
                fresh=false
            }
            let i=rows.count-1
            rows[i].input+=delta[0]; rows[i].output+=delta[1]; rows[i].cached+=min(delta[0],delta[2])
            for (k,v) in tools { rows[i].tools[k,default:0]+=v }
            tools=[:]
        default: break
        }
    }
    return rows
}

enum HistoryError:Error { case database }
func agyHistory(_ path:String, _ id:String, _ source:Int) throws -> [Usage] {
    var db:OpaquePointer?, step:OpaquePointer?
    defer { sqlite3_finalize(step); sqlite3_close(db) }
    let url=FileManager.default.fileExists(atPath:path+"-wal") ? path : URL(fileURLWithPath:path).absoluteString+"?immutable=1"
    guard sqlite3_open_v2(url,&db,SQLITE_OPEN_READONLY|SQLITE_OPEN_URI,nil)==SQLITE_OK,
          sqlite3_prepare_v2(db,"SELECT idx,step_type,step_payload FROM steps WHERE step_type IN (14,132) ORDER BY idx",-1,&step,nil)==SQLITE_OK else { throw HistoryError.database }
    var markers=[(Int,String?,String?)]()
    while true {
        let rc=sqlite3_step(step)
        if rc==SQLITE_DONE { break }
        guard rc==SQLITE_ROW else { throw HistoryError.database }
        guard let ptr=sqlite3_column_blob(step,2) else { continue }
        let w=Wire(Data(bytes:ptr,count:Int(sqlite3_column_bytes(step,2))))
        let idx=Int(sqlite3_column_int64(step,0))
        if sqlite3_column_int(step,1)==14 {
            let text=w.bytes[19].flatMap{ Wire($0).bytes[2] }.flatMap{String(data:$0,encoding:.utf8)} ?? ""
            markers.append((idx,excerpt(text),nil))
        } else if let call=w.bytes[140].flatMap({Wire($0).bytes[1]}),let name=Wire(call).bytes[2].flatMap({String(data:$0,encoding:.utf8)}),name.range(of:#"^[A-Za-z_][A-Za-z0-9_.-]{0,59}$"#,options:.regularExpression) != nil, !["true","false","null"].contains(name.lowercased()) {
            markers.append((idx,nil,name))
        }
    }
    var events=[(Int,Int,Int,Int,Int,String)]()
    guard agy(path,0,0,{ index,time,input,output,cache,model in
        events.append((index,time,input,output,cache,model))
    }) != nil else { throw HistoryError.database }
    var rows=[Usage](), cursor=0, request="", tools=[String:Int]()
    for (index,time,input,output,cache,model) in events.sorted(by:{$0.0<$1.0}) {
        var fresh=rows.isEmpty
        while cursor<markers.count && markers[cursor].0<=index {
            let (_,prompt,name)=markers[cursor]; cursor+=1
            if let prompt { request=prompt; fresh=true; tools=[:] }
            if let name { tools[name,default:0]+=1 }
        }
        let date=Date(timeIntervalSince1970:Double(time))
        if fresh || rows.last.map({ $0.model != model || !Calendar.current.isDate($0.date,inSameDayAs:date) }) != false {
            rows.append(Usage(date:date,source:source,session:id,model:model,request:request))
        }
        let i=rows.count-1
        rows[i].input+=input; rows[i].output+=output; rows[i].cached+=cache
        for (k,v) in tools { rows[i].tools[k,default:0]+=v }
        tools=[:]
    }
    return rows
}

struct HistoryStore {
    var root=URL(fileURLWithPath:NSHomeDirectory())
    var file:URL { root.appendingPathComponent("Library/Application Support/TokenTrot/history.sqlite") }
    func load(_ enabled:[Bool], clear:Bool=false, numericOnly:Bool=false) throws -> ([Usage],Int) {
        let fm=FileManager.default
        try fm.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        var db:OpaquePointer?, get:OpaquePointer?, put:OpaquePointer?
        defer { sqlite3_finalize(get); sqlite3_finalize(put); sqlite3_close(db) }
        let table=numericOnly ? "pulse" : "history"
        guard sqlite3_open(file.path,&db)==SQLITE_OK,
              sqlite3_exec(db,"CREATE TABLE IF NOT EXISTS \(table)(id TEXT PRIMARY KEY, stamp TEXT, records BLOB)",nil,nil,nil)==SQLITE_OK else { throw HistoryError.database }
        if clear {
            guard sqlite3_exec(db,"PRAGMA secure_delete=ON; DELETE FROM history; DROP TABLE IF EXISTS pulse; VACUUM",nil,nil,nil)==SQLITE_OK else { throw HistoryError.database }
            return ([],0)
        }
        guard sqlite3_prepare_v2(db,"SELECT stamp FROM \(table) WHERE id=?",-1,&get,nil)==SQLITE_OK,
              sqlite3_prepare_v2(db,"INSERT OR REPLACE INTO \(table) VALUES(?,?,?)",-1,&put,nil)==SQLITE_OK else { throw HistoryError.database }
        let copy=unsafeBitCast(-1,to:sqlite3_destructor_type.self)
        var seen=Set<String>(), failures=0
        for (kind,dir) in logRoots.enumerated() where enabled[kind] {
            let base=root.appendingPathComponent(dir)
            guard let files=fm.enumerator(atPath:base.path) else { continue }
            for case let name as String in files where name.hasSuffix(kind==2 ? ".jsonl":".db") {
                let parts=name.split(separator:"/")
                if kind==3 && (parts.count != 3 || parts[1] != "conversations") { continue }
                let path=base.appendingPathComponent(name).path
                let key=(kind==2 ? "codex":"agy")+String(parts.last!)
                let id=SHA256.hash(data:Data(key.utf8)).prefix(12).map{String(format:"%02x",$0)}.joined()
                guard seen.insert(id).inserted else { continue }
                let stamp=String(kind)+[path,path+"-wal"].map { p -> String in
                    guard let a=try? fm.attributesOfItem(atPath:p),let date=a[.modificationDate] as? Date else { return "-" }
                    return " \(date.timeIntervalSince1970) \(a[.size] ?? 0)"
                }.joined()
                sqlite3_reset(get); sqlite3_bind_text(get,1,id,-1,copy)
                let old=sqlite3_step(get)==SQLITE_ROW ? String(cString:sqlite3_column_text(get,0)) : ""
                sqlite3_reset(get)
                if old==stamp { continue }
                do {
                    let short=String(id.prefix(8))
                    let rows=try autoreleasepool { try kind==2 ? codexHistory(path,short) : agyHistory(path,short,kind) }
                    let stored=numericOnly ? rows.map {
                        Usage(date:$0.date,source:$0.source,session:"",input:$0.input,output:$0.output,cached:$0.cached)
                    } : rows
                    let data=try JSONEncoder().encode(stored)
                    sqlite3_reset(put); sqlite3_bind_text(put,1,id,-1,copy); sqlite3_bind_text(put,2,stamp,-1,copy)
                    _=data.withUnsafeBytes{ sqlite3_bind_blob(put,3,$0.baseAddress,Int32($0.count),copy) }
                    guard sqlite3_step(put)==SQLITE_DONE else { throw HistoryError.database }
                } catch { failures+=1; seen.remove(id) }
            }
        }
        var query:OpaquePointer?
        defer { sqlite3_finalize(query) }
        guard sqlite3_prepare_v2(db,"SELECT records FROM \(table)",-1,&query,nil)==SQLITE_OK else { throw HistoryError.database }
        var result=[Usage]()
        while true {
            let rc=sqlite3_step(query)
            if rc==SQLITE_DONE { break }
            guard rc==SQLITE_ROW,let p=sqlite3_column_blob(query,0) else { throw HistoryError.database }
            let data=Data(bytes:p,count:Int(sqlite3_column_bytes(query,0)))
            result += try JSONDecoder().decode([Usage].self,from:data).filter{ enabled.indices.contains($0.source) && enabled[$0.source] }
        }
        return (result,failures)
    }
}
