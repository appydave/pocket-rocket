// Compiled with DeviceWatch.swift by tests/devices-run.sh. Fake devices and screens only: no real USB, no real file in Application Support.
import Foundation
var fails=0
func check(_ ok:Bool,_ m:String){print((ok ? "PASS ":"FAIL ")+m);if !ok{fails+=1}}
func log(_ m:String){print("   log: "+m)}
func u(_ n:String,_ loc:UInt32,_ sp:Int=2,v:Int=1,p:Int=1)->UsbDev{UsbDev(name:n,vendor:v,product:p,speed:sp,location:loc)}
let map=DevMap(rules:[
 DevRule(id:"t7",name:"PSSD T7"),DevRule(id:"sdxl",name:"Stream Deck XL"),DevRule(id:"osmo",vendor:0x2ca3,product:0x23),
 DevRule(id:"dock-link",bus:"01",socket:"mb-tb1"),DevRule(id:"mon1",display:"LS27A",socket:"ha-hdmi"),DevRule(id:"mon3",display:"SAMSUNG",socket:"mb-hdmi")],
 sockets:["02:21":"mf-c2","01:131":"db-a10"])
let dock=[u("USB3.2 Hub",0x01200000,4),u("USB2.1 Hub",0x01130000),u("Stream Deck XL",0x01131000)]
let scr=[Screen(name:"LS27A800U",w:3840,h:2160,hz:30,main:false),Screen(name:"SAMSUNG",w:5120,h:2880,hz:60,main:true)]
print("--- mapping")
var s=buildSnap(usb:dock+[u("PSSD T7",0x02210000,4)],screens:scr,map:map)
check(Set(s.seen)==["t7","sdxl","dock-link","mon1","mon3"],"seen = the mapped devices that are there: \(s.seen)")
check(s.speeds["t7"]=="10 Gb/s"&&s.speeds["sdxl"]=="480 Mb/s","USB speeds in the page's words")
check(s.speeds["mon1"]=="4K at 30 Hz (should be 60)","slow 4K says so: \(s.speeds["mon1"] ?? "")")
check(s.speeds["mon3"]=="5K at 60 Hz, main display","main display named: \(s.speeds["mon3"] ?? "")")
check(s.speeds["dock-link"]=="10 Gb/s","a link's speed comes from the top hub on that controller")
check(s.ports["t7"]==Optional("mf-c2")&&s.ports["sdxl"]==Optional("db-a10"),"device → socket by bus:path")
check(s.ports["dock-link"]==Optional("mb-tb1")&&s.ports["mon1"]==Optional("ha-hdmi"),"links and displays take the calibrated socket")
check(!s.seen.contains("osmo")&&s.ports["osmo"]==nil,"a device that is not there is not seen and has no port entry")
s=buildSnap(usb:[u("PSSD T7",0x02220000,4)],screens:[],map:map)
print(s.ports);check(s.seen==["t7"]&&s.ports.keys.contains("t7")&&s.ports["t7"]! == nil,"a device in an unmapped socket is seen with port null")
s=buildSnap(usb:[u("Stream Deck XL",0x01131200)],screens:[],map:map)
check(s.ports["sdxl"]==Optional("db-a10"),"longest prefix wins: a device behind the mapped socket still reports it")
let m2=DevMap(rules:map.rules,sockets:["01:13":"hub-x","01:131":"db-a10"])
check(buildSnap(usb:dock,screens:[],map:m2).ports["sdxl"]==Optional("db-a10"),"…and the longer prefix beats the shorter")
check(buildSnap(usb:[],screens:[],map:map).seen.isEmpty,"empty Mac, nothing seen")
check(screenText(Screen(name:"x",w:2160,h:3840,hz:60,main:false))=="4K portrait at 60 Hz","portrait wording matches the hand-written document")

print("--- change key and file")
let a=buildSnap(usb:dock,screens:scr,map:map),b=buildSnap(usb:dock,screens:scr,map:map)
check(a.key==b.key,"same devices, same key")
var c=a;c.raw=[["x":1]];check(a.key==c.key,"raw detail is not a change")
check(buildSnap(usb:dock+[u("PSSD T7",0x02210000,4)],screens:scr,map:map).key != a.key,"a device arriving is a change")
check(buildSnap(usb:dock,screens:[scr[1]],map:map).key != a.key,"a display leaving is a change")
let json=snapJSON(a,at:"Fri 11 Dec, 9:00pm Thai")
let o=try! JSONSerialization.jsonObject(with:json) as! [String:Any]
check(o["at"] as? String=="Fri 11 Dec, 9:00pm Thai"&&o["seen"] is [String]&&o["speeds"] is [String:String]&&o["ports"] is [String:Any]&&o["raw"] is [[String:Any]],"snapshot has at, seen, speeds, ports, raw")
check(snapKeyFromFile(json)==a.key,"a file on disk gives back the same key (no rewrite after a restart)")
check(thaiTime(Date(timeIntervalSince1970:1796999520)).hasSuffix(" Thai")&&thaiTime().contains(", "),"Thai time text: \(thaiTime())")

print("--- calibration")
let (cal,notes)=calibrate(map:DevMap(rules:map.rules.map{var r=$0;r.socket=nil;return r},sockets:[:]),placements:["mf-c2":"t7","db-a10":"sdxl","mf-c1":"osmo","mb-tb1":"dock-link"],usb:dock+[u("PSSD T7",0x02210000,4)])
check(cal.sockets["02:21"]=="mf-c2"&&cal.sockets["01:131"]=="db-a10"&&cal.sockets.count==2,"seen devices seed the socket table: \(cal.sockets)")
check(notes.contains{$0.contains("mf-c1")&&$0.contains("unmapped")},"a placed device that is unplugged leaves its socket unmapped, and says so")
check(cal.rules.first{$0.id=="dock-link"}?.socket=="mb-tb1","link socket comes from the layout")

