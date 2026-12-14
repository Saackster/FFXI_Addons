-- Read-only fishing-result decoder. Offsets include the four-byte packet header.
-- CatsEyeXI: s2c/0x027_talknumwork2, 0x036_talknum, 0x043_talknumname.
local M = {}
local function uint(data, offset, size)
    if type(data) ~= 'string' or #data < offset + size then return nil end
    local value = 0
    for i = 0, size - 1 do value = value + data:byte(offset + i + 1) * 256 ^ i end
    return value
end
local failures = {
    [0x04]=true, [0x06]=true, [0x07]=true, [0x09]=true,
    [0x11]=true, [0x12]=true, [0x13]=true, [0x14]=true,
    [0x24]=true, [0x25]=true, [0x3C]=true,
}
function M.decode(id, data, self_id, message_base)
    if not message_base or not self_id or self_id == 0 then return nil end
    if id ~= 0x027 and id ~= 0x036 and id ~= 0x043 then return nil end
    if uint(data, 4, 4) ~= self_id then return nil end
    local message = uint(data, 10, 2)
    if not message then return nil end
    local offset = message % 0x8000 - message_base
    if id == 0x027 and (offset == 0x27 or offset == 0x0E or offset == 0x0A) then
        local item, count = uint(data, 16, 4), uint(data, 20, 4)
        if not item or item < 1 or item > 65535 or not count or count < 1 or count > 255 then return nil end
        return {kind=offset == 0x0A and 'full' or 'catch', item_id=item, count=count}
    elseif id == 0x036 and failures[offset] then
        return {kind='failure'}
    elseif id == 0x043 and offset == 0x05 then
        return {kind='monster'}
    elseif id == 0x043 and offset == 0x40 then
        return {kind='chest'}
    end
end
function M.new()
    local seen = {}
    return function(id, data, self_id, message_base, now)
        local result = M.decode(id, data, self_id, message_base)
        if not result then return nil end
        -- Same server sequence and contents is a duplicate; identical fish from
        -- a later packet sequence remains a distinct catch.
        local key = tostring(id) .. ':' .. data
        for k, time in pairs(seen) do if now - time > 5 then seen[k] = nil end end
        if seen[key] then return nil end
        seen[key] = now
        return result
    end
end
return M
