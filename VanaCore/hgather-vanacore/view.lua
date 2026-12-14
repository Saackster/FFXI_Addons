local U=require('ui')
-- HGather does not need the drawing kit's optional D3D job-portrait textures.
U.load_textures=function() end
local Model=require('model')
local imgui=vana.imgui
local P,F=U.P,U.fonts()
local V={settings=false,place=true}
local function S(n) return U.S(n) end
local function number(n)
    local s=string.format('%.0f',tonumber(n) or 0)
    local minus=s:sub(1,1)=='-' and '-' or '';s=s:gsub('^-','')
    return minus..s:reverse():gsub('(%d%d%d)','%1,'):reverse():gsub('^,','')
end
V.number=number
local function right(dl,x,y,text,color,size,font)
    local width=U.measure(text,font or F.semi,size or 14)
    U.text(dl,x-width,y,text,color or P.text,font or F.semi,size or 14)
end
local function line(dl,x,y,w) dl:AddLine({x,y},{x+w,y},U.u32(P.line),1) end
local function stat(dl,x,y,w,label,value,color)
    U.text(dl,x,y,label,P.dim,F.text,14)
    right(dl,x+w,y,tostring(value),color or P.text,14)
    return y+S(23)
end
local function summary(dl,x,y,w,d,environment)
    local mode=d.ui.tab;local r=d.runs[mode]
    local accuracy=r.tries>0 and r.items/r.tries*100 or 0
    local elapsed=math.max(1,d.elapsed)
    if mode=='digging' then
        local rank=math.floor(d.dig_skill/10)
        local cap=100+rank*10
        local dist=environment.moon_percent<50 and 100-environment.moon_percent or environment.moon_percent
        local estimate=math.floor(environment.greens*.85*(dist/100)*(.5+rank/20))
        y=stat(dl,x,y,w,'Attempted digs',number(r.tries)..string.format('  (%.2f / min)',r.tries*60/elapsed))
        y=stat(dl,x,y,w,'Greens cost',number(r.tries*d.costs.greens)..'g')
        y=stat(dl,x,y,w,'Greens remaining',number(environment.greens)..'  ('..estimate..' est.)')
        y=stat(dl,x,y,w,'Items dug',number(r.items)..'  ('..(cap-r.items)..' to fatigue)')
        y=stat(dl,x,y,w,'Dig accuracy',string.format('%.1f%%',accuracy),P.ok)
        y=stat(dl,x,y,w,'Moon',environment.moon..'  '..environment.moon_percent..'%')
        local ore=environment.moon=='Waxing Crescent' and environment.moon_percent>=7 and environment.moon_percent<=24 and environment.weather>2
        y=stat(dl,x,y,w,'Ore possible',environment.zone_empty and 'Zone empty' or (ore and 'Yes' or 'No'),ore and P.ok or P.dim)
        y=stat(dl,x,y,w,'Dig skill',string.format('%.1f  (+%.1f)',d.dig_skill,d.skill_gained))
    elseif mode=='fishing' then
        y=stat(dl,x,y,w,'Fishing results',number(r.tries))
        y=stat(dl,x,y,w,'Fish / items kept',number(r.items),P.ok)
        y=stat(dl,x,y,w,'Monsters caught',number(r.monsters))
        y=stat(dl,x,y,w,'Tracking','Server catch packets',P.cyan)
    elseif mode=='hunting' then
        y=stat(dl,x,y,w,'Enemies defeated',number(r.kills))
        y=stat(dl,x,y,w,'Items obtained',number(r.items))
        y=stat(dl,x,y,w,'Successful steals',number(r.steals))
        y=stat(dl,x,y,w,'Gil obtained',number(r.gil)..'g',P.ok)
    else
        y=stat(dl,x,y,w,'Attempts',number(r.tries))
        y=stat(dl,x,y,w,'Items gathered',number(r.items),P.ok)
        local break_rate=r.tries>0 and r.breaks/r.tries*100 or 0
        y=stat(dl,x,y,w,'Tools broken',number(r.breaks)..string.format('  (%.1f%%)',break_rate))
        y=stat(dl,x,y,w,'Success rate',string.format('%.1f%%',accuracy))
    end
    return y+S(12)
