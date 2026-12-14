-- Run from the addon directory: luajit tests/test_item_statistics.lua
package.path='./?.lua;'..package.path
local Model=require('model')
local d=Model.defaults();Model.apply_price_update(d)
d.runs.mining.rewards={['black rock']=13,['unpriced sample']=13}
local groups,total,count=Model.rows(d,'mining')
assert(count==26 and #groups.vendor==1 and #groups.auction==1 and #groups.unpriced==1,'priced stack, Vendor remainder and unpriced row')
for _,rows in pairs(groups) do for _,row in ipairs(rows) do assert(row.item_share==50,'whole-item share includes unpriced items across split sections') end end
d.runs.mining.rewards={['aluminum ore']=6,['chunk of aluminum ore']=7,['unpriced sample']=13}
groups,total,count=Model.rows(d,'mining')
assert(count==26,'aliases keep original total quantity')
for _,rows in pairs(groups) do for _,row in ipairs(rows) do assert(row.item_share==50,'aliases pooled before percentages') end end
d.runs.mining.rewards={}
groups,total,count=Model.rows(d,'mining')
assert(count==0 and total==0,'empty run remains safe')
print('PASS: item shares, unpriced quantities, aliases, split stack/single rows and empty runs.')
