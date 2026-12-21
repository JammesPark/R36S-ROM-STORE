package.path="src/?.lua;"..package.path
local stored
love={filesystem={read=function()return stored end,write=function(_,s)stored=s;return true end}}
package.loaded["lib.i18n"]={L=function(s)return s end}
local H=require("core.shield_history")
local j={}
H.event(j,{state="scanning",files=0,bytes=123,ms=12})
H.event(j,{state="clear",files=2,bytes=456,ms=45})
H.finish(j,"Game","rom","done")
H.finish(j,"Game","rom","done")
assert(H.load().scans==1 and H.load().files==2 and H.load().rows[1].state=="clear")
H.finish({},"Unscanned","rom","done")
assert(H.load().scans==1)
H.finish({},"Test","rom","error","shield_blocked")
assert(H.load().blocked==1 and H.load().threats==1 and H.load().rows[1].state=="blocked")
local k={};H.event(k,{state="scanning",files=1,bytes=4,ms=2})
H.finish(k,"Cancelled","rom","cancelled")
assert(H.load().rows[1].state=="incomplete")
H.data=nil;assert(H.load().scans==3 and H.load().files==3)
print("ROM Shield history: explicit events, blocked, cancelled, persistence OK")