end
local function item_section(dl,x,y,w,label,rows,color,icon,show_share)
    local subtotal=0;for _,row in ipairs(rows) do subtotal=subtotal+row.value end
    U.panel(dl,x,y,w,S(36),P.card,1,S(9),U.mix(color,P.line,.65))
    dl:AddRectFilled({x+S(1),y+S(8)},{x+S(4),y+S(28)},U.u32(color),S(2))
    U.icon(dl,x+S(21),y+S(18),icon,color,14)
    U.text_mid(dl,x+S(38),y+S(18),label,color,F.semi,13)
    right(dl,x+w-S(12),y+S(10),number(subtotal)..'g',P.text,13)
    y=y+S(43)
    if #rows==0 then U.text(dl,x+S(12),y,'No items yet',P.faint,F.text,13);y=y+S(26) end
    for i,row in ipairs(rows) do
        local row_height=(row.detail or show_share) and 42 or 27
        if i%2==1 then dl:AddRectFilled({x,y-S(2)},{x+w,y+S(row_height-3)},U.u32(P.card,.48),S(5)) end
        local text=U.fit(row.name,F.text,14,w-S(155))
        U.text(dl,x+S(10),y,text,P.text,F.text,14)
        right(dl,x+w-S(103),y,'x'..number(row.count),P.dim,13,F.text)
        right(dl,x+w-S(10),y,row.unit and number(row.value)..'g' or 'unpriced',row.unit and P.ok or P.faint,14)
        if row.detail or show_share then
            local text=row.detail or ''
            if row.pricing_kind=='stack' then text=text..string.format('  /  %.2fg each',row.unit) end
            if show_share then text=string.format('Item share: %.1f%%',row.item_share or 0)..(text~='' and '  |  '..text or '') end
            U.text(dl,x+S(10),y+S(20),U.fit(text,F.text,10,w-S(20)),P.dim,F.text,10)
        end
        y=y+S(row_height)
    end
    return y+S(14)
end
function V.content_height(mode,groups)
    local height=(mode=='digging' and 8 or 4)*23+12
    for _,key in ipairs({'vendor','auction','unpriced'}) do
        local rows=groups[key]
        if key~='unpriced' or #rows>0 then
            height=height+57
            if #rows==0 then height=height+26 end
            for _,row in ipairs(rows) do height=height+((row.detail or mode~='hunting') and 42 or 27) end
        end
    end
    return height
