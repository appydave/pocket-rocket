#!/bin/zsh
# Runs the real PocketRocket.swift logic against a fake camera, and studio.mjs against a fake Elgato Studio. No hardware, sound, phone push or app log touched.
set -e
cd "${0:A:h}/.."
T=$(mktemp -d)
cat > "$T/rocketctl" <<EOF
#!/bin/zsh
read z p t < "$T/state"
case \$1 in
 get) echo "zoom cur=\$z"; echo "pantilt cur=\$p,\$t";;
 zoom) echo "\$2 \$p \$t" > "$T/state";;
 pantilt) echo "\$z \$2 \$3" > "$T/state";;
esac
EOF
chmod +x "$T/rocketctl"; echo "100 0 0" > "$T/state"
# Fake prompter-controls.sh: the glass is files in $T (display = the Mac lists the Prompter; studio = Studio's status line).
cat > "$T/controls" <<EOF
#!/bin/zsh
case \$1 in
 prompter-on) [ -f "$T/nolist" ] && { echo no-prompter; exit 1; }; [ -f "$T/refuse" ] && { echo failed; exit 1; }; [ -f "$T/dead" ] || touch "$T/display"; echo on;;
 prompter-off) [ -f "$T/stuck" ] || rm -f "$T/display"; echo off;;
 studio-status) cat "$T/studio" 2>/dev/null || echo '{"running":false}';;
 prompter-brightness) cat "$T/bright" 2>/dev/null || echo 100;;
 prompter-brightness-set) [ -f "$T/bright-stuck" ] || echo "\$2" > "$T/bright"; cat "$T/bright";;
 prompter-contrast) cat "$T/contrast" 2>/dev/null || echo 0.5;;
 prompter-contrast-set) echo "\$2" > "$T/contrast"; cat "$T/contrast";;
 displaylink-status) [ -f "$T/dl-down" ] && echo down || echo up;;
 displaylink-start) touch "$T/dl-started"; rm -f "$T/dl-down"; echo up;;
 studio-open) touch "$T/opened"; echo on;;
 elgato-status) cat "$T/elgato" 2>/dev/null || echo off;;
 script-status) cat "$T/tele" 2>/dev/null || echo down;;
 *) echo ok;;
esac
EOF
chmod +x "$T/controls"
python3 - "$T" <<'PY'
import sys,re
t=sys.argv[1];s=open('PocketRocket.swift').read()
s=s[:s.index("let a=NSApplication.shared;let d=C()")]
def line(start,new):
    global s
    s,n=re.subn(r'(?m)^'+re.escape(start)+r'.*$',lambda m:new,s);assert n==1,start
line('let tool = ',f'let tool="{t}/rocketctl"\nlet fakeState="{t}/state",shot="{t}/ask.png";var fakeOn=false,fakeCall=false')
line('let controls = ',f'let controls="{t}/controls";let fakeDir="{t}";var fakeTeleWindow=false')
line('func prompterOnline()','func prompterOnline()->Bool{FileManager.default.fileExists(atPath:fakeDir+"/display")}')
line('func teletubbyHasWindow()','func teletubbyHasWindow()->Bool{fakeTeleWindow}')
line('func log(','func log(_ m:String){print("   log: "+m)}')
line('func pocketOn()','func pocketOn()->Bool{fakeOn}')
line('func procRunning(','func procRunning(_ n:String)->Bool{fakeCall}')
a=s.index('// Phone push through');b=s.index('// Testing: POCKET_IDLE_MINUTES')
s=s[:a]+'func pushPhone(_ t:String,_ m:String){}\n'+s[b:]
line(' func notify(',' func notify(_ t:String,_ m:String){}')
line(' func beep(',' func beep(first:Bool){}')
s=s.replace('w.orderFrontRegardless();blinkTimer','blinkTimer')
open(t+'/main.swift','w').write(s+open('tests/main.swift').read())
PY
swiftc "$T/main.swift" DeviceWatch.swift -o "$T/pocket-rocket-test"
"$T/pocket-rocket-test"
echo "question screenshot: $T/ask.png · panel: $T/panel.png · help card: $T/help.png"
# studio.mjs against a fake Elgato Studio socket (never the real one on 1864).
NODE=$(ls -d "$HOME"/.nvm/versions/node/v*/bin/node(On[1]))
"$NODE" tests/studio-test.mjs
