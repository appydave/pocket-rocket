import AppKit
import IOKit
import CoreMediaIO
import AVFoundation
let tool = Bundle.main.path(forResource: "rocketctl", ofType: nil) ?? "rocketctl"
// rocketctl can hang for minutes on a just-woken camera (15 Dec 2026): every call has a timeout and runs OFF the main thread (runAsync).
let ctlTimeout:Double=5
func run(_ a:[String],timeout:Double=ctlTimeout)->String{let p=Process();p.executableURL=URL(fileURLWithPath:tool);p.arguments=a;let o=Pipe();p.standardOutput=o;p.standardError=o;let done=DispatchSemaphore(value:0);p.terminationHandler={_ in done.signal()}
 do{try p.run()}catch{return ""}
 var out=Data();let g=DispatchGroup();g.enter();DispatchQueue.global().async{out=o.fileHandleForReading.readDataToEndOfFile();g.leave()}
 if done.wait(timeout:.now()+timeout) == .timedOut{p.terminate();if done.wait(timeout:.now()+1) == .timedOut{kill(p.processIdentifier,SIGKILL)};log("rocketctl \(a.first ?? "") timed out after \(Int(timeout)) s, killed");_=g.wait(timeout:.now()+1);return ""}
 g.wait();return String(data:out,encoding:.utf8) ?? ""}
let ctlQ=DispatchQueue(label:"rocketctl")  // serial: moves keep their order
var asyncCtl=true  // tests set false to run inline
func runAsync(_ a:[String],_ done:@escaping(String)->Void={_ in}){if asyncCtl{ctlQ.async{let s=run(a);DispatchQueue.main.async{done(s)}}}else{done(run(a))}}
// Theme (15 Dec 2026): every colour of the panel in one place. Soft blue surfaces, dark blue text; alarm red/amber stay saturated and distinct.
enum Theme{
 static func hex(_ v:Int)->NSColor{NSColor(srgbRed:CGFloat((v>>16)&255)/255,green:CGFloat((v>>8)&255)/255,blue:CGFloat(v&255)/255,alpha:1)}
 static let surfaceHex=0xCFE3F5,paneHex=0xE6F0FA,borderHex=0x4F86BD,textHex=0x14283C,subtextHex=0x3F5A75,headingHex=0x1F5E99,okHex=0x17703A,warnHex=0x8A5200,badHex=0xB00020,camHex=0xB9D3EA
 static let surface=hex(surfaceHex)      // window background
 static let pane=hex(paneHex)            // text panes (Events), a shade lighter
 static let border=hex(borderHex)        // borders and accents
 static let text=hex(textHex), subtext=hex(subtextHex), heading=hex(headingHex)
 static let ok=hex(okHex), warn=hex(warnHex), bad=hex(badHex)   // message text, darkened to read on soft blue
 static let camBackdrop=hex(camHex)      // behind the preview when there is no picture
 static let aqua=NSAppearance(named:.aqua)
 static func apply(_ p:NSPanel){p.appearance=aqua;p.backgroundColor=surface}
}
// The off->on edge that wakes the panel. Only a real change counts: unknown (launch) or on->on never does.
func isWakeEdge(prev:Bool?,now:Bool)->Bool{prev==false&&now}
let controls = Bundle.main.path(forResource: "prompter-controls.sh", ofType: nil) ?? "prompter-controls.sh"
func ctl(_ verb:String,_ extra:[String]=[])->(word:String,code:Int32){let p=Process();p.executableURL=URL(fileURLWithPath:controls);p.arguments=[verb]+extra;let o=Pipe();p.standardOutput=o;p.standardError=o;do{try p.run()}catch{return ("failed",1)};p.waitUntilExit();let t=String(data:o.fileHandleForReading.readDataToEndOfFile(),encoding:.utf8) ?? "";return (t.trimmingCharacters(in:.whitespacesAndNewlines),p.terminationStatus)}
// Elgato Studio row (7 Dec 2026): the word from `prompter-controls.sh elgato-status` → label, button, verb.
func studioRow(_ m:String)->(label:String,button:String,verb:String?){switch m{
 case "off":return ("Elgato Studio is off","Turn on","elgato-on")
 case "script":return ("Studio: Script","Display","elgato-display")
 case "display":return ("Studio: Display","Script","elgato-script")
 case "chat":return ("Studio: Chat","Script","elgato-script")
 case "none":return ("Studio: no Prompter","Script","elgato-script")
 default:return ("Elgato Studio","…",nil)}}
func teletubbyHasWindow()->Bool{let l=CGWindowListCopyWindowInfo([.optionAll],kCGNullWindowID) as? [[String:Any]] ?? [];return l.contains{w in guard (w["kCGWindowOwnerName"] as? String)=="Teletubby",(w["kCGWindowLayer"] as? Int)==0,let b=w["kCGWindowBounds"] as? [String:Any],let h=b["Height"] as? Int else{return false};return h>100}}
func prompterOnline()->Bool{var d=[CGDirectDisplayID](repeating:0,count:16);var n:UInt32=0;CGGetOnlineDisplayList(16,&d,&n);return d[0..<Int(n)].contains{let b=CGDisplayBounds($0);return Int(b.width)==1024&&Int(b.height)==600}}
func log(_ m:String){let f=NSHomeDirectory()+"/Library/Logs/PocketRocket.log";let l="\(Date()) \(m)\n";if let h=FileHandle(forWritingAtPath:f){h.seekToEndOfFile();h.write(l.data(using:.utf8)!);h.closeFile()}else{try? l.write(toFile:f,atomically:true,encoding:.utf8)}}
func pocketOn()->Bool{let m=IOServiceMatching("IOUSBDevice") as NSMutableDictionary;m["idVendor"]=0x2ca3;m["idProduct"]=0x0023;let s=IOServiceGetMatchingService(kIOMainPortDefault,m);if s==0{return false};IOObjectRelease(s);return true}
func cmioAddr(_ s:Int)->CMIOObjectPropertyAddress{CMIOObjectPropertyAddress(mSelector:CMIOObjectPropertySelector(s),mScope:CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),mElement:CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))}
func cmioStr(_ id:CMIOObjectID,_ s:Int)->String{var a=cmioAddr(s);var v:Unmanaged<CFString>?;var u:UInt32=0;guard CMIOObjectGetPropertyData(id,&a,0,nil,UInt32(MemoryLayout<CFString?>.size),&u,&v)==0,let r=v else{return ""};return r.takeRetainedValue() as String}
// For the log only: true when some app has the Pocket 4 stream open (Elgato Studio or Zoom's helper can hold it all day); nil when unreadable
func pocketStreamOpen()->Bool?{let sys=CMIOObjectID(kCMIOObjectSystemObject);var a=cmioAddr(kCMIOHardwarePropertyDevices);var sz:UInt32=0;guard CMIOObjectGetPropertyDataSize(sys,&a,0,nil,&sz)==0 else{return nil}
 var ids=[CMIOObjectID](repeating:0,count:Int(sz)/4);var u:UInt32=0;guard CMIOObjectGetPropertyData(sys,&a,0,nil,sz,&u,&ids)==0 else{return nil}
 guard let id=ids.first(where:{cmioStr($0,kCMIOObjectPropertyName).contains("Pocket")||cmioStr($0,kCMIODevicePropertyModelUID).contains("VendorID_11427 ProductID_35")}) else{return nil}
 var r=cmioAddr(kCMIODevicePropertyDeviceIsRunningSomewhere);var on:UInt32=0;guard CMIOObjectGetPropertyData(id,&r,0,nil,4,&u,&on)==0 else{return nil};return on != 0}
func procRunning(_ n:String)->Bool{var pids=[pid_t](repeating:0,count:8192);let c=Int(proc_listallpids(&pids,Int32(8192*MemoryLayout<pid_t>.size)));var b=[CChar](repeating:0,count:256);for p in pids.prefix(max(0,c)) where p>0{if proc_name(p,&b,256)>0,String(cString:b)==n{return true}};return false}
// In use, in David's words: "in a Zoom call or in Ecamm Live". CptHost only runs during a Zoom meeting.
// Ecamm counts only while it is live or recording, read from its remote-control API (Bonjour "Ecamm Live Remote").
// Just having Ecamm open does not count; if its state can't be read it does not count either.
// The id Ecamm's remote API knows this Mac by. Made once per install and kept in defaults, never in source.
func ecammID()->String{if let s=UserDefaults.standard.string(forKey:"ecammUUID"){return s};let s=UUID().uuidString;UserDefaults.standard.set(s,forKey:"ecammUUID");return s}
class EcammWatch:NSObject,NetServiceDelegate{
 var port=0;var svc:NetService?;var state="closed"
 func poll(){guard NSWorkspace.shared.runningApplications.contains(where:{$0.bundleIdentifier=="com.ecamm.EcammLive"}) else{state="closed";port=0;return}
  if port==0{if svc==nil{let s=NetService(domain:"local.",type:"_ecammliveremote._tcp.",name:"Ecamm Live Remote");s.delegate=self;svc=s;s.resolve(withTimeout:4)};if state=="closed"{state="open, state unknown"};return}
  var r=URLRequest(url:URL(string:"http://127.0.0.1:\(port)/getInfo")!,timeoutInterval:2);r.setValue(ecammID(),forHTTPHeaderField:"EcammLive-UUID");r.setValue("PocketRocket",forHTTPHeaderField:"EcammLive-ClientName")
  URLSession.shared.dataTask(with:r){d,_,_ in let j=d.flatMap{try? JSONSerialization.jsonObject(with:$0)} as? [String:Any];DispatchQueue.main.async{
   guard let j else{self.port=0;self.state="open, state unknown";return}
   let b=j["ButtonLabel"] as? String ?? "",q=j["PauseButtonLabel"] as? String ?? "";self.state = b=="Finish"||q=="Pause"||q=="Resume" ? "live or recording":"open, not live or recording"}}.resume()}
 func netServiceDidResolveAddress(_ s:NetService){port=s.port;svc=nil}
 func netService(_ s:NetService,didNotResolve e:[String:NSNumber]){svc=nil}
}
// Phone push through the ntfy topic Captain's Log already uses (its .env holds the topic; never logged).
func pushPhone(_ title:String,_ msg:String){
 let kv=((try? String(contentsOfFile:NSHomeDirectory()+"/dev/ad/apps/captains-log/.env",encoding:.utf8)) ?? "").split(separator:"\n").reduce(into:[String:String]()){r,l in let q=l.split(separator:"=",maxSplits:1);if q.count==2{r[q[0].trimmingCharacters(in:.whitespaces)]=q[1].trimmingCharacters(in:CharacterSet(charactersIn:"\"' "))}}
 guard let t=kv["CL_ALERT_NTFY_TOPIC"],!t.isEmpty else{log("phone push skipped: no ntfy topic in Captain's Log .env");return}
 var r=URLRequest(url:URL(string:kv["CL_ALERT_NTFY_SERVER"] ?? "https://ntfy.sh")!,timeoutInterval:20);r.httpMethod="POST";r.setValue("application/json",forHTTPHeaderField:"content-type")
 r.httpBody=try? JSONSerialization.data(withJSONObject:["topic":t,"title":title,"message":msg,"priority":4,"tags":["camera","warning"]])
 URLSession.shared.dataTask(with:r){_,res,e in let c=(res as? HTTPURLResponse)?.statusCode ?? 0;log(c/100==2 ? "phone push sent":"phone push failed (\(e?.localizedDescription ?? "HTTP \(c)"))")}.resume()}