print("--- debounce")
var fired=0;let deb=Debounce(0.25)
for _ in 0..<6{deb.poke{fired+=1};RunLoop.current.run(until:Date().addingTimeInterval(0.05)) }
check(fired==0,"nothing fires while pokes keep coming")
RunLoop.current.run(until:Date().addingTimeInterval(0.5))
check(fired==1,"six pokes inside the window → one call (\(fired))")
deb.poke{fired+=1};RunLoop.current.run(until:Date().addingTimeInterval(0.5));check(fired==2,"a later poke fires again")

print("--- watcher writes only on a real change")
let tmp=NSTemporaryDirectory()+"devwatch-\(getpid()).json";try? FileManager.default.removeItem(atPath:tmp)
var live=dock;let w=DeviceWatch(debounce:0.1,outFile:tmp);w.usbSource={live};w.screenSource={scr};w.mapSource={map}
check(w.scan(),"first scan writes the file")
check(!w.scan(),"same Mac again: no write")
live+=[u("PSSD T7",0x02210000,4)];check(w.scan(),"T7 arrives: written")
check((try! String(contentsOfFile:tmp)).contains("\"t7\""),"file now lists t7")
live.removeLast();check(w.scan(),"T7 leaves: written")
let w2=DeviceWatch(debounce:0.1,outFile:tmp);w2.usbSource={live};w2.screenSource={scr};w2.mapSource={map}
check(!w2.scan(),"a restarted watcher on an unchanged Mac does not rewrite")
let before=w2.scans;w2.usbSource={live+[u("PSSD T7",0x02210000,4)]};w2.poke();w2.poke();w2.poke()
RunLoop.current.run(until:Date().addingTimeInterval(0.5));check(w2.scans==before+1,"three pokes → one debounced scan")
check((try! String(contentsOfFile:tmp)).contains("\"t7\""),"debounced scan wrote the arrival")
try? FileManager.default.removeItem(atPath:tmp)
print("--- events")
let lmap=DevMap(rules:[DevRule(id:"t7",name:"PSSD T7",label:"Samsung T7"),DevRule(id:"quadcast",name:"QuadCast",label:"QuadCast"),DevRule(id:"nolabel",name:"Zzz")],sockets:[:])
check(diffEvents(old:nil,new:["t7","quadcast"],map:lmap).isEmpty,"first snapshot is not an event (no flood at start)")
check(diffEvents(old:["t7"],new:["t7"],map:lmap).isEmpty,"nothing changed, no event")
var ev=diffEvents(old:["t7","quadcast"],new:["t7"],map:lmap)
check(ev.count==1&&ev[0].text=="QuadCast unplugged"&&ev[0].back==false,"removed → '<label> unplugged': \(ev.map{$0.text})")
ev=diffEvents(old:["t7"],new:["t7","quadcast"],map:lmap)
check(ev.count==1&&ev[0].text=="QuadCast back"&&ev[0].back,"added → '<label> back': \(ev.map{$0.text})")
ev=diffEvents(old:["quadcast"],new:["t7"],map:lmap)
check(ev.map{$0.text}==["QuadCast unplugged","Samsung T7 back"],"both in one change: one line each, removed first: \(ev.map{$0.text})")
ev=diffEvents(old:[],new:["t7","quadcast","nolabel"],map:lmap)
check(ev.map{$0.text}==["Samsung T7 back","QuadCast back","nolabel back"],"several at once: one line each, rule order, id when no label: \(ev.map{$0.text})")
check(diffEvents(old:["gone"],new:[],map:lmap).map{$0.text}==["gone unplugged"],"an id not in the map falls back to the id")
let bundled=try! JSONDecoder().decode(DevMap.self,from:try! Data(contentsOf:URL(fileURLWithPath:"devices-map.json")))
check(bundled.rules.allSatisfy{$0.label != nil},"every rule in devices-map.json has a label")
var got=[DevEvent]();var evLive=dock
let ew=DeviceWatch(debounce:0.1,outFile:NSTemporaryDirectory()+"devev-\(getpid()).json");try? FileManager.default.removeItem(atPath:ew.outFile)
ew.usbSource={evLive};ew.screenSource={scr};ew.mapSource={map};ew.onEvents={got+=$0}
_=ew.scan();check(got.isEmpty,"watcher: first scan emits nothing")
evLive+=[u("PSSD T7",0x02210000,4)];_=ew.scan();check(got.map{$0.text}==["t7 back"],"watcher: T7 plugged → event: \(got.map{$0.text})")
got=[];evLive.removeLast();_=ew.scan();check(got.map{$0.text}==["t7 unplugged"],"watcher: T7 unplugged → event")
got=[];_=ew.scan();check(got.isEmpty,"watcher: unchanged scan emits nothing")
// a dock re-enumeration (gone and back inside one debounce window) must not make lines: only the net change shows
got=[];ew.usbSource={evLive};let sc=ew.scans
ew.poke();evLive=[];ew.poke();evLive=dock;ew.poke();RunLoop.current.run(until:Date().addingTimeInterval(0.5))
check(ew.scans==sc+1&&got.isEmpty,"watcher: flap inside the debounce window → one scan, no lines")
try? FileManager.default.removeItem(atPath:ew.outFile)

print(fails==0 ? "ALL PASS":"\(fails) FAILED");exit(fails==0 ? 0:1)
