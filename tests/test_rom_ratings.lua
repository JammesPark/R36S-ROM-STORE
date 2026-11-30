package.path="src/?.lua;src/?/init.lua;"..package.path
local db={}
local fail_write=false
love={filesystem={
 read=function(k)return db[k] end,
 write=function(k,v)if fail_write then return false end;db[k]=v;return true end,
 getSaveDirectory=function()return "/tmp/r36s-test-ratings-no-real-files" end},graphics={}}
local rename=os.rename;os.rename=function()return false end
local source="r36s_own"
package.loaded["core.catalog"]={catalog_source=function()return source end}
local R=require("core.ratings")
local json=require("lib.json")
local p={id="psp-gran-turismo"}
db["ratings.json"]=json.encode({r36sbr={[p.id]="down"},lira={[p.id]="up"}})
assert(R.get(p)==nil and R.counts(p).up==0)
assert(R.get(p,"r36sbr")=="down" and R.get(p,"lira")=="up")
assert(R.set(p,"up"))
assert(R.get(p)=="up" and R.counts(p).up==1)
R.load();assert(R.get(p)=="up")
assert(R.set(p,"down"));assert(R.get(p)=="down")
fail_write=true;assert(not R.set(p,"up"));assert(R.get(p)=="down");fail_write=false
assert(R.set(p,nil));assert(R.get(p)==nil)
assert(not R.set(p,"up","unknown"));assert(R.get(p,"unknown")==nil)
source="unknown";assert(R.get(p)==nil and not R.set(p,"up"));source="r36s_own"
assert(R.get(nil)==nil and not R.set({}, "up"))
db["ratings.json"]="invalid json";R.load();assert(R.get(p)==nil)
db["ratings.json"]=json.encode({r36s_own="invalid"});R.load();assert(R.get(p)==nil)
package.loaded["lib.i18n"]={L=function(s)return s end}
package.loaded["ui.theme"]={}
package.loaded["ui.gfx"]={}
App={toast=function()end,pop=function()end}
local S=require("ui.screens.rating")
S:enter({port=p});assert(S.sel==1)
S:action("x");assert(R.get(p)==nil,"X must not create a vote")
S:action("a");assert(R.get(p)=="up")
S:action("right");S:action("x");assert(R.get(p)==nil,"X must remove regardless of selection")
S:action("a");assert(R.get(p)=="down")
S:enter({port=p});assert(S.sel==2)
S:enter(nil);S:action("a");assert(R.get(p)=="down")
R.load();assert(R.get(p)=="down")
os.rename=rename
print("ROM ratings: own catalog, legacy isolation, persistence, invalid data, UI X/A regression OK")
