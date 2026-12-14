local seed = require('prices')
local decode_new = require('fishing').new
local zones = require('fishing_zones')
local M = {}
M.modes = {
    {id='digging',label='Digging',prefix='dig'}, {id='harvest',label='Harvest',prefix='harv'},
    {id='excavate',label='Excavate',prefix='exca'}, {id='logging',label='Logging',prefix='logg'},
    {id='mining',label='Mining',prefix='mine'}, {id='fishing',label='Fishing',prefix='fish'},
    {id='hunting',label='Hunting',prefix='hunt'},
}
M.by_mode = {}
for _, m in ipairs(M.modes) do M.by_mode[m.id]=m end
local name_ids = {}
local function index_names()
    name_ids={}
    for id,row in pairs(seed) do
        if type(id)=='number' then for _,name in ipairs(row.names) do name_ids[name:lower()]=id end end
    end
end
index_names()
function M.threshold(d)
    local n=tonumber(d.vendor_threshold)
    if not n or n~=n or n<0 or n==math.huge then return 500 end
    return math.floor(n)
end
function M.market_prices(vendor,single,stack,size,threshold)
    threshold=threshold or 500
    local bothLow=single~=nil and single<threshold and (size==1 or (stack~=nil and stack/size<threshold))
    local sp,sb=vendor,'vendor'
    if not bothLow and single and single>vendor then sp,sb=single,'auction' end
    local tp,tb,method=sp*size,sb,'single_fallback'
    if bothLow then tp,tb,method=vendor*size,'vendor','last5'
    elseif size>1 and stack~=nil then tp,tb,method=math.max(vendor*size,stack),stack>vendor*size and 'auction' or 'vendor','last5' end
    return sp,sb,tp,tb,method
end
local function manual(d,field,names)
    for _,name in ipairs(names) do if d.manual_prices and d.manual_prices[field..':'..name] then return true end end
    return false
end
function M.apply_price_update(d,force)
    if not seed.revision or (d.price_revision==seed.revision and not force) then return false end
    d.stack_prices=d.stack_prices or {}
    for id,row in pairs(seed) do
        if type(id)=='number' then
            for _,name in ipairs(row.names) do
                d.prices[name:lower()]=row.price
                d.stack_prices[name:lower()]=row.stack_price
            end
        end
    end
    d.price_revision=seed.revision
    d.schema=3
    return true
end
function M.set_price(d,name,value,is_stack)
    local field=is_stack and 'stack_prices' or 'prices'
    d[field]=d[field] or {}
    d.manual_prices=d.manual_prices or {}
    name=name:lower()
    local id=(d.fetched_names or {})[name] or name_ids[name]
    local record=id and ((d.fetched_prices or {})[tostring(id)] or seed[id])
    if record then for _,alias in ipairs(record.names) do d[field][alias]=value;d.manual_prices[field..':'..alias]=true end
    else d[field][name]=value;d.manual_prices[field..':'..name]=true end
end
function M.reload_prices(d,path)
    local chunk,why=loadfile(path)
    if not chunk then return nil,why end
    local ok,fresh=pcall(chunk)
    if not ok or type(fresh)~='table' then return nil,'Invalid prices file' end
    for id,row in pairs(fresh) do
        if type(id)=='number' then
            if type(row)~='table' or type(row.price)~='number' or row.price<0 or row.price~=row.price
                or row.price==math.huge or type(row.names)~='table'
                or (row.basis~='vendor' and row.basis~='auction') then return nil,'Invalid price record' end
            if row.stack_price~=nil and (type(row.stack_price)~='number' or row.stack_price<0 or row.stack_price~=row.stack_price or row.stack_price==math.huge) then return nil,'Invalid stack price' end
            if row.stack_size~=nil and (type(row.stack_size)~='number' or row.stack_size<1 or row.stack_size%1~=0) then return nil,'Invalid stack size' end
            if row.stack_basis~=nil and row.stack_basis~='vendor' and row.stack_basis~='auction' then return nil,'Invalid stack price source' end
            for _,field in ipairs({'vendor','single_average','stack_average'}) do
                local value=row[field]
                if value~=nil and (type(value)~='number' or value<0 or value~=value or value==math.huge) then return nil,'Invalid market metadata' end
            end
            for _,name in ipairs(row.names) do if type(name)~='string' then return nil,'Invalid item alias' end end
        elseif id~='revision' then return nil,'Unexpected prices metadata' end
    end
    if type(fresh.revision)~='string' then return nil,'Missing price revision' end
    seed=fresh;index_names();M.apply_price_update(d,true)
    return true
