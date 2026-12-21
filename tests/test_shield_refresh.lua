package.path="src/?.lua;"..package.path
local files,read_count={},0
local pending
local ch={clear=function()pending=nil end,pop=function()local v=pending;pending=nil;return v end}
love={filesystem={read=function(n)read_count=read_count+1;return files[n],nil end},
 thread={getChannel=function()return ch end,newThread=function()return {start=function()end,getError=function()end,isRunning=function()return true end}end}}
local U=require("core.shield_update")
assert(U.last()=="-")
assert(U.start(false))
pending={ok=true,failed=1};files["shield_refresh_at.txt"]=tostring(os.time())
U.update(true,true)
assert(U.state=="partial" and U.last()~="-")
assert(not U.start(false))
local before=read_count
U.last();U.last();U.update(true,true)
assert(read_count==before)
assert(U.start(true))
pending={ok=false,failed=2}
U.update(true,true)
assert(U.state=="failed" and U.last()~="-")
print("ROM Shield update cadence, local cache preservation and state OK")
