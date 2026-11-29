-- Better Input Overlay 2.0 | Windows OBS Studio Lua source | local-only, no external assets.
-- Retains the original source ID so existing scenes can reuse their settings.
local o = obslua
local source = {id='obby_keys_gameplay_source', type=o.OBS_SOURCE_TYPE_INPUT,
    output_flags=o.OBS_SOURCE_VIDEO + o.OBS_SOURCE_CUSTOM_DRAW}
local ffi, user32, kernel32
local native_dot=false
local VERSION='2.0.0'
local MAX_ROWS, MAX_TOKENS, MAX_DIM = 8, 24, 8192
local function clamp(x,a,b) return math.max(a,math.min(b,x)) end
local function log(level,msg) o.script_log(level,'[Better Input Overlay '..VERSION..'] '..msg) end
local function esc(s) return (s:gsub('&','&amp;'):gsub('<','&lt;'):gsub('>','&gt;'):gsub('"','&quot;'):gsub("'",'&apos;')) end
local function rgb(n) return string.format('#%02x%02x%02x',n%256,math.floor(n/256)%256,math.floor(n/65536)%256) end
local defaults={'TILDE 1 2 3 4 5','TAB Q W E R T','_ A S D F G','SHIFT Z X C V B','CTRL _ ALT SPACE::3','','',''}
local presets={
    wasd={'W','A S D','SHIFT CTRL SPACE::2'},
    obby=defaults,
    arrows={'UP','LEFT DOWN RIGHT','SPACE::3 R SHIFT CTRL'},
    full={'ESC F1 F2 F3 F4 F5 F6 F7 F8 F9 F10 F11 F12','TILDE 1 2 3 4 5 6 7 8 9 0 MINUS EQUAL BACKSPACE::2','TAB::1.5 Q W E R T Y U I O P LBRACKET RBRACKET BACKSLASH::1.5','CAPS::1.75 A S D F G H J K L SEMICOLON QUOTE ENTER::2.25','LSHIFT::2.25 Z X C V B N M COMMA PERIOD SLASH RSHIFT::2.75','LCTRL LWIN LALT SPACE::6 RALT RWIN MENU RCTRL','INSERT HOME PAGEUP DELETE END PAGEDOWN','_ UP _ LEFT DOWN RIGHT'},
    numpad={'NUMLOCK NUMDIV NUMMUL NUMSUB','NUM7 NUM8 NUM9 NUMADD','NUM4 NUM5 NUM6','NUM1 NUM2 NUM3','NUM0::2 NUMDEC ENTER'},
    mouse={}
}
local names={ESC=0x1B,TAB=9,BACKSPACE=8,ENTER=13,SHIFT=16,CTRL=17,ALT=18,SPACE=32,CAPS=20,PAUSE=19,
    PAGEUP=33,PAGEDOWN=34,END=35,HOME=36,LEFT=37,UP=38,RIGHT=39,DOWN=40,PRINTSCREEN=44,INSERT=45,DELETE=46,
    LWIN=91,RWIN=92,MENU=93,NUMLOCK=144,SCROLLLOCK=145,LSHIFT=160,RSHIFT=161,LCTRL=162,RCTRL=163,LALT=164,RALT=165,
    NUMMUL=106,NUMADD=107,NUMSEP=108,NUMSUB=109,NUMDEC=110,NUMDIV=111,
    SEMICOLON=186,EQUAL=187,COMMA=188,MINUS=189,PERIOD=190,SLASH=191,TILDE=192,LBRACKET=219,BACKSLASH=220,RBRACKET=221,QUOTE=222,OEM102=226,
    LMB=1,RMB=2,MMB=4,MB4=5,MB5=6,MUTE=173,VOLDOWN=174,VOLUP=175,MEDIA_NEXT=176,MEDIA_PREV=177,MEDIA_STOP=178,MEDIA_PLAY=179}
