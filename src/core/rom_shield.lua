-- ROM Shield: lightweight offline signature gate, not a full antivirus.
local M = { MAX_EXPANDED = 64 * 1024^3, MAX_MEMBER = 16 * 1024^3 }
local SIGNATURE = "EICAR-STANDARD-ANTIVIRUS-" .. "TEST-FILE"
local CHUNK = 1024*1024
M.VERSION = "2 (EICAR + SHA-256)"
local DB=require("core.shield_db")
local function shq(s) return "'"..s:gsub("'","'\\''").."'" end
function M.scan_file(path, cancelled, progress, hashes)
  hashes=hashes or DB.load()
  local f = io.open(path,"rb")
  if not f then return false,"shield_scan" end
  local size = f:seek("end")
  if not size or not f:seek("set",0) then f:close();return false,"shield_scan" end
  if size > M.MAX_MEMBER then f:close();return false,"shield_limit" end
  local tail,done="",0
  while done<size do
    if cancelled and cancelled() then f:close();return false,"cancelled" end
    local block=f:read(math.min(CHUNK,size-done))
    if not block or #block==0 then f:close();return false,"shield_scan" end
    local data=tail..block
    if data:find(SIGNATURE,1,true) then f:close();return false,"shield_blocked" end
    tail=data:sub(-(#SIGNATURE-1))
    done=done+#block
    if progress and done%(8*CHUNK)==0 then progress(done) end
  end
  f:close()
  if cancelled and cancelled() then return false,"cancelled" end
  local h=io.popen("sha256sum -- "..shq(path).." 2>/dev/null")
  local line=h and h:read("*l") or ""
  if h then h:close() end
  local digest=line and line:match("^(%x+)")
  if not digest or #digest~=64 then
    -- LÖVE fallback only for small firmware files; never allocate a large BIOS.
    if size>4*CHUNK or not (love and love.data) then return false,"shield_scan" end
    local small=io.open(path,"rb");if not small then return false,"shield_scan" end
    local data=small:read(size);small:close()
    if not data or #data~=size then return false,"shield_scan" end
    digest=love.data.encode("string","hex",love.data.hash("sha256",data))
  end
  if cancelled and cancelled() then return false,"cancelled" end
  if hashes[digest:lower()] then return false,"shield_blocked",done,"SHA-256 IOC match: "..digest:lower() end
  return true,nil,done
end
function M.self_test()
  local marker="EICAR-STANDARD-ANTIVIRUS-".."TEST-FILE"
  return not ("normal bytes"):find(SIGNATURE,1,true) and (("prefix "..marker):find(SIGNATURE,1,true)~=nil)
end
return M
