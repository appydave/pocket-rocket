// Devices panel feed (11 Dec 2026): watches the Mac's USB devices and displays through IOKit / CoreGraphics and keeps
// ~/Library/Application Support/PocketRocket/devices.json current, in the shape of the desk-ports page's status/mac document:
//   {at, seen:[deviceId], speeds:{deviceId:text}, ports:{deviceId:socketId|null}, raw:[...]}
// Declarations only (no top-level code), so the app and the tests can both compile it. Mapping lives in devices-map.json.
import Foundation
import IOKit
import AppKit

struct UsbDev:Equatable{var name:String;var vendor:Int;var product:Int;var speed:Int;var location:UInt32
 var bus:String{String(format:"%02x",location>>24)}
 /// Port numbers down the hub chain, one hex digit per tier, trailing zeros dropped: 0x01131000 → "131".
 var path:String{var s=String(format:"%06x",location&0xFFFFFF);while s.hasSuffix("0"){s.removeLast()};return s}
 var key:String{bus+":"+path}
 var isHub:Bool{name.lowercased().contains("hub")}}
struct Screen:Equatable{var name:String;var w:Int;var h:Int;var hz:Double;var main:Bool}
struct DevRule:Codable{var id:String;var vendor:Int?;var product:Int?;var name:String?;var bus:String?;var display:String?;var socket:String?;var label:String?}
struct DevMap:Codable{var rules:[DevRule];var sockets:[String:String]}
struct Snap{var seen:[String];var speeds:[String:String];var ports:[String:String?];var raw:[[String:Any]]
 /// What counts as a real change: seen, speeds, ports. (Not the clock, not raw.)
 var key:String{let p=ports.keys.sorted().map{"\($0)=\(ports[$0]!  ?? "-")"}.joined(separator:",")
  return "seen:"+seen.sorted().joined(separator:",")+"|speeds:"+speeds.keys.sorted().map{"\($0)=\(speeds[$0]!)"}.joined(separator:",")+"|ports:"+p}}

func usbSpeedText(_ s:Int)->String{switch s{case 0:return "1.5 Mb/s";case 1:return "12 Mb/s";case 2:return "480 Mb/s";case 3:return "5 Gb/s";case 4:return "10 Gb/s";case 5:return "20 Gb/s";default:return "speed \(s)"}}
func screenText(_ s:Screen)->String{
 let long=max(s.w,s.h);let label=long>=5120 ? "5K":long>=3840 ? "4K":"\(s.w)x\(s.h)"
 let hz=Int(s.hz.rounded());var t=label+(s.h>s.w ? " portrait":"")+" at \(hz) Hz"
 if long>=3840,hz>0,hz<60{t+=" (should be 60)"}
 if s.main{t+=", main display"};return t}

/// The pure part: devices + screens + map → snapshot. No clock, no IO.
func buildSnap(usb:[UsbDev],screens:[Screen],map:DevMap)->Snap{
 var seen=[String](),speeds=[String:String](),ports=[String:String?]()
 for r in map.rules{
  if let d=r.display{
   guard let s=screens.first(where:{$0.name.lowercased().contains(d.lowercased())}) else{continue}
   seen.append(r.id);speeds[r.id]=screenText(s);ports.updateValue(r.socket,forKey:r.id);continue}
  let hit=usb.filter{u in
   if let v=r.vendor,v != u.vendor{return false};if let p=r.product,p != u.product{return false}
   if let n=r.name,!u.name.lowercased().contains(n.lowercased()){return false}
   if let b=r.bus,b != u.bus{return false}
   return r.vendor != nil||r.product != nil||r.name != nil||r.bus != nil}
  guard !hit.isEmpty else{continue}
  seen.append(r.id)
  if r.bus != nil{ // a cable/link: the top hubs on that controller say how fast the link is
   let top=hit.filter{$0.path.count==1&&$0.isHub}.map{$0.speed}.max() ?? hit.map{$0.speed}.max()!
   speeds[r.id]=usbSpeedText(top);ports.updateValue(r.socket,forKey:r.id)
  }else{
   speeds[r.id]=usbSpeedText(hit.map{$0.speed}.max()!)
   if let s=r.socket{ports.updateValue(s,forKey:r.id)}else{ // longest socket prefix of the device's bus:path
    let k=hit[0].key;let m=map.sockets.keys.filter{k.hasPrefix($0)}.max{$0.count<$1.count};ports.updateValue(m.map{map.sockets[$0]!},forKey:r.id)}}}  // updateValue: assigning nil through the subscript would delete the key
 let raw:[[String:Any]]=usb.map{["kind":"usb","name":$0.name,"vendor":$0.vendor,"product":$0.product,"speed":usbSpeedText($0.speed),"location":String(format:"0x%08x",$0.location),"slot":$0.key]}+screens.map{["kind":"display","name":$0.name,"resolution":"\($0.w)x\($0.h)","hz":$0.hz,"main":$0.main]}
 return Snap(seen:seen,speeds:speeds,ports:ports,raw:raw)}