for i=0,9 do names['NUM'..i]=96+i end
local aliases={ESCAPE='ESC',RETURN='ENTER',CONTROL='CTRL',CAPSLOCK='CAPS',LCTL='LCTRL',RCTL='RCTRL',LCONTROL='LCTRL',RCONTROL='RCTRL',LEFTSHIFT='LSHIFT',RIGHTSHIFT='RSHIFT',LEFTCTRL='LCTRL',RIGHTCTRL='RCTRL',LEFTALT='LALT',RIGHTALT='RALT',ALTGR='RALT',PGUP='PAGEUP',PGDN='PAGEDOWN',DEL='DELETE',INS='INSERT',PRTSC='PRINTSCREEN',WIN='LWIN',APPS='MENU',SPACEBAR='SPACE',PLUS='EQUAL',GRAVE='TILDE',BACKTICK='TILDE',XBUTTON1='MB4',XBUTTON2='MB5',MOUSE1='LMB',MOUSE2='RMB',MOUSE3='MMB',MOUSE4='MB4',MOUSE5='MB5',['=']='EQUAL',['+']='EQUAL',['-']='MINUS',[',']='COMMA',['.']='PERIOD',['/']='SLASH',[';']='SEMICOLON',['[']='LBRACKET',[']']='RBRACKET',['\\']='BACKSLASH',["'"]='QUOTE',['`']='TILDE',['~']='TILDE'}
local legends={SPACE='',TILDE='~',EQUAL='=',COMMA=',',PERIOD='.',SLASH='/',MINUS='-',SEMICOLON=';',LBRACKET='[',RBRACKET=']',BACKSLASH='\\',QUOTE="'",UP='↑',DOWN='↓',LEFT='←',RIGHT='→',LSHIFT='L SHIFT',RSHIFT='R SHIFT',LCTRL='L CTRL',RCTRL='R CTRL',LALT='L ALT',RALT='R ALT',BACKSPACE='BACK',PAGEUP='PG UP',PAGEDOWN='PG DN',PRINTSCREEN='PRT SC',NUMADD='+',NUMSUB='−',NUMMUL='×',NUMDIV='÷',NUMDEC='.'}
local function resolve(name)
    name=name:upper(); name=aliases[name] or name
    if names[name] then return names[name],name end
    if name:match('^[A-Z0-9]$') then return name:byte(),name end
    local f=tonumber(name:match('^F(%d+)$')); if f and f>=1 and f<=24 then return 111+f,name end
    local np=tonumber(name:match('^NUMPAD(%d)$')); if np then return 96+np,'NUM'..np end
    local hex=name:match('^VK(%x%x)$'); if hex then local code=tonumber(hex,16); if code>0 and code<255 then return code,name end end
    return nil,name
end
local function parse(token)
    local name,label,units=token:match('^([^:]+):([^:]*):([^:]*)$')
    if not name then name,label=token:match('^([^:]+):([^:]*)$') end
    if not name then name=token end
    if name:find(':',1,true) then return nil,'Malformed token: '..token end
    if units and units~='' and not units:match('^%d*%.?%d+$') then return nil,'Invalid width: '..token end
    local width=clamp(tonumber(units) or 1,0.5,8)
    if name=='_' then return {units=width} end
    local code,canonical=resolve(name)
    if not code then return nil,'Unknown key: '..token end
    if not label or label=='' then label=legends[canonical] or canonical else label=label:gsub('~',' '):sub(1,80) end
    if label=='!' then label='' end
    return {code=code,label=label,units=width}
end
local sliders={
    {'width','Key width',62,24,140},{'height','Key height',58,24,120},{'gap','Key spacing',5,0,30},{'row_gap','Row spacing',5,0,30},
    {'tilt','Key slant',13,-28,28},{'stroke','Outline thickness',2,0,8},{'round','Corner radius',4,0,25},{'font','Label size',30,10,64},
    {'padding','Outer padding',8,0,60},{'idle_alpha','Idle fill opacity (%)',0,0,100},{'press_alpha','Pressed fill opacity (%)',100,0,100},
    {'edge_alpha','Outline opacity (%)',100,0,100},{'label_alpha','Label opacity (%)',100,0,100},{'fade','Release fade (ms)',65,0,500},
    {'attack','Press animation (ms)',0,0,200},{'glow','Pressed glow radius',0,0,16},{'mouse_size','Mouse size (%)',100,35,200},
    {'mouse_gap','Mouse spacing',24,0,150},{'dot_size','Cursor dot radius',5,2,12},{'dot_ring','Cursor ring radius',24,16,38},
    {'dot_smooth','Cursor smoothing (ms)',0,0,200},{'heartbeat','State resync (ms)',200,100,1000},{'browser_fps','Browser FPS',60,15,120}
}
local colors={{'pressed','Pressed fill',0xff8e26},{'edge','Outline',0xffffff},{'ink','Labels',0xffffff},{'downink','Pressed labels',0xffffff},{'idle','Idle fill',0x202020},{'downedge','Pressed outline',0xffffff},{'dot_color','Cursor dot',0xffffff},{'glow_color','Pressed glow',0xff8e26}}
local bools={{'keyboard','Show keyboard',true},{'mouse','Show mouse',true},{'direction','Show cursor position dot',false},{'sidebuttons','Show mouse side buttons',true},{'mouse_labels','Show mouse button labels',false},{'show_labels','Show key labels',true},{'italic','Italic labels',true},{'bold','Bold labels',true},{'paused','Privacy pause (disable input)',false},{'visible_only','Sample only when source is showing',true},{'logical_mouse','Respect Windows swapped mouse buttons',false},{'roblox_only','Only sample in Roblox (or executable below)',false}}
local strings={{'preset','custom'},{'mouse_position','right'},{'row_align','left'},{'font_face','condensed'},{'dot_monitor','current'},{'dot_mapping','disk'},{'foreground_exe','RobloxPlayerBeta.exe'}}
local function settings(s)
    local n={}
    for _,p in ipairs(sliders) do n[p[1]]=clamp(o.obs_data_get_int(s,p[1]),p[4],p[5]) end
    for _,p in ipairs(colors) do n[p[1]]=rgb(o.obs_data_get_int(s,p[1])) end
    for _,p in ipairs(bools) do n[p[1]]=o.obs_data_get_bool(s,p[1]) end
    for _,p in ipairs(strings) do n[p[1]]=o.obs_data_get_string(s,p[1]) end
    return n
