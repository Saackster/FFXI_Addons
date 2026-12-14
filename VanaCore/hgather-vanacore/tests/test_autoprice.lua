local root='./'
package.path=root..'?.lua;'..package.path
local Model=require('model');local Auto=require('autoprice')
local now,wall,owner=0,1800000000,'Tester:1'
local data=Model.defaults();Model.apply_price_update(data)
local sent,saves={},0
local item={id=9999,name='Test Rock',log_name='test rock',stack=12,base_sell=202}
local service={clock=function() return now end,wall=function() return wall+now end,
    identity=function() return owner end,find=function(name) return 9999 end,item=function() return item end,
    save=function() saves=saves+1 end,log=function() end,
    get=function(url,options,cb)
        local r={url=url,options=options,callback=cb};sent[#sent+1]=r
        return {cancel=function() r.cancelled=true end}
    end}
local fetch=Auto.new(function() return data end,service)
local hunter=Model.new(function() return data end,{clock=service.clock,save=service.save,unpriced=function(name) fetch:enqueue(name) end})
local function answer(history,status,headers)
    sent[#sent].callback({status=status or 200,headers=headers or {},json=function() return {history=history} end})
end
data.ui.tab='hunting';data.ui.minimized=true
hunter:text({message='Tester obtains a test rock.'},'Tester')
fetch:tick();assert(#sent==1 and sent[1].url:find('stack=0',1,true),'unpriced acquisition starts single request')
assert(sent[1].options.max_time==25 and sent[1].options.follow==false,'bounded public GET')
fetch:tick();assert(#sent==1,'only one request in flight')
answer({{sale=100,sell_date=4,stack=0},{sale=100,sell_date=2,stack=0}})
now=4.9;fetch:tick();assert(#sent==1,'five-second spacing')
now=5;fetch:tick();assert(#sent==2 and sent[2].url:find('stack=1',1,true),'stack request after cooldown')
answer({{sale=18000,sell_date=1,stack=1}})
assert(Model.price(data,'test rock')==202 and data.ui.minimized,'Vendor beats singles without changing minimized state')
data.runs.hunting.rewards['test rock']=13
local groups,total=Model.rows(data,'hunting')
assert(total==18202 and #groups.vendor==1 and #groups.auction==1,'fetched stack plus leftover immediately revalues run')
local cached=data.fetched_prices['9999'];assert(cached.stack_price==18000 and cached.single_sales==2,'cache retains prices and available-sale counts')
now=20;fetch:tick();fetch:enqueue('test rock');fetch:tick();assert(#sent==2,'cached repeated drops do not refetch')
local persisted=Auto.new(function() return data end,service);persisted:tick();assert(#sent==2,'persisted cache survives worker recreation')
local avg,n=Auto.average({{sale=900,sell_date=1,stack=0},{sale=10,sell_date=7,stack=0},{sale=20,sell_date=6,stack=0},{sale=30,sell_date=5,stack=0},{sale=40,sell_date=4,stack=0},{sale=50,sell_date=3,stack=0},{sale=9999,sell_date=8,stack=1}},0)
assert(avg==30 and n==5,'latest five sorted sales of correct type')
local sp,sb,tp,tb=Auto.prices(20,100,3600,12)
assert(sp==20 and tp==240 and sb=='vendor' and tb=='vendor','both market rates below 500 force Vendor')
sp,sb,tp,tb=Auto.prices(202,100,18000,12)
assert(sp==202 and tp==18000 and tb=='auction','high stack rate bypasses low-single rule')
assert(Auto.retry_after('120',wall)==120,'numeric Retry-After')
assert(math.abs(Auto.retry_after(os.date('!%a, %d %b %Y %H:%M:%S GMT',wall+120),wall)-120)<1,'HTTP-date Retry-After')
-- New character: stale callback must not write into the next character's store.
owner='Other:2';data=Model.defaults();fetch:tick();fetch:enqueue('test rock');now=30;fetch:tick()
local previous=sent[#sent]
owner='Third:3';data=Model.defaults();fetch:tick()
previous.callback({status=200,json=function() return {history={}} end})
assert(not data.fetched_prices['9999'],'stale callback cannot cross characters')
-- Rate limit persists failure timing and stops the entire queue.
data.runs.hunting.rewards['test rock']=1
fetch:enqueue('test rock');now=40;fetch:tick();answer({},429,{['retry-after']='120'})
local before=#sent;now=100;fetch:tick();assert(#sent==before and data.auto_price_failures['9999'].retry_at==wall+160,'429 delays queue and persists retry time')
local reloaded=Auto.new(function() return data end,service)
reloaded:tick();assert(#sent==before,'reload preserves global rate-limit backoff')
-- Disabling cancels an in-flight request and fences its callback.
now=161;fetch:tick();assert(#sent==before+1,'retry resumes after backoff')
local cancelled=sent[#sent];data.auto_fetch=false;fetch:tick()
assert(cancelled.cancelled,'disable cancels in-flight request')
cancelled.callback({status=200,json=function() return {history={}} end})
assert(not data.fetched_prices['9999'],'disabled stale response cannot apply')
-- Confirmed empty histories use Vendor; malformed responses remain unpriced.
data=Model.defaults();owner='Fourth:4';item.stack=1;now=300;fetch:tick();fetch:enqueue('test rock');fetch:tick();answer({})
assert(Model.price(data,'test rock')==202,'no sale history uses known Vendor value')
data=Model.defaults();owner='Fifth:5';now=310;fetch:tick();fetch:enqueue('test rock');fetch:tick()
sent[#sent].callback({status=200,json=function() error('invalid JSON') end})
assert(Model.price(data,'test rock')==nil and data.auto_price_failures['9999'],'failed response never becomes a zero price')
-- When native Vendor metadata is missing, the optional third GET reads the item page.
data=Model.defaults();owner='Sixth:6';item.base_sell=nil;now=400;fetch:tick();fetch:enqueue('test rock');fetch:tick();answer({})
now=405;fetch:tick();assert(sent[#sent].url=='https://catseyexi.com/item/9999','Vendor fallback uses public item page')
sent[#sent].callback({status=200,body='<p>Vendor</p><p class="font">1,234<!-- -->g</p>'})
assert(Model.price(data,'test rock')==1234,'Vendor page parsed and applied')
print('PASS: acquisition, async queue, spacing, cache, latest five, Vendor/stack rules, immediate valuation, character isolation, retry headers, cancellation and failures.')