// Testing: POCKET_IDLE_MINUTES=1 and POCKET_LONG_MINUTES=2 shorten the waits (or defaults keys idleMinutes / longMinutes).
func setting(_ env:String,_ key:String,_ def:Double)->Double{if let e=ProcessInfo.processInfo.environment[env],let n=Double(e),n>0{return n};let d=UserDefaults.standard.double(forKey:key);return d>0 ? d:def}
let idleMinutes=setting("POCKET_IDLE_MINUTES","idleMinutes",30),longMinutes=setting("POCKET_LONG_MINUTES","longMinutes",120)
// Camera session: David picks how long; the red flash comes that long after camera-on, plus 10 minutes (meetings overrun and he starts early).
let sessionChoices:[Double]=[30,60,90,120],sessionDefault:Double=60,sessionGrace:Double=10
let sessionNames=["30 min","1 hour","90 min","2 hours"]
func mins(_ m:Double)->String{m==m.rounded() ? "\(Int(m))":String(format:"%.1f",m)}
func dur(_ m:Double)->String{m>=60&&m.truncatingRemainder(dividingBy:60)==0 ? "\(Int(m/60)) h":"\(mins(m)) min"}
func hm(_ d:Date)->String{let f=DateFormatter();f.dateFormat="HH:mm";return f.string(from:d)}
// Prompter guard (16 Dec 2026): the Prompter kept going black with "power on" because its brightness fell to 1% (8 and 16 Dec; cause unknown).
// Pocket Rocket now owns the light: while the Prompter is on and its brightness is under dimBelow, it sets promptBrightness and logs one line
// to guardLogPath (time, before/after, DisplayLink, Studio mode, seconds since boot, seconds since the Prompter appeared on USB, front app).
let promptBrightness=100  // THE brightness Pocket Rocket sets (percent). David, 16 Dec: 100, he can't read it at 80
let promptContrast=50  // contrast the guard restores (0-100). Studio showed 44 when David had it readable, 16 Dec
let dimContrastBelow=10
var lastContrastAt=Date.distantPast
let dimBelow=20           // under this is "dim"
let guardEvery:TimeInterval=30  // at most one correction attempt per 30 s from the poll
var guardLogPath=NSHomeDirectory()+"/Library/Logs/pocket-rocket/prompter-guard.log"
var lastGuardAt=Date.distantPast,lastDisplayLinkStart=Date.distantPast
var usbSeesPrompter:()->Bool={readUSB().contains{$0.name.lowercased().contains("elgato prompter")}}  // swapped by the tests
var prompterUsbAge:()->Int?={deviceWatch.seconds(since:"prompter")}
var bootSeconds:()->Int={var tv=timeval();var sz=MemoryLayout<timeval>.size;var mib=[CTL_KERN,KERN_BOOTTIME];guard sysctl(&mib,2,&tv,&sz,nil,0)==0 else{return -1};return Int(Date().timeIntervalSince1970)-tv.tv_sec}
var frontApp:()->String={NSWorkspace.shared.frontmostApplication?.localizedName ?? "none"}
// What is actually on the Prompter glass. "On" alone only means macOS lists a 1024x600 display; the script comes from Elgato Studio's
// own API (studio.py: power, content mode, script name, playing), Teletubby counts when its window is up.
struct Glass{var display=false,studio=false,api=false,device=false,teletubby=false,playing=false;var power:Bool?=nil;var mode="unknown",script="";var elgato="off"
 var brightness:Int?=nil;var contrast:Double?=nil;var displayLink=true;var usbSeen=false;var fixedFrom:Int?=nil  // fixedFrom: the guard just raised the brightness from this
 var dim:Bool{power==true&&(brightness ?? 100)<dimBelow}}
func parseStudio(_ j:String,_ g:inout Glass){let o=(j.data(using:.utf8).flatMap{try? JSONSerialization.jsonObject(with:$0)} as? [String:Any]) ?? [:]
 g.studio=o["running"] as? Bool ?? false;g.api=o["api"] as? Bool ?? false;g.device=o["device"] as? Bool ?? false;g.power=o["power"] as? Bool
 g.brightness=(o["brightness"] as? NSNumber)?.intValue;g.contrast=(o["contrast"] as? NSNumber)?.doubleValue;g.mode=o["mode"] as? String ?? "unknown";g.script=(o["script"] as? String ?? "").trimmingCharacters(in:.whitespacesAndNewlines);g.playing=o["playing"] as? Bool ?? false}
func readGlass()->Glass{var g=Glass();parseStudio(ctl("studio-status").word,&g);g.display=prompterOnline();g.displayLink=ctl("displaylink-status").word != "down";g.usbSeen=usbSeesPrompter();g.elgato=ctl("elgato-status").word;g.teletubby=ctl("script-status").word=="up"&&teletubbyHasWindow();return g}
func guardLog(_ m:String){try? FileManager.default.createDirectory(atPath:(guardLogPath as NSString).deletingLastPathComponent,withIntermediateDirectories:true)
 let l="\(ISO8601DateFormatter().string(from:Date())) \(m)\n";if let h=FileHandle(forWritingAtPath:guardLogPath){h.seekToEndOfFile();h.write(l.data(using:.utf8)!);h.closeFile()}else{try? l.write(toFile:guardLogPath,atomically:true,encoding:.utf8)}}
// If the Prompter is on and dim, set promptBrightness and read it back. force skips the 30 s limit (turn-on). Returns the glass as it now is.
func guardCheck(_ g0:Glass,why:String,force:Bool=false)->Glass{var g=g0
 // Contrast guard (16 Dec 2026): Studio's contrast is 0-100; it was found at 0.5 (text washed out). Lift it when nearly zero.
 if g.power==true,let c=g.contrast,c<Double(dimContrastBelow),force||Date().timeIntervalSince(lastContrastAt)>=guardEvery{
  lastContrastAt=Date();_=ctl("prompter-contrast-set",[String(promptContrast)])
  let after=Double(ctl("prompter-contrast").word) ?? c
  guardLog("contrast \(c) -> \(after) | displaylink \(g.displayLink ? "y":"n") | studio mode \(g.mode) | front app \(frontApp()) | \(why)")
  log("prompter guard: contrast \(c) -> \(after)");g.contrast=after}
 guard g.dim,let before=g.brightness else{return g}
 if !force&&Date().timeIntervalSince(lastGuardAt)<guardEvery{return g}
 lastGuardAt=Date()
 let r=ctl("prompter-brightness-set",[String(promptBrightness)])
 let after=Int(ctl("prompter-brightness").word) ?? (r.code==0 ? promptBrightness:before)
 let usb=prompterUsbAge().map{"\($0) s"} ?? "not on USB"
 guardLog("brightness \(before)% -> \(after)% | displaylink \(g.displayLink ? "y":"n") | studio mode \(g.mode) | boot \(bootSeconds()) s ago | prompter on USB for \(usb) | front app \(frontApp()) | \(why)")
 log("prompter guard: brightness \(before)% -> \(after)%")
 g.brightness=after;if after>=dimBelow{g.fixedFrom=before};return g}
// Change log (16 Dec 2026): one line whenever brightness, contrast, DisplayLink or Studio running changes, to catch what drops them "on autopilot".
var prompterLogPath=NSHomeDirectory()+"/Library/Logs/PocketRocket/prompter.log"
var lastPrompterKey:String?
func noteGlass(_ g:Glass){
 let b=g.brightness.map{String($0)} ?? "unknown",c=g.contrast.map{String($0)} ?? "unknown"
 let key="\(b)|\(c)|\(g.displayLink)|\(g.studio)";guard key != lastPrompterKey else{return};lastPrompterKey=key
 try? FileManager.default.createDirectory(atPath:(prompterLogPath as NSString).deletingLastPathComponent,withIntermediateDirectories:true)
 let l="\(ISO8601DateFormatter().string(from:Date())) brightness \(b) | contrast \(c) | DisplayLink Manager running \(g.displayLink ? "yes":"no") | Elgato Studio running \(g.studio ? "yes":"no")\n"
 if let h=FileHandle(forWritingAtPath:prompterLogPath){h.seekToEndOfFile();h.write(l.data(using:.utf8)!);h.closeFile()}else{try? l.write(toFile:prompterLogPath,atomically:true,encoding:.utf8)}}
// The menu's Prompter section, in plain words, from what was last read.
func prompterMenuText(_ g:Glass)->(dl:String,studio:String,bright:String,contrast:String,showStart:Bool){
 (g.displayLink ? "DisplayLink Manager: running":"DisplayLink Manager: NOT running",
  !g.studio ? "Elgato Studio: not running":!g.api ? "Elgato Studio: not answering":g.device ? "Elgato Studio sees the Prompter: yes":"Elgato Studio sees the Prompter: no",
  "Brightness: "+(g.brightness.map{"\($0)%"} ?? "unknown"),
  "Contrast: "+(g.contrast.map{"\(Int($0.rounded()))%"} ?? "unknown"),
  !g.displayLink)}
// One status poll: start DisplayLink Manager if the Prompter is plugged in but it isn't running (at most once a minute), then the brightness guard.
func pollGuard(_ g:Glass)->Glass{
 if !g.displayLink&&g.usbSeen&&Date().timeIntervalSince(lastDisplayLinkStart)>60{log("DisplayLink Manager is not running and the Prompter is plugged in: starting it");lastDisplayLinkStart=Date();_=ctl("displaylink-start")}
 noteGlass(g);let r=guardCheck(g,why:"poll");noteGlass(r);return r}
