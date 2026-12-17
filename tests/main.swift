// Appended to a copy of PocketRocket.swift by tests/run.sh (camera, USB, sound, push and windows are faked).
var fails=0
asyncCtl=false
func check(_ ok:Bool,_ m:String){print((ok ? "PASS ":"FAIL ")+m);if !ok{fails+=1}}
func cam(_ zoom:Int,_ pan:Int,_ tilt:Int){try! "\(zoom) \(pan) \(tilt)".write(toFile:fakeState,atomically:true,encoding:.utf8)}
func at()->[Int]{(try! String(contentsOfFile:fakeState,encoding:.utf8)).split(whereSeparator:{$0==" "||$0=="\n"}).map{Int($0)!}}
func slot(_ d:C)->[Int]{let p=d.saved ?? [:];return [p["zoom"] ?? -1,p["pan"] ?? -1,p["tilt"] ?? -1]}
let app=NSApplication.shared;app.setActivationPolicy(.prohibited);app.appearance=NSAppearance(named:.aqua)
UserDefaults.standard.removePersistentDomain(forName:ProcessInfo.processInfo.processName)
let d=C();d.gridUserOff=true
d.w=NSPanel(contentRect:NSRect(x:0,y:0,width:244,height:618),styleMask:[.titled],backing:.buffered,defer:true);Theme.apply(d.w)
d.item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength);d.backBtn=NSButton()
let good=[191,-21600,-32400]
func tickRead(){d.tick();d.read()}

print("--- back to where I was")
fakeOn=false;tickRead()
fakeOn=true;cam(100,0,0);tickRead();d.onSince=Date().addingTimeInterval(-5)
cam(good[0],good[1],good[2]);d.read();fakeOn=false;d.tick()
check(slot(d)==good,"camera off saves the position \(slot(d))")
fakeOn=true;cam(100,0,0);d.tick();d.onSince=Date().addingTimeInterval(-5);d.read()
d.step=3;d.left();d.zin();RunLoop.current.run(until:Date().addingTimeInterval(2.5))
check(slot(d)==good,"moving and zooming, then waiting 2.5 s, leaves the slot alone \(slot(d))")
let moved=at();d.backPos()
check(at()==good,"Back goes to the saved position \(at())")
check(slot(d)==moved,"...and saves where you were, before jumping \(slot(d))")
d.backPos();check(at()==moved,"Back again returns \(at())")
let centred=[moved[0],0,0]
d.center();check(at()==centred && slot(d)==moved,"centre saves the place it left \(slot(d))")
d.center();check(slot(d)==moved,"centre twice does not overwrite it with the centred view \(slot(d))")
cam(100,0,0);d.backPos();check(at()==moved && slot(d)==moved,"Back from the power-on default keeps the slot \(at())")
cam(100,0,0);d.read();fakeOn=false;d.tick();check(slot(d)==moved,"camera off at the default keeps the slot \(slot(d))")

print("--- wake edge")
check(isWakeEdge(prev:false,now:true),"off->on is a wake")
check(!isWakeEdge(prev:true,now:true),"on->on is not")
check(!isWakeEdge(prev:nil,now:true),"launch while on (unknown) is not")
check(!isWakeEdge(prev:true,now:false),"on->off is not")
check(!isWakeEdge(prev:false,now:false),"off->off is not")
let w0=d.wakes
d.wasOn=nil;d.cameraEdge(true);check(d.wakes==w0,"launch-while-on does not raise")
d.cameraEdge(true);check(d.wakes==w0,"on->on does not raise")
d.cameraEdge(false);d.cameraEdge(true);check(d.wakes==w0+1,"off->on raises once (\(d.wakes-w0))")
d.cameraEdge(true);check(d.wakes==w0+1,"staying on does not raise again")

