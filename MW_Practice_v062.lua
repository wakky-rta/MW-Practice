-- Mario & Wario | 0.6.2 | sni-lua | practice build, volatile FXPAK ROM writes
local CW,CH=1440,1080
local cam,player,rec
local white,cyan,gold=0xFFFFFFFF,0xFF54E7FF,0xFFFFD45A

local function u(b,i) return b[i]+256*b[i+1] end
local edge,actor,slots,refs
local freeAt,previousCD=-1,0
local function alpha(c,a) return c%16777216+math.floor(a*2.55+0.5)*16777216 end
local function ms(n) return math.floor(n*1000/30+0.5) end
-- Two 0x58-byte slots, one occupied by Wanda. Type 2 is her spell.
-- ROM 545F, 3BDC, 5244, A8D6 (headerless offsets).
local function spell(q,h)
    if not q or not h then return -1 end
    local wand=u(h,11)
    if wand~=0x395 and wand~=0x3ED then return -1 end
    local i=wand==0x395 and 89 or 1
    if u(q,90-i)~=1 then return -1 end
    if u(q,i)==0 then return 0 end
    if u(q,i)~=2 or u(q,i+0x30)~=0 or u(h,31)~=0 or u(h,33)~=0 or u(q,i+0x22)~=0 then return -1 end
    if u(q,i+0x38)~=0 then return 9 end
    local ptr,idx,remain=u(q,i+16),u(q,i+18),u(q,i+20)
    if ptr==0 then return 2 end
    if ptr~=0xA8D6 or idx>2 or remain>4 then return -1 end
    -- Last animation tick clears the pointer. The object is freed on the next update.
    return remain+({5,3,0})[idx+1]+2
end
local msg,untilTime="",0
local function read(id,n)
    local b,a=snes.bytes(id),snes.age(id)
    if type(b)~="table" or #b~=n or type(a)~="number" or a<0 or a>4 then return end
    for k=1,n do if type(b[k])~="number" or b[k]<0 or b[k]>255 then return end end
    return b,a
end
local function signed(n) return (n+32768)%65536-32768 end
local function round(x) return math.floor(x+0.5) end
-- Each slot reserves its largest normal text. Coordinates are in canvas pixels.
local slotsUI={
 {"ww","WANDA WORLD  154  154",cyan,36,24,23},
 {"ws","WANDA SCREEN  154  155",cyan,36,60,26},
 {"yw","YOSHI WORLD   63   80",gold,36,96,23},
 {"ys","YOSHI SCREEN   63   81",gold,36,132,26},
 {"camera","CAM    0    0",white,36,168,19},
 {"parity","X  [ EVEN ]",0xFF62FF92,1080,24,12},
 {"fall","EDGE   32  ~1067 ms",gold,1080,60,23},
 {"click","CLICK  ~300 ms",cyan,1080,96,16},
 {"ex9","YF F000 S09 X472",cyan,36,204,21},
 {"status","REC 10.0 s",white,36,1020,31},
 {"subxy","XF FFFF YF C000",gold,36,240,21},
 {"practice","PRACTICE TIME SAFE",0xFFFFB454,1080,132,19},
 {"capture","REC P1 123.4 M1 PC",0xFFFF7878,36,984,28}
}
local saved,draft,drag,layout,layoutSize
local step=12
local function snap(v) return step*round(v/step) end
local function clamp(v,hi) return math.max(0,math.min(snap(v),hi)) end
local function free(id,x,y,L)
    local a=L[id]
    for k,o in pairs(L) do
        if k~=id and x<o.x+o.w and x+a.w>o.x and y<o.y+o.h and y+a.h>o.y then return false end
    end
    return true