end
function V.draw(d,environment,save)
    local dt=math.max(.001,math.min(.1,imgui.GetIO().DeltaTime or .016))
    local scale=math.max(.65,math.min(2,d.ui.scale))
    if not U.frame(dt,scale,imgui.GetTime()) then return end
    U.apply_theme(d.ui.theme);U.set_window_alpha(d.ui.opacity)
    if not d.ui.shown then return end
    local position_mode=d.ui.minimized and 'bar' or 'window'
    if V.position_mode~=position_mode then V.place=true;V.position_mode=position_mode end
    if d.ui.minimized then
        local sw,sh=vana.ui.screen();sw,sh=sw or 1920,sh or 1080
        local hunting=d.ui.tab=='hunting'
        local net=Model.net(d,d.ui.tab)
        local parts={
            {text='HGATHER',color='#FFFFFF',font=F.semi,size=16},
            {text=Model.by_mode[d.ui.tab].label,color=P.text,font=F.text,size=13},
        }
        if hunting then parts[#parts+1]={text=number(d.runs.hunting.kills)..' kills',color='#FFFFFF',font=F.semi,size=14} end
        parts[#parts+1]={text=number(net)..'g',color=P.ok,font=F.semi,size=14}
        parts[#parts+1]={text=number(math.floor(net*3600/math.max(1,d.elapsed)))..'g/h',color='#FFFFFF',font=F.semi,size=14}
        local cursor=S(30)
        for _,part in ipairs(parts) do
            part.x=cursor
            cursor=cursor+U.measure(part.text,part.font,part.size)+S(18)
        end
        local w,h=cursor+S(25),S(30)
        local px,py=d.ui.bar_x or d.ui.x or S(60),d.ui.bar_y or d.ui.y or S(70)
        local x,y=math.max(0,math.min(px,sw-w-20)),math.max(0,math.min(py,sh-h-20))
        if V.place or x~=px or y~=py then imgui.SetNextWindowPos({x,y},U.ALWAYS);V.place=false end
        imgui.SetNextWindowSize({w,h},U.ALWAYS)
        U.push_theme()
        if imgui.Begin('HGather###hgather_native',nil,U.WINDOW_FLAGS) then
            x,y=imgui.GetWindowPos();d.ui.bar_x,d.ui.bar_y=x,y
            local dl=imgui.GetWindowDrawList()
            U.panel(dl,x,y,w,h,P.bg,1,S(8),U.mix(P.accent2,P.line,.6))
            dl:AddLine({x+S(9),y+h-S(1)},{x+w-S(9),y+h-S(1)},U.u32(P.accent2,.65),1)
            U.icon(dl,x+S(16),y+S(15),'box-open',P.accent2,13)
            for _,part in ipairs(parts) do
                U.text_mid(dl,x+part.x,y+S(15),part.text,part.color,part.font,part.size)
            end
            if U.icon_button(dl,'hg_restore',x+w-S(31),y+S(3),S(24),'plus',P.dim,'Restore HGather') then
                d.ui.minimized=false;V.place=true;save()
            end
        end
        imgui.End();U.pop_theme();U.set_window_alpha(1)
        return
    end
    local groups=Model.rows(d,d.ui.tab)
    local screenW,screenH=vana.ui.screen()
    screenW,screenH=screenW or 1920,screenH or 1080
    -- Match the summary and section drawing heights, including empty messages
    -- and the second line used for stack details. Recalculate every frame.
    local natural=S(212+V.content_height(d.ui.tab,groups)+8)
    local h=math.min(natural,math.max(1,screenH-40))
    local w=S(d.ui.width)
    local px,py=d.ui.x or S(60),d.ui.y or S(70)
    local x=math.max(0,math.min(px,screenW-w-20))
    local y=math.max(0,math.min(py,screenH-h-20))
    if V.place or x~=px or y~=py then imgui.SetNextWindowPos({x,y},U.ALWAYS);V.place=false end
    imgui.SetNextWindowSize({w,h},U.ALWAYS)
    U.push_theme()
    if imgui.Begin('HGather###hgather_native',nil,U.WINDOW_FLAGS) then
        local x,y=imgui.GetWindowPos()
        d.ui.x,d.ui.y=x,y
        local dl=imgui.GetWindowDrawList()
        U.shadow(dl,x,y,w,h,S(16))
        U.panel(dl,x,y,w,h,P.bg,1,S(16),P.line)
        U.aurora(dl,x,y,w,S(82),imgui.GetTime(),S(16))
        U.icon(dl,x+S(32),y+S(34),'box-open',P.cyan,23)
        U.gradient_text(dl,x+S(55),y+S(13),'HGATHER',P.cyan,P.accent,F.dispb,27)
        U.text(dl,x+S(55),y+S(45),'Gathering journal  /  VanaCore',P.dim,F.text,11)
        if U.icon_button(dl,'hg_minimize',x+w-S(102),y+S(19),S(30),'window-minimize',P.dim,'Minimize HGather') then d.ui.minimized=true;V.settings=false;save() end
        if U.icon_button(dl,'hg_settings',x+w-S(68),y+S(19),S(30),'gear',P.dim,'Settings') then V.settings=not V.settings end
        if U.icon_button(dl,'hg_close',x+w-S(34),y+S(19),S(30),'xmark',P.dim,'Hide /hgather show') then d.ui.shown=false;save() end
        line(dl,x+S(16),y+S(75),w-S(32))
        local gap=S(4);local bw=(w-S(32)-6*gap)/7
        local labels={'Dig','Harv','Exca','Log','Mine','Fish','Hunt'}
        for i,mode in ipairs(Model.modes) do
            if U.button(dl,'hg_tab_'..mode.id,x+S(16)+(i-1)*(bw+gap),y+S(86),bw,S(29),labels[i],P.accent,d.ui.tab==mode.id and 'solid' or 'soft',nil,F.semi,12) then
                d.ui.tab=mode.id;save()
            end
        end
        local footer=y+h-S(70)
        imgui.SetCursorScreenPos({x+S(16),y+S(128)})
        local body_height=S(V.content_height(d.ui.tab,groups)+8)
        local viewport_height=math.max(S(30),h-S(212))
        local scroll_flags=128+(body_height>viewport_height and 16384 or 0)
        imgui.SetNextWindowContentSize({0,body_height})
        if imgui.BeginChild('##hgather_items_'..d.ui.tab,{w-S(32),viewport_height},0,scroll_flags) then
            local cx,cy=imgui.GetCursorScreenPos()
            local contentY=cy
            local childDL=imgui.GetWindowDrawList();local cw=w-S(46)
            cy=summary(childDL,cx+S(5),cy,cw-S(10),d,environment)
            local show_share=d.ui.tab~='hunting'
            cy=item_section(childDL,cx,cy,cw,'VENDOR  '..#groups.vendor,groups.vendor,P.warn,'store',show_share)
            cy=item_section(childDL,cx,cy,cw,'AUCTION HOUSE  '..#groups.auction,groups.auction,P.accent2,'gavel',show_share)
            if #groups.unpriced>0 then cy=item_section(childDL,cx,cy,cw,'NEEDS A PRICE',groups.unpriced,P.dim,'tag',show_share) end
            imgui.SetCursorScreenPos({cx,contentY});imgui.Dummy({cw,cy-contentY})
        end
        imgui.EndChild()
        line(dl,x+S(16),footer-S(8),w-S(32))
        local net=Model.net(d,d.ui.tab)
        U.text(dl,x+S(20),footer,'TOTAL VALUE',P.dim,F.semi,11)
        U.text(dl,x+S(20),footer+S(18),number(net)..'g',P.ok,F.dispb,26)
        right(dl,x+w-S(20),footer+S(3),number(math.floor(net*3600/math.max(1,d.elapsed)))..'g / hour',P.text,16,F.semi)
        right(dl,x+w-S(20),footer+S(26),'Saved per character',P.faint,11,F.text)
        if V.settings then V.draw_settings(d,save) end
    end
    imgui.End();U.pop_theme();U.set_window_alpha(1)
end
function V.draw_settings(d,save)
    local sw,sh=vana.ui.screen();local w,h=S(490),S(530)
    imgui.SetNextWindowPos({(sw-w)/2,(sh-h)/2},U.FIRST_USE_EVER)
    imgui.SetNextWindowSize({w,h},U.ALWAYS)
    U.push_theme()
    if imgui.Begin('##hgather_settings',nil,U.WINDOW_FLAGS) then
        local x,y=imgui.GetWindowPos();local dl=imgui.GetWindowDrawList()
        U.shadow(dl,x,y,w,h,S(16));U.panel(dl,x,y,w,h,P.bg,1,S(16),P.line)
        U.aurora(dl,x,y,w,S(90),imgui.GetTime(),S(16))
        U.text(dl,x+S(24),y+S(19),'HGather settings',P.text,F.dispb,26)
        U.text(dl,x+S(24),y+S(51),'Your run survives reloads and character changes.',P.dim,F.text,12)
        U.section(dl,x+S(24),y+S(91),w-S(48),'APPEARANCE','sliders')
        U.text(dl,x+S(24),y+S(130),'Size',P.dim,F.text,14)
        -- Keep the widget's pending value separate from the scale used to draw
        -- the windows. Moving its own geometry during a drag caused feedback.
        if V.scale_draft==nil or V.scale_source~=d.ui.scale then
            V.scale_draft=d.ui.scale;V.scale_source=d.ui.scale
        end
        local n,moved,released=U.slider(dl,'hg_scale',x+S(140),y+S(140),S(235),V.scale_draft,.65,2,'%.2fx')
        if moved then V.scale_draft=n end
        if released and V.scale_draft~=d.ui.scale then
            d.ui.scale=V.scale_draft;V.scale_source=d.ui.scale;save()
        end
        U.text(dl,x+S(24),y+S(180),'Opacity',P.dim,F.text,14)
        n,moved,released=U.slider(dl,'hg_alpha',x+S(140),y+S(190),S(235),d.ui.opacity,.5,1,'%.2f')
        if moved then d.ui.opacity=n end;if released then save() end
        local themes={{'aurora','Aurora'},{'ranger','Ranger'},{'harvest','Harvest'}}
        for i,t in ipairs(themes) do
            if U.button(dl,'hg_theme_'..t[1],x+S(24+(i-1)*147),y+S(225),S(138),S(32),t[2],P.accent,d.ui.theme==t[1] and 'solid' or 'soft',nil,F.semi,13) then d.ui.theme=t[1];save() end
        end
        local value,pressed=U.toggle(dl,'hg_subtract',x+S(24),y+S(292),'Subtract greens / broken tools',d.subtract_costs)
        if pressed then d.subtract_costs=value;save() end
        U.text(dl,x+S(24),y+S(331),'Vendor cutoff',P.text,F.text,14)
        if V.threshold_draft==nil or V.threshold_source~=Model.threshold(d) then
            V.threshold_draft=Model.threshold(d);V.threshold_source=Model.threshold(d)
        end
        n,moved,released=U.slider(dl,'hg_threshold',x+S(160),y+S(340),S(215),V.threshold_draft,0,10000,'%.0fg')
        if moved then V.threshold_draft=math.floor(n+.5) end
        if released then d.vendor_threshold=V.threshold_draft;V.threshold_source=d.vendor_threshold;save() end
        U.text(dl,x+S(24),y+S(366),'Both AH rates below cutoff use Vendor. 0 disables the cutoff.',P.dim,F.text,11)
        U.text(dl,x+S(24),y+S(398),'Singles: /hgather price item name:gil',P.dim,F.text,12)
        U.text(dl,x+S(24),y+S(421),'Stacks: /hgather stackprice item name:gil',P.dim,F.text,12)
        if U.button(dl,'hg_done',x+S(24),y+h-S(65),w-S(48),S(40),'Done',P.accent,'solid') then V.settings=false;save() end
    end
    imgui.End();U.pop_theme()
end
return V