print("--- session timer")
d.tick();fakeOn=true;d.tick()
func lead()->Int{Int((d.sessionEnd!.timeIntervalSince(d.onSince!)/60).rounded())}
check(d.sessionLen==60 && lead()==70,"camera on: 1 hour by default, flash at 70 min")
check(d.askW?.isVisible==true,"the question is shown")
if let v=d.askW?.contentView,let rep=v.bitmapImageRepForCachingDisplay(in:v.bounds){v.cacheDisplay(in:v.bounds,to:rep);try? rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:shot))}
for (i,want) in [40,70,100,130].enumerated(){d.picked(d.askBtns[i]);check(lead()==want,"\(d.askBtns[i].title): flash at \(want) min (got \(lead()))")}
d.setSession(60)
func age(_ m:Double){d.onSince=Date().addingTimeInterval(-m*60);d.sessionEnd=d.onSince!.addingTimeInterval((d.sessionLen+10)*60)}
age(69);d.idleSince=Date().addingTimeInterval(-3600);d.tick();check(d.alarm=="","69 min, unused: nothing flashes (idle alarm replaced) '\(d.alarm)'")
age(71);fakeCall=true;d.tick();check(d.alarm=="","71 min in a Zoom call: held")
fakeCall=false;d.tick();check(d.alarm=="session","71 min, call over: red flash")
d.snooze(30);d.tick();check(d.alarm=="","snooze silences it")
d.snoozeUntil=Date().addingTimeInterval(-1);d.tick();check(d.alarm=="session","snooze over: flashes again")
d.turnedOff();d.tick();check(d.alarm=="" && d.sessionEnd==nil,"\"I've turned it off\" ends the session")
d.idleSince=Date().addingTimeInterval(-31*60);d.tick();check(d.alarm=="idle","camera still on 31 min later: the idle alarm is back")
fakeOn=false;d.tick();check(d.alarm=="" && d.sessionEnd==nil && d.askW?.isVisible==false,"camera off clears everything")
fakeOn=true;d.tick();d.setSession(120);d.onSince=Date().addingTimeInterval(-125*60);d.sessionEnd=d.onSince!.addingTimeInterval(130*60);d.tick();check(d.alarm=="","2 hour session at 125 min: no 2 h amber reminder before 130")
d.onSince=Date().addingTimeInterval(-141*60);d.sessionEnd=Date().addingTimeInterval(-1);d.setSession(30);check(abs(d.sessionEnd!.timeIntervalSinceNow-40*60)<5,"picked late from the menu: counted from now")
d.soundTimer?.invalidate();fakeOn=false;d.tick()
print("--- Elgato Studio row")
check(studioRow("off")==("Elgato Studio is off","Turn on","elgato-on"),"Studio off: Turn on opens it")
check(studioRow("script")==("Studio: Script","Display","elgato-display"),"Script on the glass: the button goes to Display")
check(studioRow("display")==("Studio: Display","Script","elgato-script"),"Display: the button goes to Script")
check(studioRow("chat").verb=="elgato-script" && studioRow("chat").label=="Studio: Chat","Chat is shown; the button goes to Script")
check(studioRow("none").label=="Studio: no Prompter","no Prompter connected is said")
check(studioRow("").verb==nil && studioRow("unknown").verb==nil,"an unknown state never acts")
d.pBtn=NSButton();d.mBtn=NSButton();d.sBtn=NSButton();d.mState="display";d.paint();check(d.mLbl.stringValue=="Studio: Display" && d.mBtn.title=="Script","paint shows the Studio row")