end
-- Height 5: compact 3x5 glyphs, 4 px advance. Each octal digit is one row.
local rows={
 ["0"]="75557",["1"]="26227",["2"]="71747",["3"]="71717",["4"]="55711",
 ["5"]="74717",["6"]="74757",["7"]="71122",["8"]="75757",["9"]="75717",
 A="25755",B="65656",C="34443",D="65556",E="74647",F="74644",G="34553",
 H="55755",I="72227",J="11152",K="55655",L="44447",M="57755",N="57555",
 O="25552",P="65644",Q="25573",R="65655",S="34216",T="72222",U="55557",
 V="55552",W="55775",X="55255",Y="55222",Z="71247",m="00775",s="00326",
 [" "]="00000",["-"]="00700",["."]="00002",["?"]="71202",["/"]="11244",
 ["["]="64446",["]"]="31113",["<"]="12421",[">"]="42124",["~"]="03560"
}
-- Height 6: one hexadecimal digit per row, 5 px advance.
local midRows={
 ["0"]="699996",["1"]="262227",["2"]="69124F",["3"]="E1611E",["4"]="1359F1",
 ["5"]="F8E11E",["6"]="688E96",["7"]="F11244",["8"]="696996",["9"]="699716",
 A="699F99",B="E9E99E",C="788887",D="E9999E",E="F8E88F",F="F8E888",G="788B97",
 H="999F99",I="722227",J="311196",K="9ACCA9",L="88888F",M="9FF999",N="9DDBB9",
 O="699996",P="E99E88",Q="6999A5",R="E99EA9",S="78861E",T="722222",U="999996",
 V="999966",W="999FF9",X="996699",Y="995222",Z="F1248F",m="00EAAA",s="00763E",
 [" "]="000000",["-"]="000F00",["."]="000002",["?"]="691202",["/"]="112488",
 ["["]="644446",["]"]="622226",["<"]="124421",[">"]="842248",["~"]="005A00"
}
-- 5x7 master. A character encodes a 5-bit row in base 32.
local normal={
 ["0"]="EHJLPHE",["1"]="4C4444E",["2"]="EH1248V",["3"]="U11E11U",["4"]="26AIV22",
 ["5"]="VGGU11U",["6"]="68GUHHE",["7"]="V124888",["8"]="EHHEHHE",["9"]="EHHF12C",
 A="EHHVHHH",B="UHHUHHU",C="EHGGGHE",D="SHHHHHS",E="VGGUGGV",F="VGGUGGG",G="EHGGJHF",
 H="HHHVHHH",I="E44444E",J="72222IC",K="HIKOKIH",L="GGGGGGV",M="HRLLHHH",N="HPNLJHH",
 O="EHHHHHE",P="UHHUGGG",Q="EHHHLID",R="UHHUKIH",S="FGGE11U",T="V444444",U="HHHHHHE",
 V="HHHHHA4",W="HHHLLLA",X="HHA4AHH",Y="HHA4444",Z="V1248GV",m="00QLLLL",s="00FGE1U",
 [" "]="0000000",["-"]="000V000",["."]="0000044",["?"]="EH12404",["/"]="11248GG",
 ["["]="E88888E",["]"]="E22222E",["<"]="248G842",[">"]="8421248",["~"]="009M000"
}
-- Use the same canvas coordinates for glyphs, backgrounds and editor bounds.
local function advance(z) return round(6*z/7) end
local glyphs={}
local function buildFont(z)
    local src=z==5 and rows or z==6 and midRows or normal
    local cols=math.min(5,z-2)
    local width=math.min(advance(z)-1,round(5*z/7))
    glyphs={}
    for ch,pattern in pairs(src) do
        local rects={}
        glyphs[ch]=rects
        for row=1,#pattern do
            local mask=tonumber(pattern:sub(row,row),32)
            local top=round((row-1)*z/#pattern)
            local bottom=round(row*z/#pattern)
            local start=nil
            for col=0,cols do
                local lit=col<cols and math.floor(mask/2^(cols-1-col))%2==1
                if lit and not start then start=col end
                if start and not lit then
                    local left=round(start*width/cols)
                    local w=round(col*width/cols)-left
                    local merged=false
                    for i=#rects,1,-1 do
                        local r=rects[i]
                        if r[1]==left and r[3]==w and r[2]+r[4]==top then
                            r[4]=bottom-r[2]; merged=true; break
                        end
                    end
                    if not merged then rects[#rects+1]={left,top,w,bottom-top} end
                    start=nil
                end
            end
        end
    end
end
local function label(a,str,color,z,bg)
    local dx=advance(z)
    local x,y=a.x+3,a.y+3
    if bg and bg>=16777216 then
        gfx.gradient_rect(x-2,y-2,#str*dx+3,z+4,bg,bg)
    end
    for i=1,#str do
        local ch=str:sub(i,i)
        local rects=glyphs[ch] or glyphs[string.upper(ch)] or glyphs["?"]
        for j=1,#rects do
            local r=rects[j]
            gfx.gradient_rect(x+r[1],y+r[2],r[3],r[4],color,color)
        end
        x=x+dx
    end
end
local function arrange(src,z)
    local L={}
    for _,v in ipairs(slotsUI) do
        local id=v[1]
        local w=math.ceil((v[6]*advance(z)+6)/step)*step
        local h=math.ceil((z+6)/step)*step
        local pos=src and src[id]
        local x=clamp(type(pos)=="table" and tonumber(pos.x) or v[4],1440-w)
        local y=clamp(type(pos)=="table" and tonumber(pos.y) or v[5],1080-h)
        local a={x=x,y=y,w=w,h=h}
        L[id]=a
        if not free(id,x,y,L) then
            local best=math.huge
            for j=0,1080-h,step do
                for i=0,1440-w,step do
                    local d=(i-x)^2+(j-y)^2
                    if d<best and free(id,i,j,L) then a.x=i; a.y=j; best=d end
                end
            end
        end
    end
    return L
end
local function editor(z)
    if ui.pressed("edit") and not draft then draft=arrange(layout,z); drag=nil end
    if ui.pressed("reset") and draft then draft=arrange(nil,z); drag=nil end
    if ui.pressed("cancel") and draft then draft=nil; drag=nil end
    if ui.pressed("apply") and draft then
        saved={}
        for id,v in pairs(draft) do saved[id]={x=v.x,y=v.y} end
        store.set("hud_layout",saved)
        layout=draft; draft=nil; drag=nil
    end
    if not draft then return end
    local x,y=mouse.pos()
    if x and y and mouse.pressed("left") then
        for id,a in pairs(draft) do
            if x>=a.x and x<a.x+a.w and y>=a.y and y<a.y+a.h then
                drag={id=id,dx=x-a.x,dy=y-a.y}; break
            end
        end
    end
    if drag and x and y then
        local a=draft[drag.id]
        local nx,ny=clamp(x-drag.dx,1440-a.w),clamp(y-drag.dy,1080-a.h)
        if free(drag.id,nx,ny,draft) then a.x=nx; a.y=ny
        else gfx.box(nx,ny,a.w,a.h,0xFFFF5040,0x55220000) end
    end
    if drag and (mouse.released("left") or not mouse.down("left") or not x) then drag=nil end
    for i=0,1439,step*4 do gfx.line(i,0,i,1079,0xFF634760) end
    for j=0,1079,step*4 do gfx.line(0,j,1439,j,0xFF634760) end
    for _,v in ipairs(slotsUI) do
        local a=draft[v[1]]
        local c=drag and drag.id==v[1] and 0xFFFFFFFF or v[3]
        gfx.box(a.x,a.y,a.w-1,a.h-1,c,0xFF111820)
        label(a,v[2],c,z)
    end
end
-- FXPAK volatile ROM only. Never write on startup, reconnect or unload.
-- $DB9C: RTS instead of entering countdown. $915F: BCS to CLC before PLX/RTS.
local rules={
    {id="practice_time",base=0x5B98,i=5,on=0x60,bytes={0x88,0xD0,0xF7,0x60,0xAD,0xAB,0x1B,0x3A,0xD0,0x19,0xCE,0xAF,0x1B,0xF0,0x18,0x20}},
    {id="practice_enemy",base=0x1158,i=9,on=0x09,bytes={0xB5,0x36,0xD0,0x05,0x20,0xBD,0x91,0xB0,0x0A,0x8A,0x18,0x69,0x58,0x00,0xAA,0x88,0xD0,0xEA,0x18,0xFA,0x60}}
}
local titleWatch,practiceReady,warning,warningUntil
local function practiceInit()
    ui.header("Practice - FXPAK")
    ui.checkbox("practice_time","Infinite time",false)
    ui.checkbox("practice_enemy","Ignore enemy hits",false)
    ui.label("Turn both OFF before leaving.")
    practiceReady=false
    warning=nil
    titleWatch=snes.watch_abs(0x7FC0,11,"high")
    for _,v in ipairs(rules) do
        v.watch=snes.watch_abs(v.base,#v.bytes,"high")
        v.pending=nil
        ui.set(v.id,false)
    end
end
local function sync(v,val)
    v.last=val
    if ui.get(v.id)~=val then ui.set(v.id,val) end
end
local function practice(now)
    local head=read(titleWatch,11)
    local safe=head~=nil
    for j=1,11 do
        if not head or head[j]~=string.byte("Mario&Wario",j) then safe=false end
    end
    for _,v in ipairs(rules) do
        local b=read(v.watch,#v.bytes)
        if not b then safe=false else
            for j,expected in ipairs(v.bytes) do
                if b[j]~=expected and not (j==v.i and b[j]==v.on) then safe=false end
            end
            v.active=b[v.i]==v.on
        end
    end
    if not safe then
        for _,v in ipairs(rules) do
            if ui.get(v.id) or v.pending then warning="CHECK ROM / SNI"; warningUntil=now+4 end
            sync(v,false); v.pending=nil
        end
        practiceReady=false
        return warning and now<warningUntil and warning or nil
    end
    local busy=false
    for _,v in ipairs(rules) do
        local want=ui.get(v.id)
        if not practiceReady then
            sync(v,v.active)
        elseif v.pending then
            if v.active==v.last then
                v.pending=nil
            elseif now-v.pending>2 then
                v.pending=nil
                sync(v,v.active)
                warning="WRITE NOT VERIFIED"; warningUntil=now+4
            end
        elseif want~=v.last then
            v.last=want
            if want~=v.active then
                snes.write(v.base+v.i-1,want and v.on or v.bytes[v.i],1)
                v.pending=now
            end
        elseif v.active~=v.last then
            sync(v,v.active)
        end
        if v.pending then busy=true end
    end
    practiceReady=true
    if busy then return "PRACTICE CHECK" end
    if warning and now<warningUntil then return warning end
    warning=nil
    if rules[1].active or rules[2].active then
        return "PRACTICE"..(rules[1].active and " TIME" or "")..(rules[2].active and " SAFE" or "")
    end
end

-- Capture format MW1. No memory writes. Optional loopback receiver for long runs.
local cap,blocks,extra,notice,noticeEnd
local url="http://127.0.0.1:18191/mw/"
local function notify(s)
    notice=s;noticeEnd=time.now()+6
    print("[MW] "..s)
end
local function capInit()
    blocks={};extra={}
    ui.header("Research capture")
    ui.slider("cap_preset","Preset",1,3,1)
    ui.label("1  Fast - movement and input")
    ui.label("2  Standard - objects/map (16 KiB)")
    ui.label("3  Full - WRAM sweep (128 KiB)")
    ui.button("cap_start","Start capture")
    ui.button("cap_stop","Stop and save")
    ui.button("cap_mark","Mark event")
    ui.checkbox("cap_stream","Long run - local receiver",false)
    ui.label("Reload after reducing map coverage.")
    ui.label("Set options before Start. Wait for SAVED.")
end
local function setup(c)
    local function watch(addr,n,prio)
        if not blocks[addr] then blocks[addr]=snes.watch(addr,n,prio) end
        return blocks[addr]
    end
    c.direction=watch(0x1D01,22,"high")
    c.stage=watch(0x1C1B,4,"normal")
    c.timer=watch(0x1BAB,6,"normal")
    c.full=c.preset==3
    c.pages=c.full and 512 or c.preset==2 and 64 or 0
    c.gaps={}
    c.polls=0;c.intervals=0;c.elapsed=0;c.longest=0
    for i=0,c.pages-1 do
        if not extra[i] then extra[i]=snes.watch(i*256,256,"low") end
    end
end
local hex={}
for i=0,255 do hex[i]=string.format("%02X",i) end
local function append(c,s)
    c.lines[#c.lines+1]=s
    c.size=c.size+#s+1
end
-- R records are independent snapshots or byte differences per watch.
-- '?' records loss of freshness but retains the last valid delta base.
local function raw(c,row,key,t,age,n)
    local prev=c.prev[key]
    if not t or #t~=n or not age or age<0 or age>4 then
        c.loss=c.loss+1
        if not c.gaps[key] then row[#row+1]=key..":-1:?" end
        c.gaps[key]=true
        return
    end
    local diff={}
    if prev then
        for i=1,n do
            if t[i]~=prev[i] then diff[#diff+1]=hex[i-1]..hex[t[i]] end
        end
        if #diff==0 and not c.gaps[key] then return end
    end
    local prefix=key..":"..age..":"
    if prev and #diff*2<n then
        row[#row+1]=prefix.."+"..table.concat(diff)
    else
        local bytes={}
        for i=1,n do bytes[i]=hex[t[i]] end
        row[#row+1]=prefix.."="..table.concat(bytes)
    end
    local copy={} for i=1,n do copy[i]=t[i] end
    c.prev[key]=copy
    c.gaps[key]=nil
end
local function finish(c,reason)
    if c.ending then return end
    c.ending=reason
    append(c,"FALL,"..round(1000*(time.now()-c.start))..","..c.intervals..","..c.elapsed..","..c.longest)
    append(c,"POLLS,"..round(1000*(time.now()-c.start))..","..c.polls)
    append(c,table.concat({"END",round(1000*(time.now()-c.start)),reason,c.count,c.bad,c.loss,c.marks,c.maxgap,c.seenCount,c.pages},","))
end
local function localSave(c,partial)
    local key="mw_capture_"..(c.seq%2+1)
    local ok,err=pcall(function()
        store.set(key,{format="MW1",sequence=c.seq,reason=c.ending,partial=partial,
            firstPart=c.part,session=c.id or "",polls=c.polls,samples=c.count,missing_core=c.bad,
            preset=c.preset,page_count=c.pages,pages_seen=c.seenCount,lines=table.concat(c.lines,"\n").."\n"})
        store.set("mw_latest",c.seq)
    end)
    if ok then
        cap=nil
        notify((partial and "PARTIAL " or c.ending=="limit" and "LIMIT SAVED " or "SAVED ")..c.seq..(c.bad>0 and " GAP" or ""))
    else
        print(tostring(err));notify("STORE FAILED - RETRY")
        c.retry=true
    end
end
local function pump(c,now)
    if c.busy or c.retry then return end
    if not c.stream then
        if c.ending then localSave(c,false) end
        return
    end
    if not c.ending and now<c.flush and c.size<196608 then return end
    if not c.buffer then
        c.buffer=table.concat(c.lines,"\n").."\n"
        c.lines={};c.size=0;c.final=c.ending~=nil;c.tries=0
    end
    if now<(c.nextTry or 0) then return end
    c.busy=true;c.sent=now;c.tries=c.tries+1
    c.ticket=c.ticket+1
    local ticket=c.ticket
    local function done(r)
        if c~=cap or ticket~=c.ticket or not c.busy then return end
        c.busy=false
        if r.ok and r.status==200 and r.body==tostring(c.part) then
            c.part=c.part+1;c.buffer=nil;c.flush=time.now()+1
            if c.final then cap=nil;notify("FILE SAVED "..c.seq..(c.bad>0 and " GAP" or "")) end
        elseif c.tries>=3 then
            finish(c,"receiver_error")
            table.insert(c.lines,1,c.buffer:sub(1,-2));c.buffer=nil
            c.stream=false;localSave(c,c.part>0)
            if not cap then notify("RX ERROR - STORE "..c.seq) end
        else c.nextTry=time.now()+0.4 end
    end
    c.timeout=function() done({}) end
    local ok=pcall(http.post,url..c.id.."/"..c.part.."/"..(c.final and "end" or "data"),
        c.buffer,{timeout_ms=3500,headers={["Content-Type"]="application/octet-stream"}},done)
    if not ok then done({}) end
end
local function startCap(now)
    local seq=(tonumber(store.get("mw_counter")) or 0)+1
    local c={seq=seq,start=now,lines={},size=0,prev={},marks=0,count=0,bad=0,loss=0,maxgap=0,
        nextPage=0,outer=64,seen={},seenCount=0,part=0,ticket=0,flush=now+1,
        stream=ui.get("cap_stream"),preset=math.max(1,math.min(3,round(ui.get("cap_preset") or 1)))}
    if c.stream then
        if not http or not http.post then notify("NO HTTP API");return end
        c.id=string.format("%08x%08x%08x",math.random(0,0x7fffffff),math.random(0,0x7fffffff),round(now*1000)%0x7fffffff)
    end
    setup(c);cap=c;store.set("mw_counter",seq)
    append(c,"MW1,0.6.2,"..seq..","..c.pages..","..(c.id or "local"))
    append(c,"FIELDS,ms,index,world,stage,wandaX,wandaY,mouseDXraw,mouseDYraw,buttons,newButtons,camX,camYrawSigned,yoshiX,yoshiY,actorX,subX,actorY,subY,state,dir,mode,edgeRaw,clickTicks,timerTicks,timeLeft,practiceTime,practiceEnemy,ageInput,agePlayer,ageActor,ageMotion,ageRefs,ageSlots,ageStage,ageTimer,ageEdge")
end
local function val(b,i,sg)
    if not b then return "NA" end
    local v=u(b,i)
    return sg and signed(v) or v
end
local function recordFrame(now,m,ma,p,pa,e,ea,q,qa,h,ha,a,aa)
    local stop=ui.pressed("cap_stop")
    local start=ui.pressed("cap_start")
    local mark=ui.pressed("cap_mark")
    if start and not cap and not stop then startCap(now) end
    local c=cap
    if not c then
        if notice and now<noticeEnd then return notice end
        return
    end
    if c.busy and now-c.sent>5 then c.timeout() end
    if c.retry and stop then c.retry=false;localSave(c,c.part>0);return notice end
    if not c.ending then
        local dt=round((now-c.start)*1000)
        c.polls=c.polls+1
        local d,da=read(c.direction,22)
        local w,wa=read(c.stage,4)
        local t,ta=read(c.timer,6)
        local y=(h and a and u(h,1)==0xACD and u(a,1)==3) and a or nil
        -- Time between observed position changes during fall, including missed reads.
        if y and u(y,3)==4 then
            local x1,y1=u(y,7)+u(y,9)/65536,u(y,11)+u(y,13)/65536
            if x1~=c.x1 or y1~=c.y1 or not c.at then
                if c.at then
                    c.intervals=c.intervals+1;c.elapsed=c.elapsed+dt-c.at
                    c.longest=math.max(c.longest,dt-c.at)
                end
                c.at=dt;c.x1=x1;c.y1=y1
            end
        elseif a and u(a,3)~=4 then c.at=nil end
        local st=w and u(w,3)+1 or "NA"
        local row={"R",dt}
        raw(c,row,"input",m,ma,28)
        raw(c,row,"player",p,pa,8)
        raw(c,row,"actor",a,aa,88)
        raw(c,row,"motion",d,da,22)
        raw(c,row,"refs",h,ha,34)
        raw(c,row,"magic",q,qa,146)
        raw(c,row,"stage",w,wa,4)
        raw(c,row,"timer",t,ta,6)
        raw(c,row,"edge",e,ea,6)
        local function flag(v)
            if not practiceReady or v.pending then return "NA" end
            return v.active and 1 or 0
        end
        local f1,f2=flag(rules[1]),flag(rules[2])
        if #row>2 or mark or stop or not c.last or dt-c.last>=100 or c.f1~=f1 or c.f2~=f2 then
            c.f1,c.f2=f1,f2
            if not m or not p or not y then c.bad=c.bad+1 end
            c.count=c.count+1
            c.maxgap=math.max(c.maxgap,dt-(c.last or 0));c.last=dt
            append(c,table.concat({"S",dt,c.count,val(w,1),st,val(m,1),val(m,3),val(m,15),val(m,13),
                m and m[17] or "NA",m and m[19] or "NA",val(m,25,true),val(m,27,true),val(p,1),val(p,5),
                val(y,7),val(y,9),val(y,11),val(y,13),val(y,3),val(d,9,true),val(d,15),val(e,5),
                spell(q,h),val(t,1),val(t,5),f1,f2,ma or -1,pa or -1,aa or -1,
                da or -1,ha or -1,qa or -1,wa or -1,ta or -1,ea or -1},","))
            if mark then c.marks=c.marks+1;append(c,"MARK,"..dt..","..c.marks) end
            if #row>2 then append(c,table.concat(row,",")) end
        end
        if c.pages>0 and (now>=c.nextPage or stop) then
            local row={"R",dt}
            local function page(i)
                local key=string.format("%05X",i*256)
                raw(c,row,key,snes.bytes(extra[i]),snes.age(extra[i]),256)
                if c.prev[key] and not c.seen[i] then c.seen[i]=true;c.seenCount=c.seenCount+1 end
            end
            for i=0,63 do page(i) end
            if c.full then
                for j=1,16 do page(c.outer);c.outer=c.outer+1;if c.outer==512 then c.outer=64 end end
            end
            if #row>2 then append(c,table.concat(row,",")) end
            c.nextPage=now+0.10
        end
        if stop then finish(c,"stop")
        elseif c.size>=8*1024*1024 then finish(c,"limit") end
    end
    pump(c,now)
    if not cap then return notice end
    if c.retry then return "ERROR - PRESS STOP" end
    if c.ending then return "SAVING" end
    return string.format("REC P%d %.1f M%d %s",c.preset,now-c.start,c.marks,(not m or not p) and "WAIT" or c.stream and "PC" or "LUA")
end
function on_unload()
    if cap then
        finish(cap,"unload")
        if cap.buffer then table.insert(cap.lines,1,cap.buffer:sub(1,-2));cap.buffer=nil end
        localSave(cap,cap.part>0)
    end
end

function on_init()
    gfx.canvas(CW,CH)
    saved=store.get("hud_layout")
    if type(saved)~="table" then saved={} end
    layoutSize=nil; draft=nil; drag=nil
    cam=snes.watch(0x00A9,28,"high") -- A9..C4
    player=snes.watch(0x1AC3,8,"high")
    edge=snes.watch(0x1D0F,6,"high")
    actor=snes.watch(0x0ACD,88,"high")
    slots=snes.watch(0x395,0x92,"high")
    refs=snes.watch(0x1ADD,34,"high")
    capInit()
    practiceInit()
    ui.header("Layout - 12 px snap")
    ui.button("edit","Edit layout")
    ui.button("apply","Save layout and exit")
    ui.button("cancel","Cancel edits")
    ui.button("reset","Reset draft")
    ui.label("Drag in the in-app preview. Red = blocked.")
    ui.slider("hud_height","Text height (px)",5,42,14)
    ui.header("Debug overlays 0.6.2")
    ui.checkbox("master","Show overlays",true)
    ui.header("Wanda")
    ui.checkbox("ww","Wanda WORLD",true)
    ui.checkbox("ws","Wanda SCREEN",true)
    ui.checkbox("wanda","Wanda cross",true)
    ui.header("Yoshi")
    ui.checkbox("yw","Yoshi WORLD",true)
    ui.checkbox("ys","Yoshi SCREEN",true)
    ui.checkbox("yoshi","Yoshi diamond",true)
    ui.checkbox("subxy","Yoshi subpixels X/Y",true)
    ui.checkbox("subdec","Subpixels in decimal",false)
    ui.header("Timing / X parity")
    ui.checkbox("fall","Edge wait",true)
    ui.checkbox("click","Wanda cooldown (estimate)",true)
    ui.checkbox("ex9","EX9 Y fraction / state",true)
    ui.checkbox("parity","Yoshi X parity",true)
    ui.header("Opacity (%)")
    ui.slider("ink","Text",0,100,100)
    ui.slider("paper","Background",0,100,100)
    ui.slider("shapes","Markers / grid",0,100,100)
    ui.header("Other")
    ui.checkbox("camera","Camera XY",true)
    ui.checkbox("grid","16-dot grid",false)
    ui.checkbox("status","RAM / log status",true)
    ui.button("save","Record 10 s to JSON")
    ui.header("HUD alignment (1440x1080)")
    ui.label("Game margins in HUD px (not OBS crop)")
    ui.slider("hud48_left","Left",0,80,0)
    ui.slider("hud48_right","Right",0,80,0)
    ui.slider("hud48_top","Top",0,80,0)
    ui.slider("hud48_bottom","Bottom",0,80,0)
    rec=nil
end
local opacity=100
local function line(x,y,a,b,c)
    if math.min(x,a)<0 or math.max(x,a)>=1440 or math.min(y,b)<0 or math.max(y,b)>=1080 then return end
    if opacity>0 then gfx.line(x,y,a,b,alpha(c,opacity)) end
end
local function marker(x,y,color,cross)
    for pass=1,2 do
        local c=pass==1 and 0xFF07101B or color
        local w=pass==1 and 2 or 1
        for i=-w,w do
            if cross then
                line(x-13,y+i,x+13,y+i,c)
                line(x+i,y-13,x+i,y+13,c)
            else
                local d=13+i
                for _,s in ipairs({-1,1}) do
                    line(x,y-d,x+s*d,y,c)
                    line(x,y+d,x+s*d,y,c)
                end
            end
        end
    end
end
function on_frame()
    local now=time.now()
    local m,ma=read(cam,28)
    local p,pa=read(player,8)
    local scale=math.max(5,math.min(42,round(ui.get("hud_height") or 14)))
    if layoutSize~=scale then
        buildFont(scale)
        layoutSize=scale; layout=arrange(saved,scale)
        if draft then draft=arrange(draft,scale); drag=nil end
    end
    opacity=ui.get("shapes")
    local ink=ui.get("ink")
    local e,ea=read(edge,6)
    local a,aa=read(actor,88)
    local q,qa=read(slots,0x92)
    local h,ha=read(refs,34)
    local visible=ui.get("master")
    local function add(id,str,color)
        if draft or not visible or ink==0 then return end
        local a=layout[id]
        label(a,str,alpha(color,ink),scale,alpha(0x111820,ui.get("paper")))
    end
    -- Measured horizontal repeat: 572.7 source px over 256 dots.
    local l,r=ui.get("hud48_left"),ui.get("hud48_right")
    local t,b=ui.get("hud48_top"),ui.get("hud48_bottom")
    local function X(x) return round(l+x*(CW-l-r)/256) end
    local function Y(v) return round(t+v*(CH-t-b)/224) end
    if visible and ui.get("grid") then
        for j=0,255,16 do line(X(j),Y(0),X(j),Y(224)-1,0xFF6B838A) end
        for j=0,223,16 do line(X(0),Y(j),X(256)-1,Y(j),0xFF6B838A) end
    end
    editor(scale)
    local practiceText=practice(now)
    local capText=recordFrame(now,m,ma,p,pa,e,ea,q,qa,h,ha,a,aa)
    if capText then add("capture",capText,0xFFFF7878) end
    if practiceText then add("practice",practiceText,0xFFFFB454) end
    if ui.pressed("save") and not rec and m and p then
        rec={start=now,due=now,rows={},bad=0}
    end
    if rec and now-rec.start>=10 then
        if #rec.rows>=100 and #rec.rows>=9*rec.bad and rec.rows[1][1]<250 and rec.rows[#rec.rows][1]>9750 then
            store.set("last_run",{version="0.6.2",columns="ms,wandaX,wandaY,yoshiX,yoshiY,camX,camY,ageM,ageP,buttons,otherX,otherY,playerState,edgeRaw,edgeTicks,clickTicks,newButtons,slot0,slot1,idx0,left0,idx1,left1,ageEdge,ageActor,ageSlots,ageRefs,subY,actorX,actorY,camXraw,camYraw,subX",rows=rec.rows,invalid=rec.bad})
            msg="LOG STORED"
        else msg="LOG FAILED - previous data kept" end
        rec=nil
        untilTime=now+4
    end
    local sample=rec and now>=rec.due
    if sample then rec.due=now+1/100 end
    if not m or not p then
        if sample then rec.bad=rec.bad+1 end
        if ui.get("status") then add("status","RAM WAIT - check SNI / Device",gold) end

        return
    end
    local wx,wy,yx,yy=u(m,1),u(m,3),u(p,1),u(p,5)
    local cx,cy=u(m,25),u(m,27)
    cx,cy=signed(cx),signed(cy) -- ROM stores FFFF at the top limit
    local cd=spell(q,h)
    if cd==0 and previousCD>0 then freeAt=now+1/30 end
    previousCD=cd
    if cd==0 and now<freeAt then cd=1 end
    local state=a and u(a,3) or -1
    -- Words +08 and +0C are unsigned X and Y fractions. +06, +0A and +02 are from the same watch.
    local valid=a and h and u(h,1)==0xACD and u(a,1)==3
    local fx=valid and u(a,9) or -1
    local frac=valid and u(a,13) or -1
    local ax=valid and u(a,7) or -1
    local ay=valid and u(a,11) or -1
    local atEdge=false
    local wait=-1
    if e and a and h and u(h,1)==0xACD and u(a,1)==3 then
        wait=0
        -- Include the last tick while the edge state is still active.
        atEdge=(state==9 or state==10) and u(e,1)==0
        if atEdge then wait=u(e,5) end
    end
    if sample then
        rec.rows[#rec.rows+1]={round((now-rec.start)*1000),wx,wy,yx,yy,cx,cy,ma,pa,m[17],u(p,3),u(p,7),
          state,e and u(e,5) or -1,wait,cd,m[19],
          q and u(q,1) or -1,q and u(q,89) or -1,q and u(q,19) or -1,q and u(q,21) or -1,
          q and u(q,107) or -1,q and u(q,109) or -1,ea or -1,aa or -1,qa or -1,ha or -1,frac,ax,ay,u(m,25),u(m,27),fx}
    end
    if not visible or draft then return end
    local function draw(id,name,x,v,col,show,cross)
        local sx,sy=signed(x-cx),signed(v-cy)
        local inside=sx>=0 and sx<256 and sy>=0 and sy<224
        if inside and show then marker(X(sx),Y(sy),col,cross) end
        if ui.get(id.."w") then add(id.."w",string.format("%s WORLD %4d %4d",name,x,v),col) end
        if ui.get(id.."s") then add(id.."s",string.format("%s SCREEN %4d %4d",name,sx,sy),inside and col or 0xFFFF8277) end
    end
    draw("w","WANDA",wx,wy,cyan,ui.get("wanda"),true)
    draw("y","YOSHI",yx,yy,gold,ui.get("yoshi"),false)
    -- HUD origin is the top limit (-1). Preserve signed cy for projection and logs.
    if ui.get("camera") then add("camera",string.format("CAM   %4d %4d",cx,cy+1),white) end
    if ui.get("subxy") then
        local dec=ui.get("subdec")
        local sub=dec and "XF -.----- YF -.-----" or "XF ---- YF ----"
        if valid then
            if dec then
                sub=string.format("XF 0.%05d YF 0.%05d",round(fx*100000/65536),round(frac*100000/65536))
            else
                sub=string.format("XF %04X YF %04X",fx,frac)
            end
        end
        add("subxy",sub,gold)
    end
    if ui.get("ex9") then
        local ink9=white
        if ay==16 then
            ink9=frac>=0xC000 and 0xFF62FF92 or 0xFFFFB454
        end
        add("ex9",valid and string.format("YF %04X S%02d X%03d",frac,state,ax) or "YF ----",ink9)
    end
    if ui.get("parity") then
        local even=yx%2==0
        add("parity",even and "X  [ EVEN ]" or "X  < ODD >",even and 0xFF62FF92 or 0xFFFF9F32)
    end
    if ui.get("fall") then
        add("fall",wait<0 and "EDGE   ?" or wait==0 and "EDGE   --" or string.format("EDGE   %2d  ~%4d ms",wait,ms(wait)),wait>0 and gold or white)
    end
    if ui.get("click") then
        local action=cd<0 and "?" or cd>0 and string.format("~%3d ms",ms(cd)) or m[17]%2==1 and "RELEASE" or "0 ms"
        add("click","CLICK  "..action,cd>0 and cyan or white)
    end
    if ui.get("status") then
        if rec then add("status",string.format("REC %.1f s",10-now+rec.start),gold)
        elseif now<untilTime then add("status",msg,white) end
    end

end

