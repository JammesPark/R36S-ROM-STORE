-- Only stable catalog IDs, card slot and an opaque directory key survive a restart.
local json=require("lib.json")
local U=require("lib.util")
local L=require("lib.i18n").L
local M={}
local dir="exp711_pending"
local function valid(s) return type(s)=="string" and #s==32 and s:match("^%x+$") end
local function filename(key) return dir.."/"..key..".json" end

function M.save(e)
  if not valid(e.key_sd) then return false end
  if not love.filesystem.getInfo(dir,"directory") and not love.filesystem.createDirectory(dir) then return false end
  local name=filename(e.key_sd)
  local base=love.filesystem.getSaveDirectory().."/"
  local data=json.encode({id=e.pid,system=e.system,card=e.card,name=e.name,
    total=e.dl_total,done=e.done,date=e.date})
  return love.filesystem.write(name..".tmp",data) and os.rename(base..name..".tmp",base..name)
end

function M.create(e)
  local R=require("core.romstorage")
  e.system=e.opts.rom_system
  for _,slot in ipairs({"sd1","sd2"}) do
    local d=R.get(slot,e.system)
    if d.available and d.path==e.opts.dest_dir then e.card=slot;break end
  end
  if not e.card then return false end
  local f=io.open("/dev/urandom","rb")
  if not f then return false end
  local bytes=f:read(16);f:close()
  if not bytes or #bytes~=16 then return false end
  e.key_sd=bytes:gsub(".",function(c) return string.format("%02x",c:byte()) end)
  e.opts.transfer_key=e.key_sd
  return M.save(e)
end

function M.load(D)
  if not love.filesystem.getInfo or not love.filesystem.getDirectoryItems or not love.filesystem.getInfo(dir,"directory") then return end
  for _,file in ipairs(love.filesystem.getDirectoryItems(dir)) do
    local key=file:match("^(%x+)%.json$")
    if valid(key) then
      local ok,h=pcall(json.decode,love.filesystem.read(filename(key)) or "")
      if ok and type(h)=="table" and type(h.id)=="string" and type(h.system)=="string"
          and (h.card=="sd1" or h.card=="sd2") and type(h.name)=="string" then
        D.seq=D.seq+1
        table.insert(D.list,{key=D.seq,key_sd=key,pid=h.id,system=h.system,card=h.card,
          section="games",name=h.name,state="paused",done=tonumber(h.done) or 0,
          dl_total=tonumber(h.total),total=tonumber(h.total),phase="download",stages={},
          op=L("Download de ROM").." • "..h.card:upper(),date=h.date})
      end
    end
  end
end

function M.forget(e)
  if valid(e.key_sd) then love.filesystem.remove(filename(e.key_sd));e.key_sd=nil end
end

function M.resume(e)
  local p=require("core.catalog").by_id[e.pid]
  if e.state~="paused" or not valid(e.key_sd) or not p or p.section~="games" or p.category_id~=e.system then
    return false,L("Origem indisponível no catálogo atual.")
  end
  local d=require("core.romstorage").get(e.card,e.system)
  if not d.available then return false,L("Cartão indisponível") end
  e.opts={mode="rom",rom_system=e.system,dest_dir=d.path,transfer_key=e.key_sd}
  e.port,e.state,e.stages,e.reason=p,"waiting",{},nil
  e.started,e.dl_t0,e.dl_t1,e.cur_stage=nil,nil,nil,nil
  return true
end

function M.discard(e)
  if not valid(e.key_sd) or e.job then return false end
  local R=require("core.romstorage")
  local d=R.get(e.card,e.system)
  local base=d.available and R.tmp_dir(d.path,e.system)
  if not base then return false end
  local helper=require("config").FETCH_SH:gsub("fetch%.sh$","rom_transfer.py")
  return U.exec_ok("python3 "..U.shq(helper).." "..U.shq(base.."/exp711_"..e.key_sd).." discard >/dev/null")
end
return M
