-- Startup-only cleanup of known fetch sidecars; never installed files,
-- active jobs, valid caches, saves, backups or ROM/BIOS payloads.
local U=require("lib.util")
local M={}
local function safe_path(dir)
  if type(dir)~="string" or dir:sub(1,1)~="/" or dir=="/" or dir:find("%c") then return false end
  if dir:find("/%.%./") or dir:find("/%./") or dir:find("/%.$") or dir:find("/%.%.$") then return false end
  return true
end
-- Keep all checks in one shell, using builtins on the common empty path.
-- Only invoke find when a known regular sidecar actually exists.
local helper=[[
safe_dir() { [ -d "$1" ] && [ ! -L "$1" ]; }
live_pid() {
  [ -L "$1" ] && return 0
  [ -e "$1" ] || return 1
  # Never open a FIFO/device; an unreadable marker is conservatively active.
  [ -f "$1" ] && [ -r "$1" ] || return 0
  pid=$(head -c 32 "$1" 2>/dev/null) || return 0
  case "$pid" in ''|*[!0-9]*) return 0;; esac
  # Long/overflowing values are ambiguous, so keep their sidecars.
  [ "${#pid}" -le 7 ] || return 0
  [ "$pid" -gt 1 ] && [ "$pid" -lt 4194305 ] && kill -0 "$pid" 2>/dev/null
}
sweep() {
  safe_dir "$1" || return 0
  prefix="$1/$2"
  live_pid "$prefix.pid" && return 0
  live_pid "$prefix.pid.owner" && return 0
  set --
  for suffix in .tmp .rc .rc.tmp .pid .pid.owner .rc.cancel .rc.aria2; do
    p="$prefix$suffix"
    [ -f "$p" ] && [ ! -L "$p" ] && set -- "$@" "$p"
  done
  [ "$#" -gt 0 ] || return 0
  # Same exact names, age threshold and regular-file filter as before.
  find "$@" -maxdepth 0 -type f -mtime +2 -exec rm -f -- '{}' ';' 2>/dev/null || :
}
]]
function M.run(app_dir,save_dir)
  if not safe_path(app_dir) then return false end
  local app=U.shq(app_dir)
  local cmd=helper.."safe_dir "..app.." || exit 1\n"
    .."sweep "..app.." catalogo_proprio_download.zlib\n"
    .."sweep "..U.shq(app_dir.."/tmp").." theme_store_catalog.json\n"
  if safe_path(save_dir) then
    cmd=cmd.."if safe_dir "..U.shq(save_dir).."; then\n"
      .."sweep "..U.shq(save_dir.."/update_cache").." update_info.json\n"
      .."sweep "..U.shq(save_dir.."/update_cache").." update_head.bin\nfi\n"
  end
  return U.exec_ok(cmd.."exit 0")
end
return M