end
function M.defaults()
    local d = {schema=3, imported=false, prices={}, stack_prices={}, fetched_prices={},fetched_names={},auto_price_failures={},auto_fetch=true,elapsed=0, started=false,
        ui={shown=true,minimized=false,scale=1,width=460,tab='digging',theme='aurora',opacity=1},
        dig_skill=100,skill_gained=0,costs={greens=62,pickaxe=120,sickle=400,hatchet=300},
        subtract_costs=false,vendor_threshold=500,manual_prices={},runs={}}
    for _, m in ipairs(M.modes) do d.runs[m.id]={tries=0,items=0,breaks=0,monsters=0,kills=0,steals=0,gil=0,rewards={}} end
    return d
end
function M.import_legacy(d, old, path, now)
    if d.imported then return false end
    for _, mode in ipairs(M.modes) do
        local run, p = d.runs[mode.id], mode.prefix
        for _, key in ipairs({'tries','items','break','monst','kills','steals','rawgil'}) do
            local dst=({['break']='breaks',monst='monsters',rawgil='gil'})[key] or key
            if tonumber(old[p..'_'..key]) then run[dst]=tonumber(old[p..'_'..key]) end
        end
        if type(old[p..'_rewards'])=='table' then
            for name,count in pairs(old[p..'_rewards']) do
                if type(name)=='string' and tonumber(count) then run.rewards[name:lower()]=tonumber(count) end
            end
        end
    end
    for _, entry in ipairs(old.item_index or {}) do
        local name,value=entry:match('^(.-):(%d+%.?%d*)$')
        if name then d.prices[name:lower()]=tonumber(value) end
    end
    local function first(table,key,fallback)
        local v=table and table[key]; if type(v)=='table' then v=v[1] end
        return tonumber(v) or fallback
    end
    d.dig_skill=first(old.digging,'dig_skill',100)
    d.costs.greens=first(old.digging,'gysahl_cost',62)
    d.costs.pickaxe=first(old.mining,'pickaxe_cost',120)
    d.costs.sickle=first(old.harvest,'sickle_cost',400)
    d.costs.hatchet=first(old.logging,'hatchet_cost',300)
    local age=now and tonumber(old.first_attempt) and now-tonumber(old.first_attempt)/1000
    if age and age>=0 and age<31*86400 and tonumber(old.first_attempt)>0 then d.elapsed=age end
    for _,run in pairs(d.runs) do if run.tries>0 or run.items>0 then d.started=true end end
    d.imported=true; d.imported_from=path; d.imported_at=os.time()
    return true
end
function M.price(d,name,item_id)
    name=name:lower()
    local id=item_id or (d.fetched_names or {})[name] or name_ids[name]
    local record=id and ((d.fetched_prices or {})[tostring(id)] or seed[id])
    local price=d.prices[name]
    if price==nil and record then
        -- Name and log-name aliases share an item ID, including 'pine nuts'.
        for _,alias in ipairs(record.names) do if d.prices[alias]~=nil then price=d.prices[alias]; break end end
        if price==nil then price=record.price end
    end
    if record and record.vendor~=nil and record.stack_method~='override' and (price==nil or price==record.price) and not manual(d,'prices',record.names) then
        local selected,basis=M.market_prices(record.vendor,record.single_average,record.stack_average,record.stack_size or 1,M.threshold(d))
        return selected,basis
    end
    return tonumber(price), record and record.basis or (price and 'auction' or 'unpriced')
