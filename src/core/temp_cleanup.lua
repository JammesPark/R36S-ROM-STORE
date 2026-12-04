-- Startup-only cleanup of known fetch sidecars; never installed files,
-- active jobs, valid caches, saves, backups or ROM/BIOS payloads.
local U=require("lib.util")
local M={}
local suffixes={".tmp",".rc",".rc.tmp",".pid",".pid.owner",".rc.cancel",".rc.aria2"}
local function safe_dir(dir)
  if type(dir)~="string" or dir:sub(1,1)~="/" or dir=="/" or dir:find("%c") then return false end
  if dir:find("/%.%./") or dir:find("/%./") or dir:find("/%.$") or dir:find("/%.%.$") then return false end
  return U.exec_ok("test -d "..U.shq(dir).." && test ! -L "..U.shq(dir))
end
local function live_pid(p)
  if U.exec_ok("test -L "..U.shq(p)) then return true end
  local f=io.open(p,"r")
  if not f then return false end
  local n=tonumber((f:read(32) or ""):match("^%s*(%d+)%s*$"))
  f:close()
  return n and n>1 and n<4194305 and U.exec_ok("kill -0 "..math.floor(n).." 2>/dev/null")
end
local function sweep(dir,base)
  if not safe_dir(dir) then return end
  local prefix=dir.."/"..base
  if live_pid(prefix..".pid") or live_pid(prefix..".pid.owner") then return end
  -- One find invocation per group, retaining exact filenames, age and file
  -- type filters; no recursive traversal or globs on user paths.
  local paths={}
  for _,suffix in ipairs(suffixes) do paths[#paths+1]=U.shq(prefix..suffix) end
  os.execute("find "..table.concat(paths," ").." -maxdepth 0 -type f -mtime +2 -exec rm -f -- '{}' ';' 2>/dev/null")
end
function M.run(app_dir,save_dir)
  if not safe_dir(app_dir) then return false end
  sweep(app_dir,"catalogo_proprio_download.zlib")
  sweep(app_dir.."/tmp","theme_store_catalog.json")
  if safe_dir(save_dir) then
    sweep(save_dir.."/update_cache","update_info.json")
    sweep(save_dir.."/update_cache","update_head.bin")
  end
  return true
end
return M