/// One plug/unplug, for the on-screen Events pane and the log.
struct DevEvent:Equatable{var id:String;var name:String;var back:Bool
 var verb:String{back ? "back":"unplugged"}
 var text:String{name+" "+verb}}
/// The pure part: previous seen set vs new seen set → events (removed first, then added), in the map's rule order, named by label (fallback: the id).
/// A nil previous set is the first snapshot after start: not an event.
func diffEvents(old:[String]?,new:[String],map:DevMap)->[DevEvent]{
 guard let old=old else{return []}
 let o=Set(old),n=Set(new);let order=map.rules.map{$0.id}
 func name(_ id:String)->String{map.rules.first{$0.id==id}?.label ?? id}
 func sorted(_ s:Set<String>)->[String]{s.sorted{(order.firstIndex(of:$0) ?? Int.max,$0)<(order.firstIndex(of:$1) ?? Int.max,$1)}}
 return sorted(o.subtracting(n)).map{DevEvent(id:$0,name:name($0),back:false)}+sorted(n.subtracting(o)).map{DevEvent(id:$0,name:name($0),back:true)}}

/// "Fri 11 Dec, 4:52pm Thai", as in the hand-written document.
func thaiTime(_ d:Date=Date())->String{let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.timeZone=TimeZone(identifier:"Asia/Bangkok");f.dateFormat="EEE d MMM, h:mma";return f.string(from:d).replacingOccurrences(of:"AM",with:"am").replacingOccurrences(of:"PM",with:"pm")+" Thai"}
func snapJSON(_ s:Snap,at:String)->Data{
 let ports:[String:Any]=s.ports.mapValues{$0 as Any? ?? NSNull()}
 let o:[String:Any]=["at":at,"seen":s.seen,"speeds":s.speeds,"ports":ports,"raw":s.raw]
 return (try? JSONSerialization.data(withJSONObject:o,options:[.prettyPrinted,.sortedKeys])) ?? Data()}
/// The change key of a snapshot file already on disk (so a restart does not rewrite an unchanged file).
func snapKeyFromFile(_ data:Data)->String?{
 guard let o=try? JSONSerialization.jsonObject(with:data) as? [String:Any],let seen=o["seen"] as? [String],let sp=o["speeds"] as? [String:String],let po=o["ports"] as? [String:Any] else{return nil}
 var p=[String:String?]();for (k,v) in po{p[k]=v as? String}
 return Snap(seen:seen,speeds:sp,ports:p,raw:[]).key}

/// Collapses a burst of notifications into one call after `delay` quiet seconds.
final class Debounce{let delay:TimeInterval;let queue:DispatchQueue;private var item:DispatchWorkItem?
 init(_ delay:TimeInterval,queue:DispatchQueue = .main){self.delay=delay;self.queue=queue}
 func poke(_ f:@escaping()->Void){item?.cancel();let w=DispatchWorkItem(block:f);item=w;queue.asyncAfter(deadline:.now()+delay,execute:w)}}