// DisplayLink Manager draws the Prompter's screen; without it Studio does not list the Prompter. Starts it; returns true if it had to.
func ensureDisplayLink(waitTries:Int,wait:Double)->Bool{
 guard ctl("displaylink-status").word=="down" else{return false}
 log("DisplayLink Manager is not running: starting it");lastDisplayLinkStart=Date();_=ctl("displaylink-start")
 for _ in 0..<waitTries{let g=readGlass();if g.display||g.device{break};Thread.sleep(forTimeInterval:wait)}
 return true}
// The Prompter row and its message line. Never "on" over a blank glass: it names the script, or says what is missing and the one thing to do.
struct Say:Equatable{var label:String;var msg:String;var kind:String;var openStudio=false}
func say(_ g:Glass)->Say{
 if g.studio&&g.api && !g.device && g.usbSeen{return Say(label:"Prompter: not listed",msg:g.displayLink ? "The Mac sees the Prompter but Elgato Studio doesn't list it. DisplayLink Manager is the likely cause: quit and reopen it.":"DisplayLink Manager isn't running: starting it. Elgato Studio can't list the Prompter without it.",kind:"warn")}
 if !g.display{if g.studio&&g.api&&g.power==true && !g.displayLink{return Say(label:"Prompter: no picture",msg:"DisplayLink Manager isn't running: starting it.",kind:"warn")}
  if g.studio&&g.api&&g.power==true{return Say(label:"Prompter: no picture",msg:"Elgato Studio says the Prompter is on, but the Mac doesn't see its screen. Check its USB cable and DisplayLink Manager.",kind:"bad")}
  return Say(label:"Prompter is off",msg:"",kind:"info")}
 if !g.displayLink {return Say(label:"Prompter on, not sure",msg:"Prompter on, but DisplayLink Manager isn't running: starting it.",kind:"warn")}
 if let f=g.fixedFrom{return Say(label:"Prompter on, was dim",msg:"Prompter on but dim (\(f)%): fixed to \(g.brightness ?? promptBrightness)%.",kind:"info")}
 if g.dim{return Say(label:"Prompter on but dim",msg:"Prompter on but dim (\(g.brightness ?? 0)%): couldn't raise it. Check Elgato Studio.",kind:"warn",openStudio:true)}
 if !g.studio{
  if g.teletubby{return Say(label:"Prompter: Teletubby",msg:"Prompter on as a plain screen, showing Teletubby.",kind:"ok")}
  return Say(label:"Prompter on, no script",msg:"Prompter on, no script: Elgato Studio is off, so nothing draws one. Open Elgato Studio and pick a script.",kind:"warn",openStudio:true)}
 if !g.api||(!g.device){return Say(label:"Prompter on, not sure",msg:"Prompter on. Elgato Studio is running but \(g.api ? "doesn't list the Prompter":"can't be read"), so I can't tell if a script is showing. Look at the glass.",kind:"warn",openStudio:true)}
 if g.mode=="display"||g.mode=="chat"{return Say(label:"Prompter on, no script",msg:"Prompter on, but Elgato Studio is in \(g.mode=="chat" ? "Chat":"Display") mode, not Script. Press Script in the Elgato Studio row.",kind:"warn")}
 if g.script.isEmpty{return Say(label:"Prompter on, no script",msg:"Prompter on, no script loaded: open Elgato Studio and pick one.",kind:"warn",openStudio:true)}
 return Say(label:"Prompter: \(g.script)",msg:"Script showing: \(g.script), \(g.playing ? "scrolling":"paused").",kind:"ok")}
// Which mode the Prompter is in, for the ? card.
func modeLine(_ g:Glass)->String{
 if !g.display{return "Prompter off. The glass is dark."}
 if g.studio&&g.api&&g.device&&(g.mode=="display"||g.mode=="chat"){return "Elgato Studio, \(g.mode=="chat" ? "Chat":"Display") mode. The Prompter shows Mac windows, not the script."}
 if g.studio{return "Elgato Studio, Script mode. Studio draws its script screen on the Prompter"+(g.api&&g.device&&g.mode=="script" && !g.script.isEmpty ? ": \(g.script) is up.":".")}
 if g.teletubby{return "Teletubby mode. The Prompter is a plain second screen showing Teletubby."}
 return "Plain screen. The Prompter is a second Mac screen and nothing is drawing a script on it."}
func helpText(_ g:Glass)->[(String,String)]{[
 ("You are in",modeLine(g)),
 ("What things are","Prompter: the Elgato teleprompter glass in front of the camera. To the Mac it is a small extra screen.\nElgato Studio: Elgato's Mac app that puts your script on the glass and scrolls it. It also runs the cameras, so Pocket Rocket never quits it.\nTeletubby: our own prompter app. It uses the glass as a plain screen.\nPocket 4: the DJI camera these arrows move."),
 ("Which to use","Script: Elgato Studio's script screen fills the glass. Display: the Prompter is a plain Mac screen, for Teletubby or any window."),
 ("Prompter rows","Prompter: turns the glass on or off, then says what is on it: the script name, or what is missing.\nOpen Elgato Studio: shows Studio so you can pick a script in its script list.\nElgato Studio: switches the glass between Script and Display (Turn on opens Studio when it is off).\nTeletubby: starts it and shows its window, or quits it."),
 ("Camera","▲ ◀ ▶ ▼ move the camera by the step (1°, 3°, 10°); hold to repeat. ● centres it.\n− + and the slider zoom (1x to 4x).\nBack to where I was: jumps to the saved position; press again to return.\nShow preview, # (grid), ◀ ▶ (preview side)."),
 ("It's-still-on alarm","30 min, 1 h, 2 h: snooze. I've turned it off: stops the alarm. Quit: closes Pocket Rocket."),
 ("Keys","⌘Q quits Pocket Rocket (when its panel is active). Press ? again to close this card."),
]}
class FrameProbe:NSObject,AVCaptureVideoDataOutputSampleBufferDelegate{var done=false;var onFirst:((String)->Void)?
 func captureOutput(_ o:AVCaptureOutput,didOutput b:CMSampleBuffer,from c:AVCaptureConnection){guard !done,let p=CMSampleBufferGetImageBuffer(b) else{return};done=true;let w=CVPixelBufferGetWidth(p),h=CVPixelBufferGetHeight(p);onFirst?("preview first frame buffer: \(w)x\(h)\(h>w ? " (buffer is portrait; the preview layer may still display it rotated)":"")")}}
class GridView:NSView{override func hitTest(_ p:NSPoint)->NSView?{nil}
 override func draw(_ r:NSRect){NSColor.white.withAlphaComponent(0.4).setStroke();let p=NSBezierPath();p.lineWidth=1;for i in 1...2{let x=bounds.width*CGFloat(i)/3,y=bounds.height*CGFloat(i)/3;p.move(to:NSPoint(x:x,y:0));p.line(to:NSPoint(x:x,y:bounds.height));p.move(to:NSPoint(x:0,y:y));p.line(to:NSPoint(x:bounds.width,y:y))};p.stroke()}}
