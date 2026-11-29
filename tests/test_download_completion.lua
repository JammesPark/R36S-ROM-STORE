package.path = "src/?.lua;src/?/init.lua;" .. package.path
package.loaded["lib.i18n"]={L=function(s)return s end,tr=function(s)return s end}
package.loaded["config"]={}
package.loaded["lib.util"]={log=function()end,safe_utf8=function(s)return s end}
for _,m in ipairs({"core.manifest","core.portstorage","core.romstorage"}) do package.loaded[m]={} end
local I=require("core.installer")
local q={}
local function job(running)
  return {phase="download",done=100,total=100,opts={mode="rom"},
    thread={getError=function()end,isRunning=function()return running end},
    out_ch={pop=function()return table.remove(q,1)end,getCount=function()return #q end}}
end
I.job=job(false);I.update();assert(not I.job.finished);I.update();assert(I.job.finished and I.job.result=="error")
I.job=job(false);q={{t="phase",phase="verify"},{t="done",entries={"game.zip"}}};I.update()
assert(I.job.finished and I.job.result=="done" and I.job.total==nil)
I.job=job(true);I.update();I.update();assert(not I.job.finished)
print("download completion ok")
