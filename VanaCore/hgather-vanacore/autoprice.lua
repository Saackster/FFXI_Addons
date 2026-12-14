-- Public website GETs only. No game commands, packets, purchases or sales.
local Model=require('model')
local A={}
local function number(n)
    return type(n)=='number' and n==n and n>=0 and n<math.huge
end
local months={Jan=1,Feb=2,Mar=3,Apr=4,May=5,Jun=6,Jul=7,Aug=8,Sep=9,Oct=10,Nov=11,Dec=12}
function A.retry_after(value,now)
    local seconds=tonumber(value)
    if seconds then return math.max(0,seconds) end
    if type(value)~='string' then return nil end
    local day,month,year,hour,min,sec=value:match('%a+,%s+(%d+)%s+(%a+)%s+(%d+)%s+(%d+):(%d+):(%d+)%s+GMT')
    if not day or not months[month] then return nil end
    local local_time=os.time({year=tonumber(year),month=months[month],day=tonumber(day),hour=tonumber(hour),min=tonumber(min),sec=tonumber(sec),isdst=false})
    local offset=os.time(os.date('!*t',now))-now
    return math.max(0,local_time-offset-now)
end
function A.average(history,stack)
    if type(history)~='table' then error('Missing auction history') end
    local sales={}
    for i,row in ipairs(history) do
        if type(row)=='table' and row.stack==stack and number(row.sale) and number(row.sell_date) then
            sales[#sales+1]={sale=row.sale,date=row.sell_date,index=i}
        end
    end
    table.sort(sales,function(a,b) if a.date==b.date then return a.index<b.index end return a.date>b.date end)
    local count=math.min(5,#sales);if count==0 then return nil,0 end
    local sum=0;for i=1,count do sum=sum+sales[i].sale end
    return sum/count,count
end
function A.prices(vendor,single,stack,size)
    local bothLow=single~=nil and single<500 and (size==1 or (stack~=nil and stack/size<500))
    local sp,sb=vendor,'vendor'
    if not bothLow and single and single>vendor then sp,sb=single,'auction' end
    local tp,tb,method=sp*size,sb,'single_fallback'
    if bothLow then tp,tb,method=vendor*size,'vendor','last5'
    elseif size>1 and stack~=nil then
        tp,tb,method=math.max(vendor*size,stack),stack>vendor*size and 'auction' or 'vendor','last5'
    end
    return sp,sb,tp,tb,method
end
function A.new(get_data,s)
    local self={queue={},jobs={},busy=false,next_at=0,generation=0,owner=nil,scan_at=0}
    function self:reset()
        self.generation=self.generation+1
        local promise=self.promise;self.promise=nil
        self.queue={};self.jobs={};self.busy=false;self.scan_at=0
        if promise and promise.cancel then pcall(function() promise:cancel() end) end
    end
    function self:enqueue(name)
        local d=get_data()
        if d.auto_fetch==false or Model.price(d,name)~=nil then return end
        local found,id=pcall(s.find,name)
        if not found or not number(id) or id<1 or id>65535 or id%1~=0 then return end
        local key=tostring(id)
        local existing=self.jobs[key]
        if existing then existing.aliases[name:lower()]=true;return end
        local failed=(d.auto_price_failures or {})[key]
        if failed and (failed.retry_at or 0)>s.wall() then return end
        local loaded,item=pcall(s.item,id);if not loaded then return end
        if not item or not number(item.stack) or item.stack<1 or item.stack%1~=0 then return end
        local aliases={[name:lower()]=true}
        for _,field in ipairs({'name','log_name','log_plural'}) do
            if type(item[field])=='string' and item[field]~='' then aliases[item[field]:lower()]=true end
        end
        local job={id=id,size=item.stack,vendor=item.base_sell,vendor_source='vana.gamedata.items.base_sell',aliases=aliases,stage='single'}
        self.jobs[key]=job;self.queue[#self.queue+1]=job
    end
    function self:finish(job)
        local d=get_data();local names={}
        -- A manual price set during the request takes precedence.
        local any_unpriced=false
        for name in pairs(job.aliases) do names[#names+1]=name;if Model.price(d,name)==nil then any_unpriced=true end end
        table.sort(names)
        if any_unpriced then
            local sp,sb,tp,tb,method=A.prices(job.vendor,job.single,job.stack,job.size)
            local row={price=sp,basis=sb,stack_price=tp,stack_basis=tb,stack_size=job.size,
                stack_method=method,names=names,single_average=job.single,stack_average=job.stack,
                single_sales=job.single_count,stack_sales=job.stack_count or 0,checked_at=s.wall(),vendor=job.vendor,vendor_source=job.vendor_source}
            d.fetched_prices=d.fetched_prices or {};d.fetched_names=d.fetched_names or {}
            d.stack_prices=d.stack_prices or {}
            d.fetched_prices[tostring(job.id)]=row
            for _,name in ipairs(names) do
                d.fetched_names[name]=job.id
                if d.prices[name]==nil then d.prices[name]=sp end
                if d.stack_prices[name]==nil then d.stack_prices[name]=tp end
            end
        end
        if d.auto_price_failures then d.auto_price_failures[tostring(job.id)]=nil end
        self.jobs[tostring(job.id)]=nil;table.remove(self.queue,1);s.save()
    end
    function self:fail(job,why,status,headers)
        local d=get_data();d.auto_price_failures=d.auto_price_failures or {}
        local key=tostring(job.id);local old=d.auto_price_failures[key]
        local attempts=(old and old.attempts or 0)+1
        local permanent=status==403 or status==401 or status==404 or attempts>=3
        local delay=permanent and 86400 or (attempts==1 and 60 or 300)
        local retry=A.retry_after(headers and headers['retry-after'],s.wall())
        if retry and retry>delay then delay=retry end
        d.auto_price_failures[key]={attempts=attempts,retry_at=s.wall()+delay,error=tostring(why),status=status}
        local global_delay=(status==401 or status==403) and 86400 or 60
        self.next_at=math.max(self.next_at,s.clock()+math.max(global_delay,retry or 0))
        d.auto_price_pause_until=math.max(d.auto_price_pause_until or 0,s.wall()+math.max(global_delay,retry or 0))
        self.jobs[key]=nil;table.remove(self.queue,1);s.save()
        s.log('HGather price lookup '..job.id..' deferred: '..tostring(why))
    end
    function self:tick()
        local owner=s.identity()
        if owner~=self.owner then self:reset();self.owner=owner end
        local d=get_data()
        if not owner or d.auto_fetch==false then
            if self.busy or #self.queue>0 then self:reset() end
            return
        end
        if not s.get then return end
        if (d.auto_price_pause_until or 0)>s.wall() then return end
        if s.clock()>=self.scan_at then
            self.scan_at=s.clock()+10
            for _,run in pairs(d.runs) do for name in pairs(run.rewards) do self:enqueue(name) end end
        end
        if self.busy or s.clock()<self.next_at or #self.queue==0 then return end
        local job=self.queue[1]
        local url='https://catseyexi.com/api/item/'..job.id..'/auction?stack='..(job.stage=='stack' and '1' or '0')
        if job.stage=='vendor' then url='https://catseyexi.com/item/'..job.id end
        local generation=self.generation
        self.busy=true
        local function callback(res,err)
            if generation~=self.generation or s.identity()~=owner then return end
            self.busy=false;self.promise=nil;self.next_at=s.clock()+5
            if get_data().auto_fetch==false then self:reset();return end
            local current=get_data()
            current.auto_price_pause_until=math.max(current.auto_price_pause_until or 0,s.wall()+5)
            if err or not res or res.status~=200 then
                self:fail(job,err and err.message or ('HTTP '..tostring(res and res.status)),res and res.status,res and res.headers);return
            end
            local ok,why=pcall(function()
                if job.stage=='vendor' then
                    local value=(res.body or ''):match('>Vendor</p>%s*<p[^>]*>([%d,]+)')
                    job.vendor=value and tonumber((value:gsub(',','')))
                    job.vendor_source='catseyexi.com item page'
                    if not number(job.vendor) then error('Vendor value unavailable') end
                else
                    local data=res:json();local avg,count=A.average(data.history,job.stage=='stack' and 1 or 0)
                    if job.stage=='single' then job.single,job.single_count=avg,count else job.stack,job.stack_count=avg,count end
                end
            end)
            if not ok then self:fail(job,why);return end
            if job.stage=='single' and job.size>1 then job.stage='stack'
            elseif not number(job.vendor) then job.stage='vendor'
            else self:finish(job) end
        end
        local ok,promise=pcall(s.get,url,{timeout=20,max_time=25,max_size=2*1024*1024,follow=false},callback)
        if ok then self.promise=promise else callback(nil,{message=tostring(promise)}) end
    end
    return self
end
return A
