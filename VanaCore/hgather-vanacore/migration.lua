local M={}
function M.read(path)
    local file,why=io.open(path,'rb')
    if not file then return nil,why end
    local text=file:read('*a');file:close()
    local chunk,parse_error=loadstring(text,'@'..path)
    if not chunk then return nil,parse_error end
    -- Legacy saved settings are a data table. They get no game, file, or OS API.
    local env={T=function(t) return t end,require=function(name) if name=='common' then return {} end;error('Unexpected legacy require') end}
    setfenv(chunk,env)
    local ok,data=pcall(chunk)
    if not ok or type(data)~='table' then return nil,'Invalid legacy settings data' end
    return data
end
return M
