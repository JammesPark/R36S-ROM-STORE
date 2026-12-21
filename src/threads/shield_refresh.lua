require("love.filesystem")
local DB=require("core.shield_db")
local out=love.thread.getChannel("rom_shield_refresh")
local function refresh()
 local good,failed=0,0
 for _,feed in ipairs(DB.FEEDS) do
  -- Fixed HTTPS endpoints, no redirects, no local data or hashes transmitted.
  local p=io.popen("curl -q --proto '=https' --fail --silent --show-error --connect-timeout 5 --max-time 20 --max-filesize "..DB.MAX_BYTES.." -- '"..feed.url.."' 2>/dev/null; printf '\\n__RC:%s\\n' $?")
  local raw=(p and p:read(DB.MAX_BYTES+128)) or ""
  if p then p:close() end
  local body=raw:match("^(.*)\n__RC:0\n$")
  local set,count=DB.parse(body)
  -- Keep the last valid cache if the upstream is empty, unreachable or malformed.
  if set and count>0 and count<=math.floor(DB.MAX/2)-16 then
   local rows={}
   for h in pairs(set) do rows[#rows+1]=h end
   table.sort(rows)
   local temp=feed.file..".tmp"
   local root=love.filesystem.getSaveDirectory().."/"
   local ok=love.filesystem.write(temp,table.concat(rows,"\n").."\n")
   if ok and os.rename(root..temp,root..feed.file) then good=good+1
   else love.filesystem.remove(temp);failed=failed+1 end
  else failed=failed+1 end
 end
 if good>0 then love.filesystem.write("shield_refresh_at.txt",tostring(os.time())) end
 return good,failed
end
local ok,good,failed=pcall(refresh)
out:push({ok=ok and good>0,good=ok and good or 0,failed=ok and failed or 2})