print("--- prompter: never 'on' over a blank glass")
let fm=FileManager.default
func f(_ n:String,_ t:String?){let p=fakeDir+"/"+n;if let t{try! t.write(toFile:p,atomically:true,encoding:.utf8)}else{try? fm.removeItem(atPath:p)}}
func studio(_ script:String?,mode:String="script",power:Bool=true,playing:Bool=false,brightness:Int=100,contrast:Double=0.5){f("studio",script.map{"{\"running\":true,\"api\":true,\"device\":true,\"power\":\(power),\"mode\":\"\(mode)\",\"script\":\"\($0)\",\"playing\":\(playing),\"brightness\":\(brightness),\"contrast\":\(contrast)}"});f("elgato",script==nil ? nil:mode)}
// The UI pieces the real launch builds.
let cv=d.w.contentView!;d.pBtn=d.row(d.pLbl,#selector(C.togglePrompter),86,"");d.mBtn=d.row(d.mLbl,#selector(C.toggleScreen),48,"");d.sBtn=d.row(d.sLbl,#selector(C.toggleScript),10,"")
d.studioBtn=NSButton(title:"Open Elgato Studio",target:d,action:#selector(C.openStudio));cv.addSubview(d.pMsg);cv.addSubview(d.studioBtn)
d.settleTries=2;d.settleWait=0.01
var labels:[String]=[]
func press()->Say{let want=d.pState=="on" ? "off":"on";let (g,v)=d.pressPrompter(want);d.held=v;d.heldUntil=Date().addingTimeInterval(4);d.apply(g,"down",false);labels.append(d.pLbl.stringValue);return v}
f("display",nil);studio(nil);d.apply(readGlass(),"down",false)
check(d.pLbl.stringValue=="Prompter is off" && d.pBtn.title=="Turn on" && d.studioBtn.isHidden,"start: off, Turn on, no Studio button")
var v=press()
check(d.pState=="on" && v.kind=="warn" && v.msg.contains("Elgato Studio is off") && v.openStudio && !d.studioBtn.isHidden,"on with Studio off: says nothing draws a script, offers Open Elgato Studio: \(v.msg)")
d.openStudio();for _ in 0..<40 where !fm.fileExists(atPath:fakeDir+"/opened"){RunLoop.current.run(until:Date().addingTimeInterval(0.1))};check(fm.fileExists(atPath:fakeDir+"/opened"),"Open Elgato Studio opens Studio")
v=press();check(d.pState=="off" && d.pLbl.stringValue=="Prompter is off" && d.pBtn.title=="Turn on","off: label and button say off")
studio("");v=press()
check(v.msg=="Prompter on, no script loaded: open Elgato Studio and pick one." && v.openStudio && d.pLbl.stringValue=="Prompter on, no script","screen on, no script: \(v.msg)")
f("display",nil);studio("e01",playing:true);d.apply(readGlass(),"down",false);v=press()
check(v.kind=="ok" && d.pLbl.stringValue=="Prompter: e01" && v.msg=="Script showing: e01, scrolling." && d.studioBtn.isHidden,"script showing: names it \(v.msg)")
studio("e01");d.held=nil;d.apply(readGlass(),"down",false);check(d.pMsg.stringValue=="Script showing: e01, paused.","refresh follows Studio (paused)")
studio("e01",mode:"display");d.apply(readGlass(),"down",false);check(d.pMsg.stringValue.contains("Display mode, not Script"),"Studio in Display mode: says switch to Script")
f("studio","{\"running\":true,\"api\":false}");d.apply(readGlass(),"down",false);check(d.pLbl.stringValue=="Prompter on, not sure" && d.pMsg.stringValue.contains("can't be read"),"Studio running but unreadable: says it can't tell")
studio(nil);fakeTeleWindow=true;f("tele","up");d.apply(readGlass(),"up",true);check(d.pLbl.stringValue=="Prompter: Teletubby","Teletubby mode: the glass shows Teletubby")
fakeTeleWindow=false;f("tele",nil);studio("e01",mode:"display");d.apply(readGlass(),"down",false);check(d.mLbl.stringValue=="Studio: Display" && d.mBtn.title=="Script" && d.studioBtn.isHidden,"Display mode: the Studio row offers Script, no Open Studio button")
f("elgato",nil);studio("e01");f("display","");d.apply(readGlass(),"down",false);f("stuck","");v=press();check(v.kind=="bad" && d.pLbl.stringValue=="Prompter: didn't turn off","off that doesn't take: says so")
f("stuck",nil);v=press();f("display",nil);f("refuse","");v=press();check(v.kind=="bad" && d.pState=="off" && v.msg.hasPrefix("Couldn't turn the Prompter on"),"on refused: says so, stays off")
f("refuse",nil);f("dead","");v=press();check(v.kind=="bad" && d.pLbl.stringValue=="Prompter is off" && v.msg.contains("doesn't see its screen"),"on accepted but no screen appears: says so")
f("dead",nil);studio("e01",power:true);d.apply(readGlass(),"down",false)
check(!labels.contains("Prompter is on") && !labels.contains("Prompter on"),"no press ever labelled the row plain \"on\" \(labels)")
check(d.mLbl.stringValue=="Studio: Script" && d.mBtn.title=="Display","Elgato row reads Studio: Script, button Display")
f("elgato",nil);studio(nil);d.apply(readGlass(),"down",false);check(d.mLbl.stringValue=="Elgato Studio is off" && d.mBtn.title=="Turn on","...and says when Studio is off")

print("--- prompter guard: the light")
guardLogPath=fakeDir+"/guard.log";usbSeesPrompter={false};prompterUsbAge={42};bootSeconds={1000};frontApp={"Ecamm"};d.dlTries=2;d.dlWait=0.01
func glog()->String{(try? String(contentsOfFile:guardLogPath,encoding:.utf8)) ?? ""}
func fresh(){lastGuardAt=Date.distantPast;for n in ["dl-down","dl-started","nolist","bright","bright-stuck","refuse","dead","stuck"]{f(n,nil)}}
check(promptBrightness==100 && dimBelow==20,"target is 100, dim is below 20")
fresh();f("display","");studio("e01",brightness:1);f("bright","1")
var gg=guardCheck(readGlass(),why:"poll")
check(gg.brightness==100 && gg.fixedFrom==1 && (try! String(contentsOfFile:fakeDir+"/bright",encoding:.utf8)).hasPrefix("100"),"guard raises 1% to 100% and reads it back (\(gg.brightness ?? -1))")
let gl=glog()
check(gl.contains("brightness 1% -> 100%") && gl.contains("displaylink y") && gl.contains("studio mode script") && gl.contains("boot 1000 s") && gl.contains("42 s") && gl.contains("front app Ecamm"),"the log line has before/after, DisplayLink, mode, boot, USB age, front app: \(gl)")
check(say(gg).msg=="Prompter on but dim (1%): fixed to 100%." && say(gg).kind=="info","status says it was dim and fixed: \(say(gg).msg)")
let lines0=glog().split(separator:"\n").count
fresh();studio("e01",brightness:60);f("bright","60");gg=guardCheck(readGlass(),why:"poll")
check(gg.brightness==60 && gg.fixedFrom==nil && (try! String(contentsOfFile:fakeDir+"/bright",encoding:.utf8)).hasPrefix("60") && glog().split(separator:"\n").count==lines0,"guard leaves 60% alone and logs nothing")
studio("e01",brightness:20);gg=guardCheck(readGlass(),why:"poll");check(gg.fixedFrom==nil,"20% is the edge: not dim")
studio("e01",brightness:19);f("bright","19");gg=guardCheck(readGlass(),why:"poll");check(gg.fixedFrom==19,"19% is dim: fixed")
studio("e01",power:false,brightness:5);fresh();gg=guardCheck(readGlass(),why:"poll");check(gg.fixedFrom==nil,"Prompter in standby: guard does nothing")
studio("e01",brightness:1);f("bright","1");gg=guardCheck(readGlass(),why:"poll");let n1=glog().split(separator:"\n").count
f("bright","1");gg=guardCheck(readGlass(),why:"poll");check(gg.fixedFrom==nil && glog().split(separator:"\n").count==n1,"a second try inside 30 s is held back")
fresh();studio("e01",brightness:1);f("bright","1");f("bright-stuck","");gg=guardCheck(readGlass(),why:"poll")
check(gg.brightness==1 && gg.fixedFrom==nil && say(gg).kind=="warn" && say(gg).msg.contains("dim (1%)"),"Studio refuses the change: the row says dim, never plain on: \(say(gg).msg)")
f("bright-stuck",nil);fresh();studio("e01",brightness:1);f("bright","1");f("display","");gg=readGlass()
check(say(gg).kind=="warn" && say(gg).label=="Prompter on but dim" && say(gg).msg.hasPrefix("Prompter on but dim (1%)"),"dim reading shows dim wording: \(say(gg).msg)")

print("--- prompter turn-on: DisplayLink and brightness")
fresh();f("display",nil);f("dl-down","");studio("e01",brightness:1);f("bright","1");d.apply(readGlass(),"down",false)
v=press()
check(fm.fileExists(atPath:fakeDir+"/dl-started"),"turn on starts DisplayLink Manager when it isn't running")
check(v.msg=="Prompter on but dim (1%): fixed to 100%." && (try! String(contentsOfFile:fakeDir+"/bright",encoding:.utf8)).hasPrefix("100"),"turn on enforces brightness before saying on: \(v.msg)")
fresh();f("display",nil);studio("e01");d.apply(readGlass(),"down",false);v=press()
check(!fm.fileExists(atPath:fakeDir+"/dl-started") && v.kind=="ok","DisplayLink already up: not started again")
fresh();f("display","");f("dl-down","");studio("e01");d.apply(readGlass(),"down",false)
check(say(readGlass()).msg.contains("DisplayLink Manager isn't running: starting it"),"display up, DisplayLink down: warns: \(say(readGlass()).msg)")
f("display",nil);check(say(readGlass()).msg=="DisplayLink Manager isn't running: starting it." && say(readGlass()).kind=="warn","power on, no picture, DisplayLink down: warns")
let polled=pollGuard(readGlass()) ;_=polled
usbSeesPrompter={true};fresh();f("display",nil);lastDisplayLinkStart=Date.distantPast;f("dl-down","");studio("e01");_=pollGuard(readGlass())
check(fm.fileExists(atPath:fakeDir+"/dl-started"),"the poll starts DisplayLink Manager when the Prompter is plugged in and it isn't running")
print("--- prompter: Studio doesn't list it")
fresh();f("studio","{\"running\":true,\"api\":true,\"device\":false}");f("elgato","none");usbSeesPrompter={true}
check(say(readGlass()).msg.contains("DisplayLink Manager is the likely cause"),"USB sees it, Studio doesn't: DisplayLink is named: \(say(readGlass()).msg)")
f("nolist","");d.apply(readGlass(),"down",false);v=press()
check(v.kind=="bad" && v.msg.contains("DisplayLink Manager is the likely cause") && !v.msg.contains("Is it plugged in"),"turn on, not listed, DisplayLink running: names it as the likely cause: \(v.msg)")
f("dl-down","");v=press();check(fm.fileExists(atPath:fakeDir+"/dl-started") && v.msg.contains("DisplayLink"),"turn on, not listed, DisplayLink down: starts it: \(v.msg)")
usbSeesPrompter={false};fresh();f("nolist","");v=press();check(v.msg.contains("can't see it on USB") && v.msg.contains("cable"),"not on USB either: says check the cable: \(v.msg)")
fresh();usbSeesPrompter={false};f("elgato",nil)

print("--- Prompter menu section and change log")
prompterLogPath=fakeDir+"/prompter.log";lastPrompterKey=nil
func plog()->[String]{((try? String(contentsOfFile:prompterLogPath,encoding:.utf8)) ?? "").split(separator:"\n").map(String.init)}
fresh();usbSeesPrompter={false};f("display","");studio("e01",brightness:100,contrast:44);gg=readGlass()
check(gg.brightness==100 && gg.contrast==44,"status read carries brightness and contrast")
var t=prompterMenuText(gg)
check(t.dl=="DisplayLink Manager: running" && t.studio=="Elgato Studio sees the Prompter: yes" && t.bright=="Brightness: 100%" && t.contrast=="Contrast: 44%" && !t.showStart,"menu text: DisplayLink yes, Studio sees it, brightness, contrast, no Start item: \(t)")
f("dl-down","");f("studio","{\"running\":true,\"api\":true,\"device\":false}");t=prompterMenuText(readGlass())
check(t.dl.contains("NOT running") && t.studio.hasSuffix("the Prompter: no") && t.bright=="Brightness: unknown" && t.showStart,"DisplayLink down, Studio doesn't see it: says so, Start shown: \(t)")
f("studio",nil);t=prompterMenuText(readGlass());check(t.studio=="Elgato Studio: not running","Studio not running is said")
fresh();studio("e01",brightness:100);let items=d.prompterMenuItems()
let titles=items.map{$0.title}
check(titles.contains("Prompter") && titles.contains("Start DisplayLink Manager") && titles.contains("Open Prompter log"),"menu has the section header, Start DisplayLink and the log item")
check(["Set brightness 100%","Set brightness 75%","Set brightness 50%"].allSatisfy{titles.contains($0)},"brightness presets 100 / 75 / 50")
check(["Set contrast 50%","Set contrast 75%","Set contrast 100%"].allSatisfy{titles.contains($0)},"contrast presets 50 / 75 / 100 (0-100 scale)")
d.glass=readGlass();d.paintPrompterMenu();check(d.mpStart.isHidden && d.mpBright.title=="Brightness: 100%","DisplayLink up: Start item hidden")
f("dl-down","");d.glass=readGlass();d.paintPrompterMenu();check(!d.mpStart.isHidden && d.mpDL.title.contains("NOT running"),"DisplayLink down: Start item shown")
d.working=true  // menu actions end with refresh(); hold it off so no background poll writes the logs mid-test
func pressItem(_ title:String){let i=items.first{$0.title==title}!;_=d.perform(i.action!,with:i)}
fresh();studio("e01");f("bright","100");f("contrast","44")
pressItem("Set brightness 50%");for _ in 0..<30 where !((try? String(contentsOfFile:fakeDir+"/bright",encoding:.utf8)) ?? "").hasPrefix("50"){RunLoop.current.run(until:Date().addingTimeInterval(0.1))}
check(((try? String(contentsOfFile:fakeDir+"/bright",encoding:.utf8)) ?? "").hasPrefix("50"),"brightness item sets 50 through prompter-brightness-set")
pressItem("Set contrast 75%");for _ in 0..<30 where !((try? String(contentsOfFile:fakeDir+"/contrast",encoding:.utf8)) ?? "").hasPrefix("75"){RunLoop.current.run(until:Date().addingTimeInterval(0.1))}
check(((try? String(contentsOfFile:fakeDir+"/contrast",encoding:.utf8)) ?? "").hasPrefix("75"),"contrast item sets 75 through prompter-contrast-set")
fresh();f("dl-started",nil);f("dl-down","");pressItem("Start DisplayLink Manager");for _ in 0..<30 where !fm.fileExists(atPath:fakeDir+"/dl-started"){RunLoop.current.run(until:Date().addingTimeInterval(0.1))}
check(fm.fileExists(atPath:fakeDir+"/dl-started"),"Start DisplayLink item runs displaylink-start")
RunLoop.current.run(until:Date().addingTimeInterval(0.6));d.working=false
d.ensurePrompterLog();check(fm.fileExists(atPath:prompterLogPath),"Open Prompter log makes sure the file exists")
f("prompter.log",nil);lastPrompterKey=nil;fresh();usbSeesPrompter={false};f("display","");studio("e01",brightness:100,contrast:44);f("bright","100")
_=pollGuard(readGlass());check(plog().count==1 && plog()[0].contains("brightness 100 | contrast 44.0 | DisplayLink Manager running yes | Elgato Studio running yes"),"first reading is logged once: \(plog())")
_=pollGuard(readGlass());_=pollGuard(readGlass());check(plog().count==1,"no value changed: no new line")
studio("e01",brightness:60,contrast:44);_=pollGuard(readGlass());check(plog().count==2 && plog()[1].contains("brightness 60"),"brightness changed: one line")
studio("e01",brightness:60,contrast:60);_=pollGuard(readGlass());check(plog().count==3 && plog()[2].contains("contrast 60"),"contrast changed: one line")
f("dl-down","");_=pollGuard(readGlass());check(plog().count==4 && plog()[3].contains("DisplayLink Manager running no"),"DisplayLink stopped: one line")
f("studio",nil);_=pollGuard(readGlass());check(plog().count==5 && plog()[4].contains("Elgato Studio running no"),"Studio stopped: one line")
fresh();usbSeesPrompter={false};f("display","");studio("e01",brightness:1,contrast:44);f("bright","1");lastPrompterKey=nil;f("prompter.log",nil)
_=pollGuard(readGlass());check(plog().count==2 && plog()[0].contains("brightness 1 ") && plog()[1].contains("brightness 100"),"a guard fix is logged as the drop and then the raise: \(plog())")
check(!(try! String(contentsOfFile:fakeDir+"/contrast",encoding:.utf8)).isEmpty && glog().contains("brightness 1% -> 100%"),"the guard leaves a healthy contrast alone")
fresh();usbSeesPrompter={false};f("display","");studio("e01",brightness:100,contrast:0.5);f("bright","100");f("contrast","0.5");lastContrastAt=Date.distantPast
_=guardCheck(readGlass(),why:"test",force:true);check(((try? String(contentsOfFile:fakeDir+"/contrast",encoding:.utf8)) ?? "").hasPrefix("50") && glog().contains("contrast 0.5 -> "),"contrast nearly zero (0.5): the guard lifts it to 50 and logs it")
fresh();f("contrast",nil);studio(nil);f("elgato",nil)

print("--- help card")
func snap(_ v:NSView,_ name:String){if let rep=v.bitmapImageRepForCachingDisplay(in:v.bounds){v.cacheDisplay(in:v.bounds,to:rep)
 // The cached view has no window chrome/background: composite over the window colour so the shot shows the real surface.
 let out=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:rep.pixelsWide,pixelsHigh:rep.pixelsHigh,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
 NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:out)
 (v.window?.backgroundColor ?? Theme.surface).setFill();NSRect(x:0,y:0,width:out.pixelsWide,height:out.pixelsHigh).fill();rep.draw(in:NSRect(x:0,y:0,width:out.pixelsWide,height:out.pixelsHigh));NSGraphicsContext.restoreGraphicsState()
 try? out.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:fakeDir+"/"+name))}}