class CamView:NSView{override func layout(){super.layout();CATransaction.begin();CATransaction.setDisableActions(true);for l in layer?.sublayers ?? [] where l is AVCaptureVideoPreviewLayer{l.frame=bounds};CATransaction.commit()}}
class C:NSObject,NSApplicationDelegate,NSWindowDelegate,NSMenuDelegate{
 var w:NSPanel!;var z=100,pan=0,tilt=0;var step=3
 let panMin = -136800,panMax=774000,tiltMin = -162000,tiltMax=338400
 var label=NSTextField(labelWithString:"");var slider=NSSlider(value:100,minValue:100,maxValue:400,target:nil,action:nil)
 var reading=false
 func applyGet(_ s:String){for l in s.split(separator:"\n"){let f=l.split(separator:" ");guard f.count>1,let v=f[1].split(separator:"=").last else{continue}
   if f[0]=="zoom",let n=Int(v){z=n;readAt=Date()};if f[0]=="pantilt"{let q=v.split(separator:",");if q.count==2,let a=Int(q[0]),let b=Int(q[1]){pan=a;tilt=b}}}
   slider.integerValue=z;show()}
 // Never blocks: rocketctl runs off the main thread with a timeout. `then` runs on main once the reading is in.
 func read(_ then:(()->Void)?=nil){if then==nil&&reading{return};reading=true;runAsync(["get"]){s in self.reading=false;self.applyGet(s);then?()}}
 func show(){label.stringValue=String(format:"Zoom %.1fx   Pan %.0f°   Tilt %.0f°",Double(z)/100,Double(pan)/3600,Double(tilt)/3600)}
 func move(){pan=min(panMax,max(panMin,pan));tilt=min(tiltMax,max(tiltMin,tilt));runAsync(["pantilt","\(pan)","\(tilt)"]);show();gridAuto()}
 @objc func up(){tilt+=step*3600;move()}
 @objc func down(){tilt-=step*3600;move()}
 @objc func left(){pan-=step*3600;move()}
 @objc func right(){pan+=step*3600;move()}
 @objc func center(){read{if pocketOn(),abs(self.pan)>=3600||abs(self.tilt)>=3600{self.store("before centring")};self.pan=0;self.tilt=0;self.move()}}
 @objc func zin(){setZ(z+10)}
 @objc func zout(){setZ(z-10)}
 @objc func zs(_ s:NSSlider){setZ(s.integerValue)}
 func setZ(_ v:Int){z=min(400,max(100,v));slider.integerValue=z;runAsync(["zoom","\(z)"]);show();gridAuto()}
 @objc func st(_ s:NSSegmentedControl){step=[1,3,10][s.selectedSegment]}
 var pBtn:NSButton!;var sBtn:NSButton!;var mBtn:NSButton!;let mLbl=NSTextField(labelWithString:"Elgato Studio");var mState="unknown";var working=false;let pLbl=NSTextField(labelWithString:"Prompter");let sLbl=NSTextField(labelWithString:"Teletubby")
 var pState="unknown",sState="down",sWindow=false;var glass=Glass();var held:Say?;var heldUntil=Date.distantPast
 let pMsg=NSTextField(wrappingLabelWithString:"");var studioBtn:NSButton!;var helpBtn:NSButton!;var helpW:NSPanel?;var evBtn:NSButton!;var evW:NSPanel?;let evText=NSTextView();var evLines=[String]();let helpL=NSTextField(wrappingLabelWithString:"")
 var settleTries=10,settleWait=1.0,dlTries=10,dlWait=1.0
 func refresh(){guard !working else{return};DispatchQueue.global().async{let g=pollGuard(readGlass());let s=ctl("script-status").word;let w=teletubbyHasWindow();DispatchQueue.main.async{guard !self.working else{return};self.apply(g,s,w)}}}
 func apply(_ g:Glass,_ s:String,_ w:Bool){glass=g;pState=g.display ? "on":"off";mState=g.elgato;sState=s;sWindow=w;paint()}
 // The message line: what the last press found (held a while), otherwise what is on the glass now.
 func shown()->Say{if let h=held,Date()<heldUntil{return h};return say(glass)}
 func paint(){let v=shown();pLbl.stringValue=v.label;pLbl.font=NSFont.systemFont(ofSize:v.label.count>19 ? 12:13);pLbl.toolTip=v.msg.isEmpty ? nil:v.msg
  pBtn.title=pState=="on" ? "Turn off":"Turn on"
  pMsg.stringValue=v.msg;pMsg.textColor=v.kind=="bad" ? Theme.bad:v.kind=="warn" ? Theme.warn:v.kind=="ok" ? Theme.ok:Theme.subtext
  studioBtn?.isHidden = !v.openStudio
  let r=studioRow(mState);mLbl.stringValue=r.label;mBtn.title=r.button;paintHelp();paintPrompterMenu()
  sLbl.stringValue=sState != "up" ? "Teletubby is off":sWindow ? "Teletubby is on":"Teletubby: no window"
  sBtn.title=sState != "up" ? "Turn on":sWindow ? "Turn off":"Show"}
 func act(_ verb:String,_ btn:NSButton){guard !working else{return};working=true;btn.title="…";DispatchQueue.global().async{let r=ctl(verb);DispatchQueue.main.async{if r.code==0{self.working=false;self.refresh();DispatchQueue.main.asyncAfter(deadline:.now()+3){self.refresh()}}else{btn.title=r.word=="busy" ? "In use":r.word=="studio-off" ? "Open Studio":r.word=="no-prompter" ? "No Prompter":"Failed";DispatchQueue.main.asyncAfter(deadline:.now()+2.5){self.working=false;self.refresh()}}}}}
 // Power on or off, then wait for the glass to settle and say what is really on it. Runs off the main thread.
 func pressPrompter(_ want:String)->(Glass,Say){
  let started=want=="on" ? ensureDisplayLink(waitTries:dlTries,wait:dlWait):false
  let r=ctl("prompter-"+want);var g=readGlass()
  if r.code != 0{
   var msg="Couldn't turn the Prompter \(want): Elgato Studio didn't take the change."
   if r.word=="studio-off"{msg="Couldn't turn the Prompter \(want): Elgato Studio is not running. Open it (Turn on in the Elgato Studio row) and try again."}
   else if r.word=="no-prompter"{
    if usbSeesPrompter(){
     if started{msg="Started DisplayLink Manager, but Elgato Studio still doesn't list the Prompter. Give it a few seconds and press Turn on again."}
     else if !g.displayLink{_=ctl("displaylink-start");lastDisplayLinkStart=Date();msg="Elgato Studio doesn't list the Prompter. DisplayLink Manager isn't running: starting it. Press Turn on again in a few seconds."}
     else{msg="Elgato Studio doesn't list the Prompter, though the Mac sees it. DisplayLink Manager is the likely cause: quit and reopen it, then try again."}}
    else{msg="Elgato Studio doesn't list the Prompter and the Mac can't see it on USB. Check its cable."}}
   return (g,Say(label:g.display ? "Prompter: didn't turn off":"Prompter is off",msg:msg,kind:"bad"))}
  for _ in 0..<settleTries{if want=="on" ? (g.display&&(!g.studio || !g.api||g.power != false)):!g.display{break};Thread.sleep(forTimeInterval:settleWait);g=readGlass()}
  if want=="on"{g=guardCheck(g,why:"turn on",force:true)}  // the light is checked before anything says "on"
  if want=="on" && !g.display{return (g,Say(label:"Prompter is off",msg:"Asked the Prompter to turn on, but the Mac still doesn't see its screen. Check its USB cable and DisplayLink Manager.",kind:"bad"))}
  if want=="off"&&g.display{return (g,Say(label:"Prompter: didn't turn off",msg:"Asked the Prompter to turn off, but its screen is still there.",kind:"bad"))}
  let v=say(g);log("prompter \(want): \(v.msg.isEmpty ? v.label:v.msg)");return (g,v)}
 @objc func togglePrompter(){guard !working else{return};working=true;let want=pState=="on" ? "off":"on";pBtn.title="…"
  DispatchQueue.global().async{let (g,v)=self.pressPrompter(want);let s=ctl("script-status").word;let w=teletubbyHasWindow();DispatchQueue.main.async{self.working=false;self.held=v;self.heldUntil=Date().addingTimeInterval(v.kind=="bad" ? 12:4);self.apply(g,s,w)}}}
 @objc func openStudio(){studioBtn.title="Opening…";DispatchQueue.global().async{_=ctl("studio-open");DispatchQueue.main.async{self.studioBtn.title="Open Elgato Studio";self.held=nil;self.refresh();DispatchQueue.main.asyncAfter(deadline:.now()+4){self.refresh()}}}}
 // Prompter section of the menu-bar menu (16 Dec 2026): live facts, Start DisplayLink, brightness and contrast presets, the change log.
 let mpHead=NSMenuItem(title:"Prompter",action:nil,keyEquivalent:"");let mpDL=NSMenuItem(title:"",action:nil,keyEquivalent:"");let mpStudio=NSMenuItem(title:"",action:nil,keyEquivalent:"");let mpBright=NSMenuItem(title:"",action:nil,keyEquivalent:"");let mpContrast=NSMenuItem(title:"",action:nil,keyEquivalent:"");let mpStart=NSMenuItem(title:"Start DisplayLink Manager",action:#selector(startDisplayLink),keyEquivalent:"")
 var mpPresets:[NSMenuItem]=[]
 func prompterMenuItems()->[NSMenuItem]{
  var out=[mpHead,mpDL,mpStudio,mpBright,mpContrast,mpStart];mpHead.isEnabled=false;[mpDL,mpStudio,mpBright,mpContrast].forEach{$0.isEnabled=false}
  mpStart.target=self;mpStart.toolTip="Opens DisplayLink Manager. Elgato Studio can't list the Prompter while it isn't running."
  mpPresets=[]
  for v in [100,75,50]{let i=NSMenuItem(title:"Set brightness \(v)%",action:#selector(setBrightness(_:)),keyEquivalent:"");i.target=self;i.tag=v;i.toolTip="Sets the Prompter's brightness through Elgato Studio.";mpPresets.append(i)}
  for (t,v) in [("50%",50),("75%",75),("100%",100)]{let i=NSMenuItem(title:"Set contrast \(t)",action:#selector(setContrast(_:)),keyEquivalent:"");i.target=self;i.tag=v;i.toolTip="Sets the Prompter's contrast through Elgato Studio (0-100, same as Studio's Prompter panel). The guard lifts it to \(promptContrast)% if it falls under \(dimContrastBelow)%.";mpPresets.append(i)}
  let lg=NSMenuItem(title:"Open Prompter log",action:#selector(openPrompterLog),keyEquivalent:"");lg.target=self;lg.toolTip="Every change of brightness, contrast, DisplayLink Manager or Elgato Studio, one line each.";mpPresets.append(lg)
  out+=mpPresets;paintPrompterMenu();return out}
 func paintPrompterMenu(){let t=prompterMenuText(glass);mpDL.title=t.dl;mpStudio.title=t.studio;mpBright.title=t.bright;mpContrast.title=t.contrast;mpStart.isHidden = !t.showStart}
 @objc func startDisplayLink(){DispatchQueue.global().async{log("menu: start DisplayLink Manager");_=ctl("displaylink-start");lastDisplayLinkStart=Date();DispatchQueue.main.async{self.refresh()}}}
 @objc func setBrightness(_ s:NSMenuItem){let v=s.tag;DispatchQueue.global().async{log("menu: brightness \(v)");_=ctl("prompter-brightness-set",[String(v)]);DispatchQueue.main.async{self.refresh()}}}
 @objc func setContrast(_ s:NSMenuItem){let v=s.tag;DispatchQueue.global().async{log("menu: contrast \(v)");_=ctl("prompter-contrast-set",[String(v)]);DispatchQueue.main.async{self.refresh()}}}
 func ensurePrompterLog(){try? FileManager.default.createDirectory(atPath:(prompterLogPath as NSString).deletingLastPathComponent,withIntermediateDirectories:true);if !FileManager.default.fileExists(atPath:prompterLogPath){try? "".write(toFile:prompterLogPath,atomically:true,encoding:.utf8)}}
 @objc func openPrompterLog(){ensurePrompterLog();NSWorkspace.shared.open(URL(fileURLWithPath:prompterLogPath))}
 func menuWillOpen(_ m:NSMenu){refresh()}
 @objc func toggleScreen(){guard let v=studioRow(mState).verb else{refresh();return};act(v,mBtn)}
 // The ? card: what each thing is, which mode you are in (read live), what each button does. Keys live here and in tooltips, never inline.
 // Device events (14 Dec 2026): one line per plug/unplug, newest on top, last 50 kept in memory; also logged by DeviceWatch as "event: <name> unplugged|back".
 func evTime()->String{let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.dateFormat="HH:mm:ss";return f.string(from:Date())}
 func addEvents(_ es:[DevEvent]){let t=evTime();for e in es{evLines.insert(t+"  "+e.text,at:0)};if evLines.count>50{evLines.removeLast(evLines.count-50)};paintEvents()}
 func paintEvents(){evText.string=evLines.isEmpty ? "Nothing yet. Plug or unplug a device.":evLines.joined(separator:"\n");evText.scrollToBeginningOfDocument(nil)}
 @objc func clearEvents(){evLines=[];paintEvents()}
 @objc func toggleEvents(){if evW==nil{let p=NSPanel(contentRect:NSRect(x:0,y:0,width:420,height:300),styleMask:[.titled,.closable,.resizable,.utilityWindow,.nonactivatingPanel],backing:.buffered,defer:false);p.title="Pocket Rocket events";Theme.apply(p);p.isReleasedWhenClosed=false;p.level = .floating;p.hidesOnDeactivate=false;p.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
   let sv=NSScrollView(frame:NSRect(x:10,y:44,width:400,height:246));sv.autoresizingMask=[.width,.height];sv.hasVerticalScroller=true;sv.borderType = .bezelBorder
   evText.backgroundColor=Theme.pane;evText.textColor=Theme.text;sv.backgroundColor=Theme.pane;sv.drawsBackground=true;evText.isEditable=false;evText.isSelectable=true;evText.font=NSFont.monospacedSystemFont(ofSize:18,weight:.medium);evText.textContainerInset=NSSize(width:6,height:6);evText.autoresizingMask=[.width];evText.isVerticallyResizable=true;evText.textContainer?.widthTracksTextView=true;evText.frame=NSRect(x:0,y:0,width:400,height:246);sv.documentView=evText
   let cb=NSButton(title:"Clear",target:self,action:#selector(clearEvents));cb.frame=NSRect(x:10,y:8,width:80,height:28);cb.bezelStyle = .regularSquare;cb.toolTip="Empties this list (the log file keeps its event: lines).";cb.autoresizingMask=[.maxXMargin,.maxYMargin]
   p.contentView!.addSubview(sv);p.contentView!.addSubview(cb);evW=p}
  guard let p=evW else{return};if p.isVisible{p.orderOut(nil);evBtn?.state = .off;log("events pane closed");return}
  paintEvents();p.orderFrontRegardless();let f=w.frame;let x=f.minX+camShift-p.frame.width-8;p.setFrameOrigin(NSPoint(x:x>0 ? x:f.maxX+8,y:f.minY));evBtn?.state = .on;log("events pane opened")}
 func paintHelp(){guard let p=helpW,p.isVisible else{return};let a=NSMutableAttributedString()
  for (i,(h,t)) in helpText(glass).enumerated(){a.append(NSAttributedString(string:(i>0 ? "\n":"")+h.uppercased()+"\n",attributes:[.font:NSFont.systemFont(ofSize:11,weight:.bold),.foregroundColor:Theme.heading]));a.append(NSAttributedString(string:t+"\n",attributes:[.font:NSFont.systemFont(ofSize:12),.foregroundColor:Theme.text]))}
  helpL.attributedStringValue=a;let h=min(760,helpL.sizeThatFits(NSSize(width:312,height:2000)).height+4);helpL.frame=NSRect(x:14,y:12,width:312,height:h);p.setContentSize(NSSize(width:340,height:h+24))}
 @objc func toggleHelp(){if helpW==nil{let p=NSPanel(contentRect:NSRect(x:0,y:0,width:340,height:400),styleMask:[.titled,.closable,.utilityWindow,.nonactivatingPanel],backing:.buffered,defer:false);p.title="Pocket Rocket help";Theme.apply(p);p.isReleasedWhenClosed=false;p.level = .floating;p.hidesOnDeactivate=false;p.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary];helpL.isSelectable=false;p.contentView!.addSubview(helpL);helpW=p}
  guard let p=helpW else{return};if p.isVisible{p.orderOut(nil);helpBtn?.state = .off;log("help card closed");return}
  p.orderFrontRegardless();paintHelp();let f=w.frame;let x=f.minX+camShift-p.frame.width-8;p.setFrameOrigin(NSPoint(x:x>0 ? x:f.maxX+8,y:f.maxY-p.frame.height));helpBtn?.state = .on;log("help card opened");refresh()}
 @objc func toggleScript(){if sState=="up"&&sWindow{act("script-off",sBtn)}else{act("script-on",sBtn)}}
 func row(_ l:NSTextField,_ a:Selector,_ y:CGFloat,_ tip:String)->NSButton{l.frame=NSRect(x:14,y:y+7,width:136,height:18);l.font=NSFont.systemFont(ofSize:13);w.contentView!.addSubview(l);let n=NSButton(title:"…",target:self,action:a);n.frame=NSRect(x:154,y:y,width:76,height:32);n.bezelStyle = .regularSquare;n.font=NSFont.systemFont(ofSize:13,weight:.medium);n.toolTip=tip;w.contentView!.addSubview(n);return n}
 func b(_ t:String,_ a:Selector,_ x:CGFloat,_ y:CGFloat,_ wd:CGFloat=64)->NSButton{let n=NSButton(title:t,target:self,action:a);n.frame=NSRect(x:x,y:y+122,width:wd,height:40);n.bezelStyle = .regularSquare;n.font=NSFont.systemFont(ofSize:18,weight:.medium);n.isContinuous=true;n.setPeriodicDelay(0.35,interval:0.18);w.contentView!.addSubview(n);return n}
 // Saved position: the Pocket 4 comes back at zoom 1x, centred, every time it powers on.
 // One saved slot (zoom + pan + tilt), written only at meaningful points: before a jump (Back, centre, auto-restore), when the camera goes off,
 // and on quit with the camera on. Never after an ordinary move, so "Back" always has an earlier place to go. The power-on default is never saved.
 var readAt:Date?;var wasOn:Bool?;var backBtn:NSButton!
 let mAuto=NSMenuItem(title:"Restore position when camera turns on",action:#selector(toggleAuto),keyEquivalent:"")
 var autoRestore:Bool{get{UserDefaults.standard.bool(forKey:"autoRestore")}set{UserDefaults.standard.set(newValue,forKey:"autoRestore")}}
 var saved:[String:Int]?{get{(UserDefaults.standard.dictionary(forKey:"lastPosition") ?? UserDefaults.standard.dictionary(forKey:"savedPosition")) as? [String:Int]}set{UserDefaults.standard.set(newValue,forKey:"lastPosition")}}
 func posText(_ p:[String:Int])->String{String(format:"zoom %.1fx, pan %.0f°, tilt %.0f°",Double(p["zoom"] ?? 100)/100,Double(p["pan"] ?? 0)/3600,Double(p["tilt"] ?? 0)/3600)}
 func paintSaved(){let t=saved.map{"Moves the camera to "+posText($0)+", saved before the last jump or when the camera went off. Press again to return."} ?? "Nothing saved yet. It is saved when the camera turns off, or before a jump.";backBtn?.toolTip=t;mBack.toolTip=t}
 func store(_ why:String){let p=["zoom":z,"pan":pan,"tilt":tilt];saved=p;log("position remembered (\(why)): \(posText(p))");paintSaved()}
 var atDefault:Bool{z<=100&&abs(pan)<3600&&abs(tilt)<3600}
 // Called before a jump: read where the camera really is (it can be moved by hand too), then save that.
 func keep(_ why:String,_ then:(()->Void)?=nil){guard pocketOn() else{then?();return};read{if !self.atDefault{self.store(why)};then?()}}
 @objc func backPos(){guard let p=saved else{flash(backBtn,"Nothing yet");return};guard pocketOn() else{flash(backBtn,"Camera off");return};keep("before Back"){self.restore(p,"button")};flash(backBtn,"Done")}
 func restore(_ p:[String:Int],_ why:String){pan=p["pan"] ?? 0;tilt=p["tilt"] ?? 0;setZ(p["zoom"] ?? 100);move();log("position restored (\(why)): \(posText(p))")}
 func flash(_ b:NSButton?,_ t:String){guard let b else{return};let o=b.title;b.title=t;DispatchQueue.main.asyncAfter(deadline:.now()+1.5){b.title=o}}
 @objc func toggleAuto(){autoRestore.toggle();mAuto.state=autoRestore ? .on:.off;log("auto-restore \(autoRestore ? "on":"off")")}
 var wakes=0
 func cameraEdge(_ on:Bool){let prev=wasOn;wasOn=on;if isWakeEdge(prev:prev,now:on){wakes+=1;log("camera turned on: raising the panel");showPanel()};guard let prev,prev != on else{return}
  if !on{saveLast("camera turned off")}
  else if autoRestore,let p=saved{log("camera on; restoring saved position in 6 s");DispatchQueue.main.asyncAfter(deadline:.now()+6){if pocketOn(){self.quietMove=true;self.keep("before auto-restore"){self.restore(p,"camera turned on");self.quietMove=false}}}}}
 func saveLast(_ why:String){guard let s=onSince else{return}
  guard let r=readAt,r>s else{log("\(why); no reading this session, saved position kept");return}
  if atDefault{log("\(why) at the default position; saved position kept");return}
  store(why)}
 // "It's still on" alarm: the Pocket 4 never turns itself off and overheats when forgotten.
 let aLbl=NSTextField(wrappingLabelWithString:"");var idleSince:Date?;var onSince:Date?;var snoozeUntil:Date?;var alarm="";var longDone=false
 var pocketState="";var streamState="";var ecState="";var soundTimer:Timer?;var blinkTimer:Timer?;var blink=false;let ecamm=EcammWatch()
 var item:NSStatusItem!;let mStatus=NSMenuItem(title:"",action:nil,keyEquivalent:"");let mBack=NSMenuItem(title:"Back to where I was",action:#selector(backPos),keyEquivalent:"");let mMute=NSMenuItem(title:"Mute alarm sound",action:#selector(toggleMute),keyEquivalent:"")
 var muted:Bool{get{UserDefaults.standard.bool(forKey:"muteSound")}set{UserDefaults.standard.set(newValue,forKey:"muteSound")}}
// Live preview of the Pocket's picture. Our own session must never count as "in use": in-use comes only from Zoom/Ecamm checks (tick), the stream flag is log-only.
 var cam:AVCaptureSession?;let camBox=CamView();let gridV=GridView();var gridBtn:NSButton!;let mGrid=NSMenuItem(title:"Rule-of-thirds grid",action:#selector(toggleGrid),keyEquivalent:"");var gridOn:Bool{get{UserDefaults.standard.bool(forKey:"gridOn")}set{UserDefaults.standard.set(newValue,forKey:"gridOn")}};let camMsgL=NSTextField(labelWithString:"Camera off");var camBtn:NSButton!;var camLastMsg="";let mCam=NSMenuItem(title:"Show camera preview",action:#selector(toggleCam),keyEquivalent:"");var camLayer:AVCaptureVideoPreviewLayer?
 var camOn:Bool{get{UserDefaults.standard.bool(forKey:"previewOn")}set{UserDefaults.standard.set(newValue,forKey:"previewOn")}}
 let baseH:CGFloat=706
 let frameProbe=FrameProbe();var camShift:CGFloat=0;var pw:CGFloat{(baseH*16/9).rounded()}
 var camLeft:Bool{get{UserDefaults.standard.string(forKey:"previewSide")=="left"}set{UserDefaults.standard.set(newValue ? "left":"right",forKey:"previewSide")}}
 var sideSeg:NSSegmentedControl!;let mSide=NSMenuItem(title:"",action:#selector(swapSide),keyEquivalent:"")
 // The control column keeps its on-screen position: the panel grows or shrinks on the preview's side only.
 func fit(){let cx=w.frame.minX+camShift;let top=w.frame.maxY;let ns:CGFloat=camOn&&camLeft ? pw:0;let dx=ns-camShift;if dx != 0{for sv in w.contentView!.subviews where sv !== camBox{sv.setFrameOrigin(NSPoint(x:sv.frame.minX+dx,y:sv.frame.minY))}};camShift=ns
  w.setContentSize(NSSize(width:244+(camOn ? pw:0),height:baseH));w.setFrameOrigin(NSPoint(x:cx-ns,y:top-w.frame.height));camBox.frame=NSRect(x:camLeft ? 0:244,y:0,width:pw,height:baseH);CATransaction.begin();CATransaction.setDisableActions(true);camLayer?.frame=camBox.bounds;CATransaction.commit();camMsgL.frame=NSRect(x:10,y:baseH/2-20,width:pw-20,height:40);camBox.needsLayout=true;camBox.layoutSubtreeIfNeeded();camBox.isHidden = !camOn;gridV.frame=camBox.bounds;gridV.isHidden = !(camOn&&gridOn);gridV.needsDisplay=true;mGrid.state=gridOn ? .on:.off;gridBtn?.state=gridOn ? .on:.off;gridBtn?.bezelColor=gridOn ? NSColor.systemYellow:nil;camBtn.title=camOn ? "Hide preview":"Show preview";mCam.state=camOn ? .on:.off;sideSeg.selectedSegment=camLeft ? 0:1;mSide.title="Preview on the "+(camLeft ? "left (move to right)":"right (move to left)")}
 @objc func swapSide(){camLeft.toggle();log("preview side \(camLeft ? "left":"right")");fit()}
 @objc func sideSegChanged(_ g:NSSegmentedControl){let l=g.selectedSegment==0;if l != camLeft{camLeft=l;log("preview side \(l ? "left":"right")");fit()}}
 var gridUserOff:Bool{get{UserDefaults.standard.bool(forKey:"gridUserOff")}set{UserDefaults.standard.set(newValue,forKey:"gridUserOff")}};var quietMove=false
 @objc func toggleGrid(){gridOn.toggle();gridUserOff = !gridOn;log(gridOn ? "grid on (by you)":"grid off (by you; stays off)");fit()}
 func gridAuto(){guard !quietMove,!gridOn,!gridUserOff else{return};gridOn=true;log("grid on (auto: controls used)");fit()}
 @objc func toggleCam(){camOn.toggle();log("preview toggle \(camOn ? "on":"off")");fit();camSync(pocketOn())}
 func camMsg(_ t:String){camMsgL.stringValue=t;camMsgL.isHidden=false;camLayer?.isHidden=true}
 func camLogOnce(_ t:String){if t != camLastMsg{log(t);camLastMsg=t}}
 func stopCam(_ why:String){guard let s=cam else{return};cam=nil;camLayer?.removeFromSuperlayer();camLayer=nil;DispatchQueue.global().async{s.stopRunning()};log("preview stopped (\(why))")}
 func startCam(){switch AVCaptureDevice.authorizationStatus(for:.video){
  case .denied,.restricted:camMsg("Camera access is off: System Settings → Privacy & Security → Camera");camLogOnce("preview: camera access denied");return
  case .notDetermined:camMsg("Waiting for camera permission…");camLogOnce("preview: asking for camera permission");AVCaptureDevice.requestAccess(for:.video){_ in DispatchQueue.main.async{self.camLastMsg="";self.camSync(pocketOn())}};return
  default:break}
  let ds=AVCaptureDevice.DiscoverySession(deviceTypes:[.builtInWideAngleCamera,.external],mediaType:.video,position:.unspecified).devices
  let names=ds.map{"\($0.localizedName) [\($0.modelID)]"}.joined(separator:", ")
  guard let d=ds.first(where:{let t=($0.localizedName+" "+$0.modelID).lowercased();return t.contains("pocket")||t.contains("vendorid_11427")}) else{camMsg("Camera off");camLogOnce("preview: no Pocket video device; saw: \(names.isEmpty ? "none":names)");return}
  guard let inp=try? AVCaptureDeviceInput(device:d) else{camMsg("Camera busy or unavailable");camLogOnce("preview: could not open \(d.localizedName)");return}
  let s=AVCaptureSession();guard s.canAddInput(inp) else{camMsg("Camera unavailable");camLogOnce("preview: cannot add input");return};s.addInput(inp)
  let fs=d.formats.map{f->(Int32,Int32,AVCaptureDevice.Format) in let q=CMVideoFormatDescriptionGetDimensions(f.formatDescription);return (q.width,q.height,f)}
  log("preview formats: "+Set(fs.map{"\($0.0)x\($0.1)"}).sorted().joined(separator:", "))
  let wide=fs.filter{$0.0*9==$0.1*16};if let pick=wide.first(where:{$0.0==1920}) ?? wide.max(by:{$0.0<$1.0}),(try? d.lockForConfiguration()) != nil{d.activeFormat=pick.2;d.unlockForConfiguration();log("preview format chosen: \(pick.0)x\(pick.1)")}else{log("preview format: no 16:9 format, left as is")}
  let q=CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription);log("preview active format: \(q.width)x\(q.height)\(q.height>q.width ? " (portrait: camera is in vertical mode; shown fitted, not rotated)":"")")
  let vo=AVCaptureVideoDataOutput();if s.canAddOutput(vo){vo.setSampleBufferDelegate(frameProbe,queue:DispatchQueue(label:"probe"));frameProbe.done=false;frameProbe.onFirst={[weak s,weak vo] t in DispatchQueue.main.async{log(t);if let s,let vo{s.removeOutput(vo)}}};s.addOutput(vo)}
  let l=AVCaptureVideoPreviewLayer(session:s);l.videoGravity = .resizeAspectFill;l.backgroundColor=Theme.camBackdrop.cgColor;CATransaction.begin();CATransaction.setDisableActions(true);l.frame=camBox.bounds;l.autoresizingMask=[.layerWidthSizable,.layerHeightSizable];camBox.wantsLayer=true;camBox.layer!.addSublayer(l);CATransaction.commit();camLayer=l;log("preview layer \(Int(camBox.bounds.width))x\(Int(camBox.bounds.height)) pt");camMsgL.isHidden=true;cam=s
  DispatchQueue.global().async{s.startRunning()};camLastMsg="";log("preview started: \(d.localizedName) [\(d.modelID)]")}
 func camSync(_ on:Bool){let want=camOn&&w.isVisible&&on
  if want{if cam==nil{startCam()}}else{stopCam(!camOn ? "toggle off":!w.isVisible ? "panel hidden":"Pocket off");camLastMsg="";if camOn{camMsg("Camera off")}}}
 func tick(){ecamm.poll();let on=pocketOn();cameraEdge(on);var use=false;var why=""
  if ecamm.state != ecState{log("Ecamm Live \(ecamm.state)\(ecamm.state.hasPrefix("open") ? " (not counted as in use)":"")");ecState=ecamm.state}
  if on{if procRunning("CptHost"){use=true;why="Zoom call"}else if ecamm.state=="live or recording"{use=true;why="Ecamm Live"}}
  let o=on ? pocketStreamOpen():nil;let ss = !on ? "":o==nil ? "unreadable":o! ? "open in some app":"closed";if ss != streamState{if !ss.isEmpty{log("camera stream \(ss)\(cam != nil&&o==true ? " (our own preview may be the reader)":"") (information only)")};streamState=ss}
  let st = !on ? "off":use ? "in use (\(why))":"on, not in use";if st != pocketState{log("pocket \(st)");pocketState=st}
  camSync(on);let now=Date()
  if !on{idleSince=nil;onSince=nil;snoozeUntil=nil;sessionEnd=nil;longDone=false;closeAsk();stopAlarm("camera off")}
  else{if onSince==nil{onSince=now;startSession(now)}
   if let s=snoozeUntil,now>=s{snoozeUntil=nil;log("snooze over; idle clock restarted")}
   if snoozeUntil != nil||use{idleSince=nil;if use,red{stopAlarm("camera in use")}}
   // While a session is set it replaces the idle alarm. A Zoom call or live Ecamm holds the flash until it ends.
   else if let e=sessionEnd{idleSince=nil;if now>=e,alarm != "session"{if now.timeIntervalSince(onSince!)>=longMinutes*60{longDone=true};startAlarm("session")}}
   else{if idleSince==nil{idleSince=now};if alarm != "idle",now.timeIntervalSince(idleSince!)>=idleMinutes*60{startAlarm("idle")}}
   if snoozeUntil==nil,alarm=="",!longDone,sessionEnd.map({now>=$0}) ?? true,now.timeIntervalSince(onSince!)>=longMinutes*60{startAlarm("long")}}
  paintAlarm()}
 var sessionLen=sessionDefault;var sessionEnd:Date?;var askW:NSPanel?;var askBtns:[NSButton]=[];var askTimer:Timer?
 var red:Bool{alarm=="idle"||alarm=="session"}
 func startSession(_ now:Date){sessionLen=sessionDefault;sessionEnd=now.addingTimeInterval((sessionDefault+sessionGrace)*60);log("camera session: \(dur(sessionLen)) by default, flashes at \(hm(sessionEnd!))");ask()}
 // Counted from camera-on; if that moment has already passed (picked late, from the menu), counted from now.
 func setSession(_ m:Double){guard let s=onSince else{return};let now=Date();var e=s.addingTimeInterval((m+sessionGrace)*60);if e<=now{e=now.addingTimeInterval((m+sessionGrace)*60)}
  sessionLen=m;sessionEnd=e;snoozeUntil=nil;idleSince=nil;stopAlarm("new camera time chosen");log("camera session: \(dur(m)) chosen, flashes at \(hm(e))");paintAlarm()}
 @objc func picked(_ b:NSButton){setSession(sessionChoices[b.tag]);closeAsk()}
 @objc func askAgain(){if onSince != nil{ask()}}
 func closeAsk(){askTimer?.invalidate();askTimer=nil;askW?.orderOut(nil)}
 func makeAsk(){let p=NSPanel(contentRect:NSRect(x:0,y:0,width:404,height:92),styleMask:[.titled,.closable,.utilityWindow,.nonactivatingPanel],backing:.buffered,defer:false)
  p.title="Pocket 4";Theme.apply(p);p.isReleasedWhenClosed=false;p.level = .statusBar;p.hidesOnDeactivate=false;p.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary]
  let l=NSTextField(labelWithString:"How long are you using the camera for?");l.frame=NSRect(x:14,y:62,width:376,height:20);l.alignment = .center;l.font=NSFont.systemFont(ofSize:14,weight:.medium);p.contentView!.addSubview(l)
  askBtns=sessionChoices.enumerated().map{i,m in let n=NSButton(title:sessionNames[i],target:self,action:#selector(picked(_:)));n.tag=i;n.frame=NSRect(x:14+CGFloat(i)*95,y:14,width:91,height:36);n.bezelStyle = .regularSquare;n.font=NSFont.systemFont(ofSize:14,weight:.medium);n.toolTip="Red flash \(Int(m+sessionGrace)) min after the camera came on.";p.contentView!.addSubview(n);return n};askW=p}
 // The question never blocks anything. Ignored for 2 minutes it closes itself and the 1 hour already set applies.
 func ask(){if askW==nil{makeAsk()};guard let p=askW else{return}
  for (i,n) in askBtns.enumerated(){let sel=sessionChoices[i]==sessionLen;n.title=(sel ? "✓ ":"")+sessionNames[i];n.wantsLayer=true;n.layer?.cornerRadius=8;n.layer?.borderWidth=sel ? 3:0;n.layer?.borderColor=NSColor.systemYellow.cgColor;n.font=NSFont.systemFont(ofSize:14,weight:sel ? .bold:.regular);n.setAccessibilityValue(sel ? "selected":"")}
  if let s=NSScreen.main{p.setFrameOrigin(NSPoint(x:s.visibleFrame.midX-p.frame.width/2,y:s.visibleFrame.maxY-p.frame.height-60))}
  p.orderFrontRegardless();askTimer?.invalidate();askTimer=Timer.scheduledTimer(withTimeInterval:120,repeats:false){_ in self.closeAsk()}}
 func statusText()->String{
  if alarm=="session"{return "Your \(dur(sessionLen)) is up (+\(mins(sessionGrace)) min). Turn it off."}
  if alarm=="idle"{return "Pocket 4 on and unused for \(mins(idleMinutes)) min. Turn it off."}
  if alarm=="long"{return "Pocket 4 on for \(dur(longMinutes)). Check it's not hot."}
  if pocketState=="off"{return "Pocket 4 is off. No alarm."}
  if let s=snoozeUntil{return "Snoozed until \(hm(s))"}
  if pocketState.hasPrefix("in use"){return pocketState.contains("Zoom") ? "In a Zoom call, no alarm":"Ecamm Live is live, no alarm"}
  if let e=sessionEnd{return "\(dur(sessionLen)) on camera. Flashes at \(hm(e))."}
  let left=idleMinutes*60-Date().timeIntervalSince(idleSince ?? Date());return "Off-alarm in \(max(1,Int((left/60).rounded(.up)))) min"}
 func paintAlarm(){let t=statusText();aLbl.stringValue=t;mStatus.title=t;item.button?.toolTip="Pocket 4: "+t
  aLbl.textColor = red ? Theme.bad:alarm=="long" ? Theme.warn:Theme.subtext;aLbl.font=NSFont.systemFont(ofSize:12,weight:alarm.isEmpty ? .regular:.bold)}
 // The pulse is the main signal: the panel glows (red, about once a second; amber and slower for the 2 h reminder) and the menu-bar camera blinks.
 func attention(){let v=w.contentView!;v.wantsLayer=true;let l=v.layer!;l.removeAllAnimations();blinkTimer?.invalidate();blinkTimer=nil;item.button?.contentTintColor=nil;item.button?.alphaValue=1
  guard !alarm.isEmpty else{l.borderWidth=0;l.backgroundColor=nil;w.level = .floating;return}
  let c:NSColor = red ? .systemRed:.systemOrange;let strong=red;l.borderWidth=strong ? 5:3;l.borderColor=c.cgColor
  let bg=CABasicAnimation(keyPath:"backgroundColor");bg.fromValue=c.withAlphaComponent(0.02).cgColor;bg.toValue=c.withAlphaComponent(strong ? 0.28:0.16).cgColor
  let bd=CABasicAnimation(keyPath:"borderColor");bd.fromValue=c.withAlphaComponent(0.15).cgColor;bd.toValue=c.cgColor
  for a in [bg,bd]{a.duration=strong ? 0.5:0.9;a.autoreverses=true;a.repeatCount = .infinity;a.timingFunction=CAMediaTimingFunction(name:.easeInEaseOut);l.add(a,forKey:a.keyPath)}
  w.level = strong ? .statusBar:.floating;w.orderFrontRegardless()
  blinkTimer=Timer.scheduledTimer(withTimeInterval:strong ? 0.5:0.9,repeats:true){_ in self.blink.toggle();self.item.button?.contentTintColor=c;self.item.button?.alphaValue=self.blink ? 1:0.35}}
 func notify(_ title:String,_ msg:String){let p=Process();p.executableURL=URL(fileURLWithPath:"/usr/bin/osascript");p.arguments=["-e","display notification \"\(msg)\" with title \"\(title)\""];try? p.run()}
 func startAlarm(_ k:String){alarm=k;soundTimer?.invalidate();soundTimer=nil;let t=statusText()
  if red{let title=k=="session" ? "Pocket 4: camera time is up":"Pocket 4 is still on";log(k=="session" ? "session alarm: \(dur(sessionLen)) + \(mins(sessionGrace)) min is up":"idle alarm: on and unused for \(mins(idleMinutes)) min");notify(title,t);pushPhone((ProcessInfo.processInfo.environment["POCKET_IDLE_MINUTES"] != nil ? "Test: ":"")+title,t);beep(first:true);soundTimer=Timer.scheduledTimer(withTimeInterval:60,repeats:true){_ in self.beep(first:false)}}
  else{log("long-use reminder: on for \(dur(longMinutes))");notify("Pocket 4 has been on a while",t)}
  attention();paintAlarm()}
 func beep(first:Bool){if muted{if first{log("alarm sound muted")};return};let ok=NSSound(named:"Glass")?.play() ?? false;if first{log("alarm sound Glass \(ok ? "played":"failed"), repeats every 60 s")}}
 func stopAlarm(_ why:String){guard !alarm.isEmpty else{return};log("\(red ? "alarm":"long-use reminder") stopped: \(why)");alarm="";soundTimer?.invalidate();soundTimer=nil;attention()}
 func snooze(_ m:Double){let u=Date().addingTimeInterval(m*60);snoozeUntil=u;idleSince=nil;stopAlarm("snoozed");log("snooze until \(hm(u))");paintAlarm()}
 @objc func snooze30(){snooze(30)}
 @objc func snooze60(){snooze(60)}
 @objc func snooze120(){snooze(120)}
 @objc func turnedOff(){if alarm=="long"{longDone=true};if alarm=="session"{sessionEnd=nil};if !alarm.isEmpty{stopAlarm("\"I've turned it off\" pressed");if pocketState != "off"{idleSince=Date();log("camera still on; idle clock restarted")}};paintAlarm()}
 @objc func toggleMute(){muted.toggle();mMute.state=muted ? .on:.off;log("alarm sound \(muted ? "muted":"unmuted")")}
 @objc func showPanel(){w.orderFrontRegardless();camSync(pocketOn())}
 // Quit means quit: nothing relaunches Pocket Rocket (my-app only starts it on request), so it stays closed until David opens it again.
 @objc func quit(_ s:Any?){let e=NSApp.currentEvent;log("quit (\(e?.type == .keyDown ? "Cmd+Q":s is NSButton ? "panel button":"menu-bar menu"))");NSApp.terminate(nil)}
 let quitTip="Quits Pocket Rocket: the panel, the menu-bar camera and the it's-still-on alarm. The camera, Prompter and Teletubby stay as they are. Open it again from Spotlight. Shortcut: ⌘Q."
 let tips=["No alarm for the next 30 minutes. Then it flashes if your camera time is up.","No alarm for the next hour. Then it flashes if your camera time is up.","No alarm for the next two hours. Then it flashes if your camera time is up.","Silences the alarm. If the camera is in fact still on, the idle clock starts again from zero."]
 func menuBar(){item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength);item.button?.image=NSImage(systemSymbolName:"camera.fill",accessibilityDescription:"Pocket 4")
  let m=NSMenu();mStatus.isEnabled=false;m.addItem(mStatus);m.addItem(.separator())
  for (i,(t,a)) in [("Snooze 30 min",#selector(snooze30)),("Snooze 1 h",#selector(snooze60)),("Snooze 2 h",#selector(snooze120)),("I've turned it off",#selector(turnedOff))].enumerated(){let n=NSMenuItem(title:t,action:a,keyEquivalent:"");n.target=self;n.toolTip=tips[i];m.addItem(n)}
  let how=NSMenuItem(title:"How long on camera…",action:#selector(askAgain),keyEquivalent:"");how.target=self;how.toolTip="Asks again how long you are using the camera for. The red flash comes at that time plus \(Int(sessionGrace)) min.";m.addItem(how)
  m.addItem(.separator())
  mBack.target=self;m.addItem(mBack);mAuto.target=self;mAuto.state=autoRestore ? .on:.off;mAuto.toolTip="When the Pocket 4 turns on, move it to the remembered position after a few seconds.";m.addItem(mAuto)
  mCam.target=self;mCam.state=camOn ? .on:.off;mCam.toolTip="Shows the Pocket 4 live picture at the top of the panel. The camera is only held open while it is showing.";m.addItem(mCam);mGrid.target=self;m.addItem(mGrid);mSide.target=self;m.addItem(mSide)
  m.addItem(.separator());mMute.target=self;mMute.state=muted ? .on:.off;mMute.toolTip="Keeps the alarm silent. The panel and this camera icon still pulse.";m.addItem(mMute)
  let sp=NSMenuItem(title:"Show Pocket 4 panel",action:#selector(showPanel),keyEquivalent:"");sp.target=self;m.addItem(sp)
  m.addItem(.separator());for i in prompterMenuItems(){m.addItem(i)}
  m.addItem(.separator());let q=NSMenuItem(title:"Quit Pocket Rocket",action:#selector(quit(_:)),keyEquivalent:"q");q.target=self;q.toolTip=quitTip;m.addItem(q);m.delegate=self;item.menu=m
  let mm=NSMenu(),am=NSMenuItem();am.submenu=NSMenu();let cq=NSMenuItem(title:"Quit Pocket Rocket",action:#selector(quit(_:)),keyEquivalent:"q");cq.target=self;am.submenu!.addItem(cq);mm.addItem(am);NSApp.mainMenu=mm}
 func applicationDidFinishLaunching(_ n:Notification){
  w=NSPanel(contentRect:NSRect(x:0,y:0,width:244,height:706),styleMask:[.titled,.closable,.utilityWindow,.nonactivatingPanel],backing:.buffered,defer:false)
  w.delegate=self;Theme.apply(w);log("start");w.title="Pocket 4";w.level = .floating;w.hidesOnDeactivate=false;w.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary];w.isMovableByWindowBackground=true
  let v=w.contentView!
  label.frame=NSRect(x:12,y:408,width:224,height:22);label.font=NSFont.systemFont(ofSize:13);v.addSubview(label)
  _=b("▲",#selector(up),90,232);_=b("◀",#selector(left),22,186);b("●",#selector(center),90,186).isContinuous=false;_=b("▶",#selector(right),158,186);_=b("▼",#selector(down),90,140)
  let seg=NSSegmentedControl(labels:["1°","3°","10°"],trackingMode:.selectOne,target:self,action:#selector(st(_:)));seg.selectedSegment=1;seg.frame=NSRect(x:42,y:224,width:160,height:26);v.addSubview(seg)
  _=b("−",#selector(zout),22,50);_=b("+",#selector(zin),158,50)
  let zl=NSTextField(labelWithString:"Zoom");zl.frame=NSRect(x:100,y:182,width:50,height:20);v.addSubview(zl)
  slider.frame=NSRect(x:22,y:136,width:200,height:24);slider.target=self;slider.action=#selector(zs(_:));slider.isContinuous=false;v.addSubview(slider)
  pBtn=row(pLbl,#selector(togglePrompter),86,"Turns the Prompter screen on or off (Elgato Studio's Prompter power; Studio must be running), then says what is on it: the script name, or what is missing. While it is off the Mac loses that display, so windows on it move to another screen.")
  mBtn=row(mLbl,#selector(toggleScreen),48,"Elgato Studio runs the Prompter. Script: Studio shows its script (pick it in Studio's script list; Send to Prompter saves it there). Display: the Prompter is a normal monitor for your Mac windows. Turn on opens Studio; Pocket Rocket never quits it (it also runs the cameras).")
  sBtn=row(sLbl,#selector(toggleScript),10,"Starts Teletubby and shows its window, or quits it. It refuses to quit while you are using the prompter.")
  for s in v.subviews{s.setFrameOrigin(NSPoint(x:s.frame.minX,y:s.frame.minY+112))}
  for s in v.subviews where s.frame.minY>=240{s.setFrameOrigin(NSPoint(x:s.frame.minX,y:s.frame.minY+36))}
  backBtn=NSButton(title:"Back to where I was",target:self,action:#selector(backPos));backBtn.frame=NSRect(x:14,y:244,width:216,height:30);backBtn.bezelStyle = .regularSquare;backBtn.font=NSFont.systemFont(ofSize:13,weight:.medium);v.addSubview(backBtn)
  aLbl.frame=NSRect(x:14,y:74,width:216,height:32);aLbl.maximumNumberOfLines=2;aLbl.toolTip="The Pocket 4 never turns itself off and overheats. When it comes on you are asked how long you need it (1 hour if you ignore it). \(Int(sessionGrace)) min after that time, outside a Zoom call or live Ecamm, this panel pulses red, comes to the front, your phone gets a push and a sound plays every minute. Once you dismiss that, \(mins(idleMinutes)) unused minutes flashes it again. After \(dur(longMinutes)) on, it pulses amber once as a reminder to check the heat.";v.addSubview(aLbl)
  for (i,(t,a,x)) in [("30 min",#selector(snooze30),14.0),("1 h",#selector(snooze60),88),("2 h",#selector(snooze120),162)].enumerated(){let n=NSButton(title:t,target:self,action:a);n.frame=NSRect(x:x,y:40,width:68,height:30);n.bezelStyle = .regularSquare;n.font=NSFont.systemFont(ofSize:13,weight:.medium);n.toolTip=tips[i];v.addSubview(n)}
  let off=NSButton(title:"I've turned it off",target:self,action:#selector(turnedOff));off.frame=NSRect(x:14,y:6,width:150,height:30);off.bezelStyle = .regularSquare;off.font=NSFont.systemFont(ofSize:13,weight:.medium);off.toolTip=tips[3];v.addSubview(off)
  let qb=NSButton(title:"Quit",target:self,action:#selector(quit(_:)));qb.frame=NSRect(x:170,y:6,width:60,height:30);qb.bezelStyle = .regularSquare;qb.font=NSFont.systemFont(ofSize:12);qb.toolTip=quitTip;v.addSubview(qb)
  camBtn=NSButton(title:"Show preview",target:self,action:#selector(toggleCam));camBtn.frame=NSRect(x:14,y:588,width:96,height:26);camBtn.bezelStyle = .regularSquare;camBtn.font=NSFont.systemFont(ofSize:13,weight:.medium);camBtn.toolTip="Shows the Pocket 4 live picture here so you can check your framing. Off by default; the camera is only held open while it shows.";v.addSubview(camBtn)
  sideSeg=NSSegmentedControl(labels:["◀","▶"],trackingMode:.selectOne,target:self,action:#selector(sideSegChanged(_:)));sideSeg.frame=NSRect(x:174,y:588,width:56,height:26);sideSeg.toolTip="Puts the camera preview on the left or right of the controls. The controls stay where they are.";v.addSubview(sideSeg)
  gridBtn=NSButton(title:"#",target:self,action:#selector(toggleGrid));gridBtn.frame=NSRect(x:113,y:588,width:28,height:26);gridBtn.bezelStyle = .regularSquare;gridBtn.setButtonType(.pushOnPushOff);gridBtn.font=NSFont.systemFont(ofSize:14,weight:.medium);gridBtn.toolTip="Rule-of-thirds lines over the preview.";v.addSubview(gridBtn)
  camBox.wantsLayer=true;camBox.layer!.backgroundColor=Theme.camBackdrop.cgColor;camBox.layer!.masksToBounds=true;camMsgL.alignment = .center;camMsgL.textColor = Theme.text;camMsgL.font=NSFont.systemFont(ofSize:12);camMsgL.cell?.wraps=true;camMsgL.maximumNumberOfLines=4;camMsgL.cell?.lineBreakMode = .byWordWrapping;camBox.addSubview(camMsgL);gridV.wantsLayer=true;gridV.layer!.zPosition=10;gridV.autoresizingMask=[.width,.height];camBox.addSubview(gridV);v.addSubview(camBox)
  helpBtn=NSButton(title:"?",target:self,action:#selector(toggleHelp));helpBtn.frame=NSRect(x:144,y:588,width:27,height:26);helpBtn.bezelStyle = .regularSquare;helpBtn.setButtonType(.pushOnPushOff);helpBtn.font=NSFont.systemFont(ofSize:14,weight:.bold);helpBtn.toolTip="Help: what Prompter and Elgato Studio are, which mode you are in, and what each button does. Press again to close.";v.addSubview(helpBtn)
  // Room for the Prompter's message line: everything above the alarm text moves up 58.
  for s in v.subviews where s !== camBox&&s.frame.minY>=110{s.setFrameOrigin(NSPoint(x:s.frame.minX,y:s.frame.minY+58))}
  evBtn=NSButton(title:"Events",target:self,action:#selector(toggleEvents));evBtn.frame=NSRect(x:14,y:676,width:216,height:26);evBtn.bezelStyle = .regularSquare;evBtn.setButtonType(.pushOnPushOff);evBtn.font=NSFont.systemFont(ofSize:13,weight:.medium);evBtn.toolTip="Shows a list of devices as they are unplugged or plugged back in (QuadCast, Stream Deck, T7, monitors, dock links), newest on top. Press again to close.";v.addSubview(evBtn)
  pMsg.frame=NSRect(x:14,y:144,width:216,height:34);pMsg.font=NSFont.systemFont(ofSize:11);pMsg.maximumNumberOfLines=3;pMsg.cell?.truncatesLastVisibleLine=true;v.addSubview(pMsg)
  studioBtn=NSButton(title:"Open Elgato Studio",target:self,action:#selector(openStudio));studioBtn.frame=NSRect(x:14,y:112,width:216,height:28);studioBtn.bezelStyle = .regularSquare;studioBtn.font=NSFont.systemFont(ofSize:13,weight:.medium);studioBtn.toolTip="Opens Elgato Studio and brings it to the front, so you can pick a script for the Prompter.";studioBtn.isHidden=true;v.addSubview(studioBtn)
  menuBar();paintSaved()
  log("idle alarm after \(mins(idleMinutes)) min, long-use reminder after \(dur(longMinutes))")
  if !w.setFrameUsingName("pocket4"),let s=NSScreen.main{w.setFrameOrigin(NSPoint(x:s.visibleFrame.midX-122,y:s.visibleFrame.midY-160))}
  w.setContentSize(NSSize(width:244,height:baseH));if let f=w.screen?.visibleFrame,w.frame.minY<f.minY{w.setFrameOrigin(NSPoint(x:w.frame.minX,y:f.minY))};w.setFrameAutosaveName("pocket4");fit();read();refresh();w.orderFrontRegardless()
  Timer.scheduledTimer(withTimeInterval:3,repeats:true){_ in self.read()}
  Timer.scheduledTimer(withTimeInterval:8,repeats:true){_ in self.refresh()}
  tick();Timer.scheduledTimer(withTimeInterval:5,repeats:true){_ in self.tick()}
  deviceWatch.onEvents={[unowned self] es in self.addEvents(es)};deviceWatch.start()
 }
 func applicationShouldTerminateAfterLastWindowClosed(_ s:NSApplication)->Bool{false}
 func applicationShouldHandleReopen(_ s:NSApplication,hasVisibleWindows f:Bool)->Bool{log("reopen");w.orderFrontRegardless();camSync(pocketOn());return true}
 func applicationWillTerminate(_ n:Notification){if pocketOn(){saveLast("quit with the camera on")};log("terminate")}
 func windowWillClose(_ n:Notification){log("window closed");DispatchQueue.main.async{self.camSync(pocketOn())}}
}
if devicesCLI(CommandLine.arguments){}  // --devices-scan / --devices-calibrate run headless and exit (DeviceWatch.swift)
let deviceWatch=DeviceWatch()
let a=NSApplication.shared;let d=C();a.delegate=d;a.setActivationPolicy(.accessory);a.run()
