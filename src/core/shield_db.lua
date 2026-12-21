-- SHA-256 indicators only; never retrieve executable samples.
-- OffSeq Cybersecurity, Mirage Threat Radar, CC BY 4.0.
local M={VERSION="2",MAX=20000,MAX_BYTES=1300000,MAX_QUARANTINE=8*1024*1024,SLOTS=4}
local seed=[[
a6296a79f44e21b76604d2d2bbf795d2cf380f70e39d45fbf166707ff3b4a6a4
eaf9adb4bb80316a3aafceabc0f2ed2aed7c76cf134b9b7c66226fc4f003aa97
ed968e840d10d2d313a870bc131a4e2c311d7ad09bdf32b3418147221f51a6e2
e4e6d77040f6a91d42292fe7b8fbf9e6ca5722c940097e21a345d03b522af43d
fb47468a2cd3953c7131431991afcc6a2703f14640520102eea0a685a7e8d6de
f0aa83bbbd2c75e2f71ec16029ee5fcfad59f3a8efa30a500b815f0f6c18d987
d1cac82f44b54b0fd244a9e4122811e9ae108a197c7a65a20fd2e7552683e68e
e1e275cf672d481750730a3b46b1d1683ae030573533d3feed87f4e63196a9ac
]]
M.FEEDS={
 {file="shield_offseq.sha256",url="https://feeds.offseq.com/mirage-feed/latest/hashes-sha256-30d.txt"},
 {file="shield_honeylabs.sha256",url="https://honeylabs.net/feed/malware-samples.txt"},
}
function M.parse(raw)
 if type(raw)~="string" or #raw>M.MAX_BYTES then return nil end
 local set,n={},0
 for line in raw:gmatch("[^\r\n]+") do
  line=line:match("^%s*(.-)%s*$")
  if line~="" and line:sub(1,1)~="#" then
   if #line~=64 or not line:match("^%x+$") then return nil end
   line=line:lower()
   if not set[line] then n=n+1;set[line]=true end
   if n>M.MAX then return nil end
  end
 end
 return set,n
end
local function read_cache(name)
 if not (love and love.filesystem and love.filesystem.getInfo) then return nil end
 local info=love.filesystem.getInfo(name,"file")
 if not info or (info.size or 0)>M.MAX_BYTES then return nil end
 local ok,raw=pcall(love.filesystem.read,name)
 if ok then return raw end
end
function M.load()
 local set,n=M.parse(seed)
 for _,feed in ipairs(M.FEEDS) do
  local extra,count=M.parse(read_cache(feed.file))
  if extra and n+count<=M.MAX then
   for hash in pairs(extra) do if not set[hash] then set[hash]=true;n=n+1 end end
  end
 end
 return set,n
end
function M.snapshot()
 local set,n=M.load()
 local rows={}
 for h in pairs(set) do rows[#rows+1]=h end
 table.sort(rows)
 return table.concat(rows,"\n").."\n",n
end
function M.quarantine_count()
 if not (love and love.filesystem) then return 0 end
 local n=0
 for i=1,M.SLOTS do if love.filesystem.getInfo("shield_quarantine/slot"..i..".blocked") then n=n+1 end end
 return n
end
-- Evidence container: hexadecimal only, no executable header, no restore.
-- Never move or delete a user-owned original; callers clean their own staging.
function M.quarantine(path)
 if not (love and love.filesystem and love.data) then return nil end
 local f=io.open(path,"rb")
 if not f then return nil end
 local size=f:seek("end")
 if not size or size<=0 or size>M.MAX_QUARANTINE or not f:seek("set",0) then f:close();return nil end
 local dir="shield_quarantine"
 if not love.filesystem.createDirectory(dir) then f:close();return nil end
 local name
 for i=1,M.SLOTS do
  local p=dir.."/slot"..i..".blocked"
  if not love.filesystem.getInfo(p) then name=p;break end
 end
 if not name then f:close();return nil end
 local out=love.filesystem.newFile(name)
 if not out:open("w") then f:close();return nil end
 local ok=out:write("ROM-SHIELD-HEX-1\n")
 local done=0
 while ok and done<size do
  local block=f:read(math.min(65536,size-done))
  if not block or #block==0 then ok=false;break end
  ok=out:write(love.data.encode("string","hex",block))
  done=done+#block
 end
 f:close();out:close()
 if not ok or done~=size then love.filesystem.remove(name);return nil end
 return name:match("([^/]+)$")
end
function M.clear_quarantine()
 for i=1,M.SLOTS do love.filesystem.remove("shield_quarantine/slot"..i..".blocked") end
 return M.quarantine_count()==0
end
return M
