addon.name='hgather-vanacore'
addon.author='Hastega; native VanaCore port for Isaac'
addon.version='2.3.3-review'
addon.desc='Native gathering journal with persistent runs, vendor/AH values and packet-based fishing.'

if not vana or not vana.imgui then print('HGather needs VanaCore with native ImGui support.');return end
-- Do not count a run in two addons or import settings before the old addon saves.
for _,loaded in ipairs(vana.addons and vana.addons.loaded and vana.addons.loaded() or {}) do
    if loaded.name:lower()=='hgather' then
        print('HGather: save and unload the Ashita HGather first, then reload hgather-vanacore.');return
    end
end
local Model=require('model')
local AutoPrice=require('autoprice')
local Migration=require('migration')
local View=require('view')
local store,engine,autoprice
local function save()
    if store and store.ready then
        local ok,why=store:save()
        if not ok then vana.log('HGather save failed: '..tostring(why)) end
    end
end
local function migrate(s)
    if not s or not s.ready then return end
    if s.data.imported then
        if Model.apply_price_update(s.data) then s:save();print('HGather: latest single/stack prices applied; run retained.') end
        return
    end
    local name,id=vana.game.character()
    if not name or not id then return end
    local path=vana.paths.install..'/config/addons/hgather/'..name..'_'..string.format('%d',id)..'/settings.lua'
    if vana.fs.exists(path) then
        local old,why=Migration.read(path)
        if not old then print('HGather: could not import saved run: '..tostring(why));return end
        if Model.import_legacy(s.data,old,path,vana.time.clock()) then
            Model.apply_price_update(s.data)
            local ok,error=s:save()
            if not ok then print('HGather: import was read but could not be saved: '..tostring(error));return end
            local r=s.data.runs.digging
            print(string.format('HGather: imported %d items / %d digs and your saved prices. Original settings kept.',r.items,r.tries))
        end
    else
        s.data.imported=true;s.data.imported_from='New native session';Model.apply_price_update(s.data);s:save()
    end
end
store=vana.settings.register({scope='character',defaults=Model.defaults(),changed=function(data,s)
    if engine then engine:reset_runtime() end
    if autoprice then autoprice:reset() end
    View.place=true;View.scale_draft=nil;View.scale_source=nil;migrate(s)
end})
engine=Model.new(function() return store.data end,{
    clock=function() return vana.time.clock() end,
    item=function(id) return vana.gamedata.items[id] end,
    save=save,
    unpriced=function(name) if autoprice then autoprice:enqueue(name) end end,
})
autoprice=AutoPrice.new(function() return store.data end,{
    clock=function() return vana.time.clock() end,wall=os.time,save=save,log=print,
    identity=function() local name,id=vana.game.character();return name and id and (name..':'..id) or nil end,
    find=function(name) return vana.gamedata.find and vana.gamedata.find('items',name) end,
    item=function(id) return vana.gamedata.items[id] end,
    get=vana.http and vana.http.get,
})
if not vana.http or not vana.http.get or not vana.gamedata.find then
    print('HGather: automatic price lookups need a VanaCore build with vana.http.get and vana.gamedata.find. Tracking remains available.')
end
migrate(store)
local function identity()
    local name,id=vana.game.character()
    local _,zone=vana.game.self()
    return name,id,zone
end
vana.on('login',function() migrate(store) end)
vana.on('packet_in',function(e)
    if e.id~=0x027 and e.id~=0x036 and e.id~=0x043 and e.id~=0x00B then return end
    local _,id,zone=identity()
    if id and store.ready then engine:packet_in(e,id,zone) end
end)
vana.on('packet_out',function(e)
    if e.id~=0x01A and e.id~=0x036 then return end
    if not store.ready then return end
    local t=vana.game.target()
    local target=t and t.active and vana.game.entity(t.index)
    engine:packet_out(e,target and target.name)
end)
vana.on('text_in',function(e)
    if not store.ready then return end
    local name,_,zone=identity()
    if name then engine:text(e,name,zone) end
end)

