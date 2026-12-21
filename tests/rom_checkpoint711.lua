-- Run under LuaJIT or texlua from the project root.
package.path="src/?.lua;"..package.path
local root=os.tmpname()
os.remove(root)
local function ok(r) return r==true or r==0 end
assert(ok(os.execute("mkdir -p "..root.."/exp711_pending")))
local file
love={filesystem={
  getSaveDirectory=function() return root end,
  createDirectory=function() return true end,
  getInfo=function() return {} end,
  getDirectoryItems=function() return file and {file} or {} end,
  write=function(p,s)
    file=p:match("/(.*)%.tmp$") or file
    assert(not s:find("https://",1,true) and not s:find("/roms",1,true))
    local f=assert(io.open(root.."/"..p,"wb"));f:write(s);return f:close()
  end,
  read=function(p)
    local f=io.open(root.."/"..p,"rb");if not f then return nil end
    local s=f:read("*a");f:close();return s
  end,
  remove=function(p) return os.remove(root.."/"..p) end
},timer={getTime=function()return 1 end}}
package.loaded["lib.i18n"]={L=function(s)return s end}
package.loaded["lib.util"]={}
package.loaded["core.installer"]={}
package.loaded["core.shield_history"]={is_block=function()return false end}
local p={name="Fixture",id="game1",category_id="psp",section="games",size=12345,download_url="https://example.invalid/secret"}
package.loaded["core.catalog"]={by_id={game1=p},catalog_source=function()return "r36s_own" end}
package.loaded["core.romstorage"]={get=function(card) return {available=true,path=card=="sd2" and "/roms2/psp" or "/roms/psp"} end}
local D=require("core.downloads")
assert(D.enqueue(p,{mode="rom",dest_dir="/roms2/psp",rom_system="psp"}))
local e=D.list[1]
local key=e.key_sd
assert(#key==32 and e.card=="sd2")
D.on_finished({download_entry=e,result="paused",done=345,phase="download",opts=e.opts})
assert(D.pending("game1") and D.history_count()==0)
D.clear_history()
assert(#D.list==1)
package.loaded["core.downloads"]=nil
D=require("core.downloads")
D.load()
e=assert(D.list[1])
assert(e.state=="paused" and e.done==345 and e.key_sd==key)
p.category_id="nes"
assert(not D.resume(e))
p.category_id="psp"
assert(D.resume(e))
assert(e.opts.transfer_key==key and e.opts.dest_dir=="/roms2/psp")
require("core.rom_checkpoint").forget(e)
os.remove(root.."/downloads.json")
assert(ok(os.execute("rmdir "..root.."/exp711_pending "..root)))
print("PASS ROM checkpoint: restart, SD2, changed system, no credentials, history cleanup")
