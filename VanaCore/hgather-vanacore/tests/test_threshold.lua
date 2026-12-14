-- Run from the addon directory: luajit tests/test_threshold.lua
package.path='./?.lua;'..package.path
local Model=require('model');local Auto=require('autoprice')
local d=Model.defaults();Model.apply_price_update(d)
assert(Model.threshold(d)==500,'default cutoff')
d.runs.digging.rewards={['bag of herb seeds']=13}
local _,value=Model.rows(d,'digging');assert(value==910,'default cutoff uses bundled Vendor data')
d.vendor_threshold=0
_,value=Model.rows(d,'digging');assert(value==1380,'disabling cutoff recalculates existing complete stack and leftover')
assert(Model.price(d,'bag of herb seeds')==180,'bundled single uses current threshold')
Model.set_price(d,'bag of herb seeds',70,false)
Model.set_price(d,'bag of herb seeds',840,true)
_,value=Model.rows(d,'digging');assert(value==910,'explicit manual prices equal to defaults still override recalculation')
d.vendor_threshold=10000;assert(Model.price(d,'pebble')==1,'one-gil override remains intact')
local sp,sb,tp,tb=Auto.prices(100,300,4800,12,200)
assert(sp==300 and tp==4800 and sb=='auction' and tb=='auction','automatic fetch uses configured cutoff')
local cached={price=100,basis='vendor',stack_price=1200,stack_basis='vendor',stack_size=12,stack_method='last5',vendor=100,single_average=300,stack_average=4800,names={'cached test'}}
d.fetched_prices['9998']=cached;d.fetched_names['cached test']=9998;d.prices['cached test']=100;d.stack_prices['cached test']=1200
d.runs.fishing.rewards={['cached test']=13};d.vendor_threshold=500
_,value=Model.rows(d,'fishing');assert(value==1300,'cached Vendor selection')
d.vendor_threshold=200
_,value=Model.rows(d,'fishing');assert(value==5100,'cached item immediately revalues without fetching again')
sp,sb=Model.market_prices(10,500,1200,12,500)
assert(sp==500 and sb=='auction','cutoff is strictly less than threshold')
assert(d.runs.digging.rewards['bag of herb seeds']==13 and d.runs.fishing.rewards['cached test']==13,'run quantities unchanged')
print('PASS: default/custom/disabled cutoff, bundled and cached prices, stacks and leftovers, manual overrides, strict boundary and preserved quantities.')
