-- Reproduce the post-OTA action without allowing a single new module load.
package.path="src/?.lua;src/?/init.lua;"..package.path
local function id(s)return s end
local wrote,quit,toast=false,false,false
package.loaded["lib.i18n"]={L=id}
package.loaded["lib.util"]={shq=function(s)return "'"..s.."'" end,write_file=function(path,data)
  assert(path=="/tmp/romstore-restart-test/conf/.restart_app")
  assert(data=="1\n");wrote=true;return true
end}
package.loaded["config"]={APP_DIR="/tmp/romstore-restart-test",VERSION="test"}
for _,m in ipairs({"core.updater.formats","core.updater.backup","core.updater.history","core.updater.folder","ui.theme","ui.gfx"}) do package.loaded[m]={} end
App={quit=function(force) assert(force==true);quit=true end,toast=function() toast=true end,push=function() error("unexpected screen load") end}
local M=require("core.updater.manager")
local S=require("ui.screens.upd_pkg")
local screen=setmetatable({state="done",left=false},{__index=S})
M.job={result={changes={"fixture"}}}
M.restart_needed=M.job.result
local old_require,old_execute=require,os.execute
require=function(name) error("module loaded after OTA: "..name) end
os.execute=function(cmd) assert(cmd:find("mkdir %-p"));return 0 end
screen:action("y")
assert(not wrote and not quit)
screen:action("a")
assert(wrote and quit and not toast)
wrote,quit=false,false
screen:action("b")
assert(wrote and quit)
require,os.execute=old_require,old_execute
print("PASS OTA restart from resident module without any archive reads")