end
local function layout(s,n)
    local chunks,watched,seen,errors={},{},{},{}
    local function add(str,...) chunks[#chunks+1]=string.format(str,...) end
    local function watch(code)
        if not seen[code] then watched[#watched+1]=code; seen[code]=true end
        return ' data-key="'..code..'"'
    end
    local rows,kw,kh={},0,0
    local tilt=math.abs(n.tilt)
    local preset=presets[n.preset]
    if n.keyboard then
        for r=1,MAX_ROWS do
            local text=preset and (preset[r] or '') or o.obs_data_get_string(s,'row'..r)
            local row={items={},w=0}; local count=0; local x=0
            for token in text:gmatch('%S+') do
                count=count+1; if count>MAX_TOKENS then errors[#errors+1]='Row '..r..' has too many keys (max 24)'; break end
                local k,err=parse(token)
                if k then
                    k.w=math.max(8,k.units*(n.width+n.gap)-n.gap); k.x=x
                    if k.code then row.items[#row.items+1]=k; row.w=x+k.w+tilt end
                    x=x+k.w+n.gap
                else errors[#errors+1]='Row '..r..': '..err end
            end
            if #row.items>0 then rows[#rows+1]=row; kw=math.max(kw,row.w) end
        end
        if #rows>0 then kh=#rows*n.height+(#rows-1)*n.row_gap end
    end
    local scale=n.mouse_size/100; local mw=n.mouse and 170*scale or 0; local mh=n.mouse and 256*scale or 0
    local pad=n.padding+math.ceil(math.max(n.stroke,n.stroke*scale)/2)+n.glow*4+3
    local kx,ky,mx,my=pad,pad,pad,pad; local w,h=math.max(kw,mw),math.max(kh,mh)
    if kw>0 and mw>0 then
        if n.mouse_position=='bottom' or n.mouse_position=='top' then
            w=math.max(kw,mw); h=kh+mh+n.mouse_gap; kx=pad+(w-kw)/2; mx=pad+(w-mw)/2
            if n.mouse_position=='top' then ky=pad+mh+n.mouse_gap else my=pad+kh+n.mouse_gap end
        else
            w=kw+mw+n.mouse_gap; h=math.max(kh,mh); ky=pad+(h-kh)/2; my=pad+(h-mh)/2
            if n.mouse_position=='left' then kx=pad+mw+n.mouse_gap else mx=pad+kw+n.mouse_gap end
        end
    end
    for i,row in ipairs(rows) do
        local offset=n.row_align=='center' and (kw-row.w)/2 or n.row_align=='right' and kw-row.w or 0
        for _,k in ipairs(row.items) do
            local x,y=kx+k.x+offset,ky+(i-1)*(n.height+n.row_gap)
            add('<g%s transform="translate(%.3f %.3f)"><rect class="cap" transform="matrix(1 0 %.6f 1 %.3f 0)" width="%.3f" height="%d" rx="%.2f"/>',watch(k.code),x,y,-n.tilt/n.height,math.max(n.tilt,0),k.w,n.height,math.min(n.round,k.w/2,n.height/2))
            if n.show_labels and k.label~='' then
                local chars=#(k.label:gsub('[\128-\191]',''))
                local font=math.min(n.font,n.height*0.75,(k.w-3)*1.35/math.max(1,chars))
                add('<text x="%.3f" y="%.3f" font-size="%.2f">%s</text>',(k.w+tilt)/2,n.height/2,math.max(4,font),esc(k.label))
            end
            add('</g>')
        end
    end
    local dot
    if n.mouse then
        add('<g transform="translate(%.3f %.3f) scale(%.3f)">',mx,my,scale)
        local function path(code,d,label,x,y)
            if code then add('<g%s>',watch(code)) end
            add('<path class="cap%s" d="%s"/>',code and '' or ' shell',d)
            if code and n.mouse_labels and n.show_labels and label then add('<text x="%d" y="%d" font-size="15">%s</text>',x,y,label) end
            if code then add('</g>') end
        end
        path(1,'M6 110 Q1 110 3 101 L23 24 Q25 12 38 12 H74 Q81 12 81 21 V52 Q64 53 64 71 V99 Q64 110 54 110 Z','L',42,65)
        path(2,'M89 52 V21 Q89 12 98 12 H130 Q142 12 145 24 L166 101 Q168 110 159 110 H117 Q108 110 108 99 V71 Q108 54 89 52 Z','R',130,65)
        path(4,'M72 73 Q72 61 85 61 Q99 61 99 74 V99 Q99 110 89 110 H81 Q72 110 72 100 Z','M',85,85)
        -- Side buttons are outside the body's left edge, avoiding overlapping fills.
        path(nil,n.sidebuttons and 'M12 118 H157 Q168 118 165 131 L143 244 Q141 254 131 254 H45 Q36 254 34 244 L29 220 L27 178 L20 138 Q18 130 12 118 Z' or 'M12 118 H157 Q168 118 165 131 L143 244 Q141 254 131 254 H39 Q30 254 28 244 L8 148 Q7 142 4 138 Q0 129 3 122 Q5 118 12 118 Z')
        if n.sidebuttons then
            path(5,'M3 141 H11 Q15 141 16 147 L21 168 Q22 174 16 174 H10 Q6 174 5 168 L1 147 Q0 141 3 141 Z')
            path(6,'M10 182 H19 Q22 182 23 188 L25 208 Q26 213 21 213 H17 Q13 213 12 207 L8 188 Q7 182 10 182 Z')
        end
        if n.direction then
            local radius=math.min(n.dot_size,math.max(1,n.dot_ring-n.stroke/2-2))
            dot={x=mx+85*scale,y=my+186*scale,radius=radius*scale,travel=math.max(0,n.dot_ring-n.stroke/2-radius-1)*scale,dx=0,dy=0,valid=false}
            add('<circle cx="85" cy="186" r="%d" fill="none" stroke="%s" stroke-opacity="%.3f" stroke-width="%d"/>',n.dot_ring,n.edge,n.edge_alpha/100,n.stroke)
            if not native_dot then add('<circle id="cursorDot" cx="85" cy="186" r="%.3f" fill="%s" visibility="hidden"/>',radius,n.dot_color); dot.local_scale=scale end
        end
        add('</g>')
    end
    w,h=math.max(2,math.ceil(w+pad*2)),math.max(2,math.ceil(h+pad*2))
    -- Extremely wide custom layouts are fitted rather than silently clipped.
    local fit=math.min(1,MAX_DIM/w,MAX_DIM/h)
    if fit<1 then
        w,h=math.ceil(w*fit),math.ceil(h*fit)
        if dot then for _,k in ipairs({'x','y','radius','travel'}) do dot[k]=dot[k]*fit end; if dot.local_scale then dot.local_scale=dot.local_scale*fit end end
    end
    local fontfaces={condensed="'Bahnschrift Condensed','Arial Narrow',Arial,sans-serif",normal="'Segoe UI',Arial,sans-serif",mono="Consolas,monospace",impact="Impact,'Arial Narrow',sans-serif"}
    local css=string.format([[html,body{margin:0;background:transparent;overflow:hidden}svg{display:block;overflow:hidden}
.cap{fill:%s;fill-opacity:%.3f;stroke:%s;stroke-opacity:%.3f;stroke-width:%d;stroke-linejoin:round;transition:fill %dms linear,fill-opacity %dms ease-out,stroke %dms ease-out,filter %dms ease-out}
text{fill:%s;fill-opacity:%.3f;font-family:%s;font-style:%s;font-weight:%s;text-anchor:middle;dominant-baseline:central;pointer-events:none}
.on .cap{fill:%s;fill-opacity:%.3f;stroke:%s;transition-duration:%dms;filter:%s}.on text{fill:%s}
]],n.idle,n.idle_alpha/100,n.edge,n.edge_alpha/100,n.stroke,n.fade,n.fade,n.fade,n.fade,n.ink,n.label_alpha/100,fontfaces[n.font_face] or fontfaces.condensed,n.italic and 'italic' or 'normal',n.bold and '700' or '400',n.pressed,n.press_alpha/100,n.downedge,n.attack,n.glow>0 and string.format('drop-shadow(0 0 %dpx %s)',n.glow,n.glow_color) or 'none',n.downink)
    local html=string.format([[<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'"><style>%s</style></head><body><svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d"><g transform="scale(%.8f)">%s</g></svg>
<script>(()=>{const keys=Array.from(document.querySelectorAll('[data-key]'));const dot=document.getElementById('cursorDot');let last=performance.now();function apply(held){const set=new Set(held);for(const k of keys)k.classList.toggle('on',set.has(Number(k.dataset.key)));}window.addEventListener('obbyKeys',e=>{if(!e.detail||!Array.isArray(e.detail.held))return;last=performance.now();apply(e.detail.held);if(dot){const p=e.detail.dot;dot.setAttribute('visibility',p?'visible':'hidden');if(p){dot.setAttribute('cx',85+p[0]);dot.setAttribute('cy',186+p[1]);}}});setInterval(()=>{if(performance.now()-last>Math.max(1600,%d*3)){apply([]);if(dot)dot.setAttribute('visibility','hidden');}},250);})();</script></body></html>]],css,w,h,fit,table.concat(chunks),n.heartbeat)
    return html,w,h,watched,dot,errors
end

local function init_dot(dot)
    if not dot then return end
    if native_dot then dot.color=o.vec4() end; dot.point=ffi.new('long[2]'); dot.pixel=ffi.new('long[4]'); dot.info=ffi.new('ObbyKeys2MonitorInfo[1]')
    dot.info[0].size=ffi.sizeof('ObbyKeys2MonitorInfo')
end
local function axis(v,low,high)
    if high-low<=1 then return 0 end
    return clamp(2*(v-low)/(high-low-1)-1,-1,1)
end
local function update_dot(dot,n,dt)
    if user32.GetCursorPos(dot.point)==0 then dot.valid=false; return end
    local px,py=tonumber(dot.point[0]),tonumber(dot.point[1]); local l,t,r,b
    if n.dot_monitor=='desktop' then
        l,t=user32.GetSystemMetrics(76),user32.GetSystemMetrics(77)
        r,b=l+user32.GetSystemMetrics(78),t+user32.GetSystemMetrics(79)
    else
        local rect=dot.pixel
        if n.dot_monitor=='primary' then rect[0],rect[1],rect[2],rect[3]=0,0,1,1
        else rect[0],rect[1],rect[2],rect[3]=px,py,px+1,py+1 end
        local monitor=user32.MonitorFromRect(rect,2)
        if monitor==nil or user32.GetMonitorInfoW(monitor,dot.info)==0 then dot.valid=false; return end
        local bounds=dot.info[0].monitor; l,t,r,b=tonumber(bounds[0]),tonumber(bounds[1]),tonumber(bounds[2]),tonumber(bounds[3])
    end
    if r<=l or b<=t then dot.valid=false; return end
    local x,y=axis(px,l,r),axis(py,t,b)
    if n.dot_mapping=='radial' then local length=math.sqrt(x*x+y*y); if length>1 then x,y=x/length,y/length end
    else x,y=x*math.sqrt(1-y*y/2),y*math.sqrt(1-x*x/2) end
    local a=(dot.valid and n.dot_smooth>0) and (1-math.exp(-math.max(0,dt)*1000/n.dot_smooth)) or 1
    dot.dx=dot.dx+(x*dot.travel-dot.dx)*a; dot.dy=dot.dy+(y*dot.travel-dot.dy)*a; dot.valid=true
end
local function allowed(d,dt)
    local n=d.n
    if n.paused then d.foreground=nil; return false end
    if n.visible_only and o.obs_source_showing and d.owner and not o.obs_source_showing(d.owner) then d.foreground=nil; return false end
    if not n.roblox_only then return true end
    local hwnd=user32.GetForegroundWindow()
    if hwnd==nil then d.foreground_ok=false; d.foreground=nil; return false end
    d.focus_elapsed=(d.focus_elapsed or 0)+dt
    if d.foreground~=hwnd or d.focus_elapsed>=0.25 then
        d.foreground=hwnd; d.focus_elapsed=0; d.foreground_ok=false
        d.pid[0]=0; user32.GetWindowThreadProcessId(hwnd,d.pid)
        if d.pid[0]~=0 then
            local handle=kernel32.OpenProcess(0x1000,0,d.pid[0])
            if handle~=nil then
                d.pathlen[0]=32768
                local ok=kernel32.QueryFullProcessImageNameA(handle,0,d.path,d.pathlen)
                kernel32.CloseHandle(handle)
                if ok~=0 then
                    local basename=ffi.string(d.path,tonumber(d.pathlen[0])):match('[^\\/]+$')
                    local target=n.foreground_exe:match('^%s*(.-)%s*$'):lower()
                    d.foreground_ok=basename~=nil and target~='' and basename:lower()==target
                end
            end
        end
    end
    return d.foreground_ok==true
end
function source.get_name() return 'Better Input Overlay' end
function source.get_defaults(s)
    for _,p in ipairs(sliders) do o.obs_data_set_default_int(s,p[1],p[3]) end
    for _,p in ipairs(colors) do o.obs_data_set_default_int(s,p[1],p[3]) end
    for _,p in ipairs(bools) do o.obs_data_set_default_bool(s,p[1],p[3]) end
    for _,p in ipairs(strings) do o.obs_data_set_default_string(s,p[1],p[2]) end
    for i,row in ipairs(defaults) do o.obs_data_set_default_string(s,'row'..i,row) end
end
local function dropdown(p,id,label,items)
    local prop=o.obs_properties_add_list(p,id,label,o.OBS_COMBO_TYPE_LIST,o.OBS_COMBO_FORMAT_STRING)
    for _,item in ipairs(items) do o.obs_property_list_add_string(prop,item[1],item[2]) end
    return prop
end
local function group(p,id,title)
    if not o.obs_properties_add_group then return p end
    local child=o.obs_properties_create(); o.obs_properties_add_group(p,id,title,o.OBS_GROUP_NORMAL,child); return child
end
function source.get_properties()
    local p=o.obs_properties_create()
    local main=group(p,'layout_group','01  Layout & presets')
    local appearance=group(p,'style_group','02  Appearance & colors')
    local mouse=group(p,'mouse_group','03  Mouse & cursor indicator')
    local keys=group(p,'keys_group','04  Custom keyboard rows')
    local privacy=group(p,'privacy_group','05  Privacy & performance')
    local mouse_ids={mouse=true,direction=true,sidebuttons=true,mouse_labels=true,logical_mouse=true,mouse_size=true,mouse_gap=true,dot_size=true,dot_ring=true,dot_smooth=true,dot_color=true}
    local privacy_ids={paused=true,visible_only=true,roblox_only=true,heartbeat=true,browser_fps=true}
    local layout_ids={keyboard=true,width=true,height=true,gap=true,row_gap=true,tilt=true,padding=true}
    local function target(id) return mouse_ids[id] and mouse or privacy_ids[id] and privacy or layout_ids[id] and main or appearance end
    dropdown(main,'preset','Keyboard preset',{{'Custom rows (default)','custom'},{'Classic Obby','obby'},{'Compact WASD','wasd'},{'Arrow keys','arrows'},{'Full US keyboard','full'},{'Numpad','numpad'},{'Mouse only','mouse'}})
    dropdown(main,'row_align','Row alignment',{{'Left','left'},{'Center','center'},{'Right','right'}})
    dropdown(mouse,'mouse_position','Mouse placement',{{'Right','right'},{'Left','left'},{'Below','bottom'},{'Above','top'}})
    dropdown(mouse,'dot_monitor','Cursor reference area',{{'Monitor under cursor','current'},{'Primary monitor','primary'},{'Entire virtual desktop','desktop'}})
    dropdown(mouse,'dot_mapping','Cursor mapping',{{'Square to disk (recommended)','disk'},{'Radial clamp','radial'}})
    dropdown(appearance,'font_face','Font',{{'Condensed','condensed'},{'Segoe UI','normal'},{'Monospace','mono'},{'Impact','impact'}})
    for _,v in ipairs(bools) do o.obs_properties_add_bool(target(v[1]),v[1],v[2]) end
    for _,v in ipairs(colors) do o.obs_properties_add_color(target(v[1]),v[1],v[2]) end
    for _,v in ipairs(sliders) do o.obs_properties_add_int_slider(target(v[1]),v[1],v[2],v[4],v[5],1) end
    for i=1,MAX_ROWS do
        local prop=o.obs_properties_add_text(keys,'row'..i,'Keyboard row '..i,o.OBS_TEXT_DEFAULT)
        if o.obs_property_set_long_description then o.obs_property_set_long_description(prop,'Choose Custom rows. Space-separated keys. _ = gap; SPACE::3 = wide key; LCTRL:CTRL; W:Move~Up; A:! = no label; VKxx = hex Windows key code.') end
    end
    local prop=o.obs_properties_add_text(privacy,'foreground_exe','Allowed executable name',o.OBS_TEXT_DEFAULT)
    if o.obs_property_set_long_description then o.obs_property_set_long_description(prop,'Only used when foreground restriction is enabled. Exact executable filename, e.g. RobloxPlayerBeta.exe. Fails closed if Windows denies access.') end
    return p
end
function source.update(d,s)
    local n=settings(s); local html,w,h,codes,dot,errors=layout(s,n)
    local signature=html..'|'..n.browser_fps
    if #errors>0 then
        local msg=table.concat(errors,'; '):sub(1,1500)
        if d.last_error~=msg then log(o.LOG_WARNING,msg) end; d.last_error=msg
    else d.last_error=nil end
    d.n=n; d.foreground=nil; d.foreground_ok=false; d.focus_elapsed=1
    d.w,d.h,d.codes,d.previous,d.elapsed=w,h,codes,nil,1
    if dot then
        init_dot(dot)
        -- Convert OBS BGR integer color to RGBA without an alpha byte ambiguity.
        if native_dot then o.vec4_from_rgba(dot.color,0xff000000+o.obs_data_get_int(s,'dot_color')%0x1000000) end
        if d.dot and d.dot.valid then dot.dx=clamp(d.dot.dx,-dot.travel,dot.travel); dot.dy=clamp(d.dot.dy,-dot.travel,dot.travel) end
    end
    d.dot=dot
    if d.browser and d.signature==signature then return end
    local bs=o.obs_data_create()
    local url='data:text/html;charset=utf-8,'..html:gsub('([^%w%.%-%_~])',function(c) return string.format('%%%02X',c:byte()) end)
    o.obs_data_set_string(bs,'url',url); o.obs_data_set_string(bs,'css','')
    o.obs_data_set_bool(bs,'is_local_file',false); o.obs_data_set_int(bs,'width',w); o.obs_data_set_int(bs,'height',h)
    o.obs_data_set_bool(bs,'shutdown',false); o.obs_data_set_bool(bs,'restart_when_active',false)
    o.obs_data_set_bool(bs,'fps_custom',true); o.obs_data_set_int(bs,'fps',n.browser_fps)
    if d.browser then o.obs_source_update(d.browser,bs)
    else
        d.browser=o.obs_source_create_private('browser_source','Better Input Overlay artwork',bs)
        if d.browser then o.obs_source_inc_active(d.browser); o.obs_source_inc_showing(d.browser) end
    end
    o.obs_data_release(bs); if d.browser then d.signature=signature end
end
function source.create(s,owner)
    local d={owner=owner,pid=ffi.new('unsigned long[1]'),pathlen=ffi.new('unsigned long[1]'),path=ffi.new('char[32768]')}
    source.update(d,s)
    if not d.browser then log(o.LOG_ERROR,'Browser Source is required. Install the standard OBS Studio distribution.'); return nil end
    return d
end
function source.destroy(d)
    if d.browser then o.obs_source_dec_showing(d.browser); o.obs_source_dec_active(d.browser); o.obs_source_release(d.browser); d.browser=nil end
end
function source.get_width(d) return d.w end
function source.get_height(d) return d.h end
local disk={}
for i=0,24 do local a=i*math.pi/24; local x,y=math.cos(a),math.sin(a); disk[#disk+1]={x,-y}; disk[#disk+1]={x,y} end
function source.video_render(d)
    if not d.browser then return end
    o.obs_source_video_render(d.browser)
    local dot=d.dot
    if not native_dot or not dot or not dot.valid then return end
    local effect=o.obs_get_base_effect(o.OBS_EFFECT_SOLID)
    if not effect then return end
    local param=o.gs_effect_get_param_by_name(effect,'color'); if not param then return end
    o.gs_effect_set_vec4(param,dot.color)
    local x,y=dot.x+dot.dx,dot.y+dot.dy
    while o.gs_effect_loop(effect,'Solid') do
        o.gs_render_start(true)
        for _,v in ipairs(disk) do o.gs_vertex2f(x+dot.radius*v[1],y+dot.radius*v[2]) end
        o.gs_render_stop(o.GS_TRISTRIP)
    end
end
function source.video_tick(d,dt)
    if not d.browser then return end
    dt=math.max(0,tonumber(dt) or 0)
    local active=allowed(d,dt); local held={}
    if active then
        local swap=d.n.logical_mouse and user32.GetSystemMetrics(23)~=0
        for _,code in ipairs(d.codes) do
            local physical=swap and (code==1 and 2 or code==2 and 1 or code) or code
            if user32.GetAsyncKeyState(physical)<0 then held[#held+1]=code end
        end
        if d.dot then update_dot(d.dot,d.n,dt) end
    elseif d.dot then d.dot.valid=false end
    local held_string=table.concat(held,','); local point='null'
    if not native_dot and d.dot and d.dot.valid then point=string.format('[%.3f,%.3f]',d.dot.dx/d.dot.local_scale,d.dot.dy/d.dot.local_scale) end
    local state=held_string..'|'..point; d.elapsed=d.elapsed+dt
    if state==d.previous and d.elapsed<d.n.heartbeat/1000 then return end
    local handler=o.obs_source_get_proc_handler(d.browser); if not handler then return end
    local cd=o.calldata_create()
    o.calldata_set_string(cd,'eventName','obbyKeys'); o.calldata_set_string(cd,'jsonString','{"held":['..held_string..'],"dot":'..point..'}')
    local ok=o.proc_handler_call(handler,'javascript_event',cd); o.calldata_destroy(cd)
    d.previous,d.elapsed=state,0
    if ok==false and not d.warned then log(o.LOG_WARNING,'Browser event unavailable; check OBS Browser Source installation.'); d.warned=true end
end
function script_description()
    return 'Better Input Overlay '..VERSION..' — a local Windows gameplay overlay. Add Better Input Overlay using Sources (+). Customize it in source Properties. No key history, no network, no external assets. Optional foreground executable restriction and privacy pause.'
end
function script_load()
    local ok,err=pcall(function()
        ffi=require('ffi'); if ffi.os~='Windows' then error('Windows is required') end
        if not pcall(ffi.typeof,'ObbyKeys2MonitorInfo') then ffi.cdef[[typedef struct { unsigned long size; long monitor[4]; long work[4]; unsigned long flags; } ObbyKeys2MonitorInfo;]] end
        ffi.cdef[[
            short __stdcall GetAsyncKeyState(int vKey);
            int __stdcall GetCursorPos(long *point);
            void *__stdcall MonitorFromRect(const long *rect,unsigned long flags);
            int __stdcall GetMonitorInfoW(void *monitor,void *info);
            int __stdcall GetSystemMetrics(int index);
            void *__stdcall GetForegroundWindow(void);
            unsigned long __stdcall GetWindowThreadProcessId(void *hwnd,unsigned long *pid);
            void *__stdcall OpenProcess(unsigned long access,int inherit,unsigned long pid);
            int __stdcall QueryFullProcessImageNameA(void *process,unsigned long flags,char *name,unsigned long *size);
            int __stdcall CloseHandle(void *handle);
        ]]
        user32=ffi.load('user32'); kernel32=ffi.load('kernel32')
        for _,name in ipairs({'obs_register_source','obs_source_create_private','obs_source_get_proc_handler','proc_handler_call','calldata_create'}) do if not o[name] then error('Missing OBS Lua API: '..name) end end
        native_dot=true
        for _,name in ipairs({'vec4','vec4_from_rgba','obs_get_base_effect','gs_effect_get_param_by_name','gs_effect_set_vec4','gs_effect_loop','gs_render_start','gs_vertex2f','gs_render_stop'}) do if not o[name] then native_dot=false end end
        if not native_dot then log(o.LOG_WARNING,'Native cursor drawing unavailable; using browser cursor fallback.') end
        o.obs_register_source(source)
    end)
    if not ok then log(o.LOG_ERROR,tostring(err)) else log(o.LOG_INFO,'Loaded successfully. Add Better Input Overlay from Sources (+).') end
end