end
function M.rows(d,mode)
    local groups={vendor={},auction={},unpriced={}}
    local total,count=0,0
    local merged={}
    for name,qty in pairs(d.runs[mode].rewards) do
        local key=(d.fetched_names or {})[name:lower()] or name_ids[name:lower()] or name:lower()
        local entry=merged[key]
        if entry then entry.qty=entry.qty+qty;if name<entry.name then entry.name=name end
        else merged[key]={name=name,qty=qty} end
    end
    for _,entry in pairs(merged) do
        local name,qty=entry.name,entry.qty
        local price,basis=M.price(d,name)
        local id=(d.fetched_names or {})[name:lower()] or name_ids[name:lower()]
        local record=id and ((d.fetched_prices or {})[tostring(id)] or seed[id])
        local size=record and record.stack_size or 1
        local stacks=math.floor(qty/size)
        local stack_price=d.stack_prices and d.stack_prices[name:lower()]
        if stack_price==nil and record then
            for _,alias in ipairs(record.names) do
                if d.stack_prices and d.stack_prices[alias]~=nil then stack_price=d.stack_prices[alias];break end
            end
            if stack_price==nil then stack_price=record.stack_price end
        end
        if size<=1 or stack_price==nil then stacks=0 end
        local remainder=qty-stacks*size
        local stack_basis=record and record.stack_basis or basis
        local stack_method=record and record.stack_method
        if record and record.vendor~=nil and record.stack_method~='override' and (stack_price==nil or stack_price==record.stack_price) and not manual(d,'stack_prices',record.names) then
            local _,_,selected,selected_basis,method=M.market_prices(record.vendor,record.single_average,record.stack_average,size,M.threshold(d))
            stack_price,stack_basis,stack_method=selected,selected_basis,method
        end
        local stack_row
        if stacks>0 then
            local value=stack_price*stacks
            stack_row={name=name,count=stacks*size,value=value,unit=stack_price/size,stacks=stacks,stack_size=size,
                detail=string.format('%d stack%s of %d',stacks,stacks==1 and '' or 's',size)..(stack_method=='single_fallback' and ' (single-price fallback)' or ''),pricing_kind='stack'}
            groups[stack_basis][#groups[stack_basis]+1]=stack_row
            total=total+value
        end
        if remainder>0 then
            local value=(price or 0)*remainder
            if stack_row and stack_basis==basis then
                stack_row.count=qty;stack_row.value=stack_row.value+value
                stack_row.detail=stack_row.detail..string.format(' + %d single%s',remainder,remainder==1 and '' or 's')
                stack_row.pricing_kind='mixed';stack_row.unit=stack_row.value/qty
            else
                groups[basis][#groups[basis]+1]={name=name,count=remainder,value=value,unit=price,detail=stacks>0 and 'Singles' or nil,pricing_kind='single'}
            end
            total=total+value
        end
        count=count+qty
    end
    for _,rows in pairs(groups) do
        for _,row in ipairs(rows) do
            local key=(d.fetched_names or {})[row.name:lower()] or name_ids[row.name:lower()] or row.name:lower()
            row.item_share=count>0 and merged[key].qty/count*100 or 0
        end
    end
    for _,rows in pairs(groups) do table.sort(rows,function(a,b) return a.name<b.name end) end
    return groups,total,count
end
function M.net(d,mode)
    local _,total=M.rows(d,mode)
    local r=d.runs[mode]
    total=total+(r.gil or 0)
    if d.subtract_costs then
        if mode=='digging' then total=total-r.tries*d.costs.greens
        elseif mode=='mining' or mode=='excavate' then total=total-r.breaks*d.costs.pickaxe
        elseif mode=='logging' then total=total-r.breaks*d.costs.hatchet
        elseif mode=='harvest' then total=total-r.breaks*d.costs.sickle end
    end
    return total
end
function M.new(get_data,services)
    local self={pending=nil,last_result={},decoder=decode_new(),last_event=0}
    function self:reset_runtime() self.pending=nil;self.last_result={};self.decoder=decode_new() end
    function self:changed()
        local d=get_data();d.started=true;d.ui.shown=true;self.last_event=services.clock()
        services.save()
    end
    function self:reward(mode,name,count)
        local r=get_data().runs[mode]
        name=name:lower();count=count or 1
        r.rewards[name]=(r.rewards[name] or 0)+count;r.items=r.items+count
        if services.unpriced and M.price(get_data(),name)==nil then services.unpriced(name) end
    end
    function self:packet_in(e,actor,zone)
        if e.injected then return end
        if e.id==0x00B then self.pending=nil;self.zone_empty=false end
        local result=self.decoder(e.id,e.data or e.data_modified,actor,zones[zone],services.clock())
        if not result then return end
        local r=get_data().runs.fishing;r.tries=r.tries+1
        if result.kind=='catch' then
            local item=services.item(result.item_id)
            self:reward('fishing',item and (item.log_name or item.name) or ('item #'..result.item_id),result.count)
        elseif result.kind=='monster' then r.monsters=r.monsters+1 end
        self:changed()
    end
    local function u16(data,offset)
        if not data or #data<offset+2 then return nil end
        return data:byte(offset+1)+data:byte(offset+2)*256
    end
    function self:packet_out(e,target_name)
        if e.blocked then return end
        local data=e.data_modified or e.data
        if e.id==0x01A and u16(data,10)==0x11 then
            self.pending={mode='digging',at=services.clock()}
        elseif e.id==0x036 then
            local names={['mining point']='mining',['excavation point']='excavate',['harvesting point']='harvest',['harvesting poin']='harvest',['logging point']='logging'}
            local mode=names[(target_name or ''):lower()]
            if mode then self.pending={mode=mode,at=services.clock()} end
        end
    end
    function self:text(e,name,zone)
        if e.injected then return end
        local text=(e.message or ''):gsub('[\30\31].',''):gsub('\127.',''):lower()
        local t=services.clock()
        -- Text failure/success duplicates from chat plugins do not create extra rewards.
        if self.last_result[text] and t-self.last_result[text]<1 then return end
        self.last_result[text]=t
        for key,time in pairs(self.last_result) do if t-time>2 then self.last_result[key]=nil end end
        local d=get_data()
        local pending=self.pending
        if pending and t-pending.at<60 then
            local mode=pending.mode
            local result,failed,broken
            if mode=='digging' then
                if text:find('the zone has nothing left to dig up',1,true) then self.zone_empty=true end
                local gained,skill=text:match('skill increases by ([%d%.]+).-raising it to ([%d%.]+)')
                if gained then d.skill_gained=d.skill_gained+tonumber(gained);d.dig_skill=tonumber(skill);self:changed() end
                result=text:match('obtained:%s*(.-)%.%s*$')
                failed=text:find('you dig and you dig',1,true)
            else
                local patterns={mining='dig up an? ([^,!%.]+)',excavate='dig up an? ([^,!%.]+)',harvest='harvest an? ([^,!%.]+)',logging='cut off an? ([^,!%.]+)'}
                result=text:match(patterns[mode])
                failed=text:find('unable to ',1,true)
                broken=text:find('your pickaxe breaks',1,true) or text:find('your sickle breaks',1,true) or text:find('your hatchet breaks',1,true)
            end
            if result or failed or broken then
                local r=d.runs[mode];r.tries=r.tries+1
                if result then self:reward(mode,result,1);self.zone_empty=false end
                if broken then r.breaks=r.breaks+1 end
                self.pending=nil;self:changed();return
            end
        end
        -- Native packet results are authoritative in mapped fishing zones.
        if not zones[zone] and name then
            local who=name:lower()
            local rest=text:match('^you caught (.-)[!%.]%s*$')
            if not rest and text:sub(1,#who+8)==who..' caught ' then rest=text:sub(#who+9):match('^(.-)[!%.]%s*$') end
            if rest then
                local r=d.runs.fishing;r.tries=r.tries+1
                if rest=='a monster' then r.monsters=r.monsters+1
                else local n,item=rest:match('^(%d+) (.+)$');self:reward('fishing',item or rest:gsub('^an? ',''),tonumber(n) or 1) end
                self:changed();return
            end
        end
        if d.ui.tab=='hunting' and name then
            local who=name:lower():gsub('([^%w])','%%%1')
            local gil=text:match('^'..who..' obtains ([%d,]+) gil%.') or text:match('^'..who..' mugs ([%d,]+) gil')
            local item=text:match('^'..who..' obtains an? ([^%.]+)%.')
            local stolen=text:match('^'..who..' steals an? (.-) from ')
            local r=d.runs.hunting
            if gil then r.gil=r.gil+tonumber((gil:gsub(',','')));self:changed()
            elseif item or stolen then self:reward('hunting',item or stolen,1);if stolen then r.steals=r.steals+1 end;self:changed()
            elseif text:match('^'..who..' defeats ') then r.kills=r.kills+1;self:changed() end
        end
    end
    return self
end
return M