// MARK: live reading
func readUSB()->[UsbDev]{
 var it:io_iterator_t=0;guard IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching("IOUSBHostDevice"),&it)==KERN_SUCCESS else{return []}
 var out=[UsbDev]();while case let s=IOIteratorNext(it),s != 0{
  func num(_ k:String)->Int?{(IORegistryEntryCreateCFProperty(s,k as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? NSNumber)?.intValue}
  let name=(IORegistryEntryCreateCFProperty(s,"USB Product Name" as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? String) ?? ""
  if let loc=num("locationID"){out.append(UsbDev(name:name,vendor:num("idVendor") ?? 0,product:num("idProduct") ?? 0,speed:num("Device Speed") ?? -1,location:UInt32(truncatingIfNeeded:loc)))}
  IOObjectRelease(s)}
 IOObjectRelease(it);return out.sorted{$0.location<$1.location}}
func readScreens()->[Screen]{
 var ids=[CGDirectDisplayID](repeating:0,count:16);var n:UInt32=0;CGGetOnlineDisplayList(16,&ids,&n)
 let names=Dictionary(NSScreen.screens.compactMap{s in (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map{(CGDirectDisplayID($0.uint32Value),s.localizedName)}},uniquingKeysWith:{a,_ in a})
 return ids[0..<Int(n)].filter{CGDisplayIsBuiltin($0)==0}.compactMap{id in
  guard let m=CGDisplayCopyDisplayMode(id) else{return nil}
  return Screen(name:names[id] ?? "display \(CGDisplayVendorNumber(id))-\(CGDisplayModelNumber(id))",w:m.pixelWidth,h:m.pixelHeight,hz:m.refreshRate,main:CGDisplayIsMain(id) != 0)}}

let devicesDir=NSHomeDirectory()+"/Library/Application Support/PocketRocket"
func loadDevMap()->DevMap?{
 var paths=[ProcessInfo.processInfo.environment["POCKET_DEVICES_MAP"] ?? "",devicesDir+"/devices-map.json"]  // an edit here wins over the bundled copy
 if let b=Bundle.main.path(forResource:"devices-map",ofType:"json"){paths.append(b)}
 for p in paths where !p.isEmpty{if let d=try? Data(contentsOf:URL(fileURLWithPath:p)),let m=try? JSONDecoder().decode(DevMap.self,from:d){return m}}
 return nil}

final class DeviceWatch{
 var notifyPort:IONotificationPortRef?;var iters:[io_iterator_t]=[]
 let debounce:Debounce;let outFile:String;var lastKey:String?;var scans=0
 var lastSeen:[String]?;var onEvents:([DevEvent])->Void={_ in}  // lastSeen stays nil until the first scan: that snapshot is not an event
 private var appearedAt:[String:Date]=[:];private let appearedLock=NSLock()  // when each device id last (re)appeared; the guard log reads the Prompter's
 func seconds(since id:String)->Int?{appearedLock.lock();defer{appearedLock.unlock()};return appearedAt[id].map{Int(Date().timeIntervalSince($0))}}  // nil: not on USB (first scan counts as app start)
 var usbSource:()->[UsbDev]=readUSB;var screenSource:()->[Screen]=readScreens;var mapSource:()->DevMap?=loadDevMap  // swapped by the tests
 init(debounce:TimeInterval=1,outFile:String=devicesDir+"/devices.json"){self.debounce=Debounce(debounce);self.outFile=outFile
  lastKey=(try? Data(contentsOf:URL(fileURLWithPath:outFile))).flatMap(snapKeyFromFile)}
 /// One full scan; writes the file only when seen/speeds/ports changed. Returns true when it wrote.
 @discardableResult func scan()->Bool{
  scans+=1
  guard let map=mapSource() else{log("devices: no devices-map.json found");return false}
  let snap=buildSnap(usb:usbSource(),screens:screenSource(),map:map)
  appearedLock.lock();let now=Date();for id in snap.seen where !(lastSeen ?? []).contains(id){appearedAt[id]=now};for id in Array(appearedAt.keys) where !snap.seen.contains(id){appearedAt[id]=nil};appearedLock.unlock()
  let events=diffEvents(old:lastSeen,new:snap.seen,map:map);lastSeen=snap.seen
  if !events.isEmpty{events.forEach{log("event: "+$0.text)};onEvents(events)}
  guard snap.key != lastKey else{return false}
  try? FileManager.default.createDirectory(atPath:devicesDir,withIntermediateDirectories:true)
  do{try snapJSON(snap,at:thaiTime()).write(to:URL(fileURLWithPath:outFile),options:.atomic)}catch{log("devices: could not write \(outFile): \(error.localizedDescription)");return false}
  log("devices: changed → \(snap.seen.sorted().joined(separator:", "))");lastKey=snap.key;return true}
 func poke(){debounce.poke{self.scan()}}
 func start(){
  scan() // full scan at start, no debounce
  notifyPort=IONotificationPortCreate(kIOMainPortDefault)
  if let rl=IONotificationPortGetRunLoopSource(notifyPort)?.takeUnretainedValue(){CFRunLoopAddSource(CFRunLoopGetMain(),rl,.defaultMode)}
  let me=Unmanaged.passUnretained(self).toOpaque()
  for kind in [kIOFirstMatchNotification,kIOTerminatedNotification]{
   var it:io_iterator_t=0
   let cb:IOServiceMatchingCallback={ctx,iter in while case let s=IOIteratorNext(iter),s != 0{IOObjectRelease(s)};Unmanaged<DeviceWatch>.fromOpaque(ctx!).takeUnretainedValue().poke()}
   if IOServiceAddMatchingNotification(notifyPort,kind,IOServiceMatching("IOUSBHostDevice"),cb,me,&it)==KERN_SUCCESS{
    while case let s=IOIteratorNext(it),s != 0{IOObjectRelease(s)} // arm it; the scan above already saw what is there
    iters.append(it)}}
  CGDisplayRegisterReconfigurationCallback({_,flags,ctx in if flags.contains(.beginConfigurationFlag){return};Unmanaged<DeviceWatch>.fromOpaque(ctx!).takeUnretainedValue().poke()},me)
  log("devices: watching USB and displays (debounce \(Int(debounce.delay)) s) → \(outFile)")}
}

// MARK: command line (no app window): --devices-scan prints the snapshot; --devices-calibrate PLACEMENTS.json MAP.json
/// Seeds the socket table from David's placements ({socketId: deviceId}): each seen USB device's bus:path becomes that socket;
/// displays and cable links take the socket from the placement directly. Sockets with nothing in them stay unmapped.
func calibrate(map:DevMap,placements:[String:String],usb:[UsbDev])->(DevMap,[String]){
 var m=map;var notes=[String]()
 let socketOf=Dictionary(placements.map{($1,$0)},uniquingKeysWith:{a,_ in a})
 for (i,r) in m.rules.enumerated(){
  guard let sock=socketOf[r.id] else{notes.append("\(r.id): not placed in the layout, left alone");continue}
  if r.display != nil||r.bus != nil{m.rules[i].socket=sock;notes.append("\(r.id) → \(sock) (fixed from the layout, not observed)");continue}
  let hit=usb.filter{u in (r.vendor==nil||r.vendor==u.vendor)&&(r.product==nil||r.product==u.product)&&(r.name==nil||u.name.lowercased().contains(r.name!.lowercased()))}
  guard let u=hit.first else{notes.append("\(r.id): placed at \(sock) but not plugged in now, so \(sock) stays unmapped");continue}
  m.sockets[u.key]=sock;notes.append("\(u.key) → \(sock) (\(r.id), seen live)")}
 return (m,notes)}
func devicesCLI(_ args:[String])->Bool{
 guard let a=args.dropFirst().first,a.hasPrefix("--devices-") else{return false}
 if a=="--devices-scan"{guard let m=loadDevMap() else{print("no devices-map.json");exit(1)};FileHandle.standardOutput.write(snapJSON(buildSnap(usb:readUSB(),screens:readScreens(),map:m),at:thaiTime()));print();exit(0)}
 if a=="--devices-calibrate",args.count>=4{
  guard let pd=try? Data(contentsOf:URL(fileURLWithPath:args[2])),let pl=try? JSONSerialization.jsonObject(with:pd) as? [String:String],let md=try? Data(contentsOf:URL(fileURLWithPath:args[3])),let map=try? JSONDecoder().decode(DevMap.self,from:md) else{print("usage: --devices-calibrate placements.json map.json");exit(1)}
  let (out,notes)=calibrate(map:map,placements:pl,usb:readUSB());notes.forEach{print($0)}
  let e=JSONEncoder();e.outputFormatting=[.prettyPrinted,.sortedKeys];try! e.encode(out).write(to:URL(fileURLWithPath:args[3]));exit(0)}
 print("usage: --devices-scan | --devices-calibrate placements.json map.json");exit(1)}