local phase_names={'New Moon','Waxing Crescent','Waxing Crescent','First Quarter','Waxing Gibbous','Waxing Gibbous','Full Moon','Waning Gibbous','Waning Gibbous','Last Quarter','Waning Crescent','Waning Crescent'}
local context,context_at=nil,-100
local function environment(now)
    if context and now-context_at<1 then context.zone_empty=engine.zone_empty;return context end
    context_at=now
    local world=vana.game.world() or {}
    local time=os.time()
    if world.server_time and math.abs(world.server_time-time)<86400 then time=world.server_time end
    -- Same server-time conversion used by VanaCore's own game-world reader.
    local minutes=math.floor((time-1009810800)*25/60)+886*518400
    local cycle=(math.floor(minutes/1440)+26)%84
    local percent=cycle>=42 and math.floor(100*(cycle-42)/42+.5) or math.floor(100*(1-cycle/42)+.5)
    local phase=(math.floor(((cycle+3)%84)/7)+6)%12
    local greens=0;local bag=vana.game.container(0)
    if bag then for i=1,(bag.capacity or 81)-1 do local item=bag[i];if item and item.id==4545 then greens=greens+item.count end end end
    context={moon=phase_names[phase+1],moon_percent=percent,weather=world.weather or 0,greens=greens,zone_empty=engine.zone_empty}
    return context
end
local previous_clock=vana.time.clock()
local last_save=previous_clock
vana.on('present',function()
    if not store.ready then return end
    local now=vana.time.clock()
    local delta=math.max(0,math.min(5,now-previous_clock));previous_clock=now
    if store.data.started then store.data.elapsed=store.data.elapsed+delta end
    if now-last_save>=10 then save();last_save=now end
    autoprice:tick()
    View.draw(store.data,environment(now),save)
end)
vana.on('unload',function() autoprice:reset();save() end)

local aliases={dig='digging',digg='digging',mine='mining',fish='fishing',hunt='hunting',log='logging',logg='logging',harv='harvest',exca='excavate'}
local function mode_name(value) return Model.by_mode[value] and value or aliases[value] end
vana.on('command',function(e)
    local cmd,rest=e.command:match('^/(%S+)%s*(.-)%s*$')
    if not cmd or cmd:lower()~='hgather' then return end
    if not store.ready then print('HGather: log into a character first.');return true end
    local action,arg=rest:match('^(%S+)%s*(.-)$');action=(action or ''):lower()
    local d=store.data
    if action=='' or action=='edit' or action=='editor' then d.ui.shown=true;View.settings=not View.settings
    elseif action=='show' or action=='hide' then d.ui.shown=action=='show';if action=='show' then d.ui.minimized=false end;save()
    elseif action=='minimize' or action=='restore' then d.ui.shown=true;d.ui.minimized=action=='minimize';View.settings=false;View.place=true;save()
    elseif action=='save' then save();print('HGather: session and settings saved.')
    elseif action=='reload' then store:reload();engine:reset_runtime();View.place=true;print('HGather: native settings reloaded.')
    elseif action=='report' then
        local r=d.runs[d.ui.tab]
        print(string.format('HGather %s: %d attempts, %d items, %sg.',d.ui.tab,r.tries,r.items,View.number(Model.net(d,d.ui.tab))))
    elseif action=='clear' then
        local mode=mode_name(arg:lower())
        if arg:lower()=='all' then d.runs=Model.defaults().runs;d.elapsed=0;d.started=false;engine:reset_runtime();save()
        elseif mode then d.runs[mode]=Model.defaults().runs[mode];engine:reset_runtime();save()
        else print('HGather: /hgather clear digging|harvest|excavate|logging|mining|fishing|hunting|all') end
    elseif action=='price' or action=='stackprice' then
        local name,value=arg:match('^(.-):(%d+%.?%d*)$')
        if name then
            Model.set_price(d,name,tonumber(value),action=='stackprice')
            save();print('HGather: '..(action=='stackprice' and 'whole-stack' or 'single-item')..' price saved.')
        else print('Usage: /hgather '..action..' item name:gil') end
    elseif action=='autofetch' then
        local value=arg:lower()
        if value=='on' or value=='off' then d.auto_fetch=value=='on';autoprice:reset();save() end
        print('HGather automatic missing-price lookup: '..(d.auto_fetch==false and 'OFF' or 'ON')..'. /hgather autofetch on|off')
    elseif action=='prices' then
        local ok,why=Model.reload_prices(d,addon.path..'/prices.lua')
        if ok then save();print('HGather: latest single/stack prices loaded; run retained.') else print('HGather: prices unchanged: '..tostring(why)) end
    elseif action=='scale' then
        local n=tonumber(arg);if n and n>=.65 and n<=2 then d.ui.scale=n;save() else print('HGather: scale must be 0.65 to 2.0.') end
    elseif mode_name(action) then d.ui.tab=mode_name(action);d.ui.shown=true;save()
    else print('HGather: /hgather [show|hide|minimize|restore|save|reload|report|price|stackprice|prices|autofetch|scale|clear|dig|mine|fish|hunt]') end
    return true
end)