f("display","");studio("e01");d.apply(readGlass(),"down",false);d.toggleHelp();RunLoop.current.run(until:Date().addingTimeInterval(0.3))
let txt=d.helpL.stringValue
check(d.helpW?.isVisible==true,"? opens the card")
check(txt.contains("Script mode") && txt.contains("e01 is up"),"card says which mode, live: Elgato Studio Script, e01")
for w in ["Prompter:","Elgato Studio:","Teletubby:","Back to where I was","⌘Q","Open Elgato Studio"]{check(txt.contains(w),"card explains \(w)")}
check(!txt.contains("Camera Hub"),"the card never mentions Camera Hub (retired 7 Dec)")
snap(d.helpW!.contentView!,"help.png")
studio(nil);f("display",nil);d.apply(readGlass(),"down",false);check(d.helpL.stringValue.contains("Prompter off"),"card updates live: Prompter off")
d.toggleHelp();check(d.helpW?.isVisible==false,"? again closes it")
check(d.quitTip.contains("⌘Q") && !d.pMsg.stringValue.contains("⌘") && !d.pLbl.stringValue.contains("⌘"),"shortcuts live in tooltips and the card, never inline")
f("display","");studio("");d.apply(readGlass(),"down",false);d.studioBtn.frame=NSRect(x:14,y:112,width:216,height:28);d.pMsg.frame=NSRect(x:14,y:144,width:216,height:34);d.pMsg.font=NSFont.systemFont(ofSize:11);d.pMsg.maximumNumberOfLines=3
for s in cv.subviews where s.frame.minY>=110 && s !== d.pMsg && s !== d.studioBtn{s.setFrameOrigin(NSPoint(x:s.frame.minX,y:s.frame.minY+58))}
d.w.setContentSize(NSSize(width:244,height:300));snap(cv,"panel.png")
print(fails==0 ? "ALL PASS":"\(fails) FAILED");exit(fails==0 ? 0:1)
