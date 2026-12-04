package.path="src/?.lua;"..package.path
local channels,files={},{}
local function channel(name)
  if channels[name] then return channels[name] end
  local q={}
  local c={push=function(_,x)q[#q+1]=x end,pop=function()return table.remove(q,1)end,clear=function()q={}end}
  channels[name]=c;return c
end
local images=0
love={timer={getTime=function()return 0 end},filesystem={createDirectory=function()end,getSaveDirectory=function()return "/save"end,getInfo=function(p)return files[p] and {type="file"}end,remove=function(p)files[p]=nil end},
  thread={getChannel=channel,newThread=function()return {start=function()end,getError=function()end}end},
  graphics={newImage=function(data) assert(type(data)=="table");images=images+1;return {setFilter=function()end,release=function()end,getDimensions=function()return 100,100 end} end}}
package.loaded.config={APP_DIR="/app",COVER_CACHE_MAX=14}
package.loaded["lib.util"]={log=function()end}
local req,res=channel("rom_cover_decode_req"),channel("rom_cover_decode_res")
local calls={}
package.loaded["core.fetcher"]={get=function(_,_,out,cb)calls[#calls+1]={out=out,cb=cb}end,drop_covers=function()end}
local C=require("core.covers");C.init()
local p={slug="a",cover="https://example.com/a.jpg"}
assert(not C.get(p));local f=calls[1].out:gsub("^/save/","");files[f]=true;calls[1].cb(true)
C.begin_frame({fps=30,covers=12,mb=12,decode=1})
assert(not C.get(p) and C.is_loading(p));local job=assert(req:pop());assert(job.path==f and job.limit==384)
C.get(p);assert(not req:pop())
local released=false;res:push({image={release=function()released=true end}})
C.begin_frame({fps=30,covers=12,mb=12,decode=1})
assert(C.get(p) and released and images==1 and #calls==1)
print("async cover dispatch, deduplication, upload and release: OK")
