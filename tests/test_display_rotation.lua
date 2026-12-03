package.path="src/?.lua;"..package.path
local D=require("core.display")
local function near(a,b) assert(math.abs(a-b)<0.0001,tostring(a).." ~= "..tostring(b)) end
local base="/sys/class/drm/card0-DSI-1"
local function detect(w,h,pw,ph,dw,dh)
  local g={getDimensions=function() return w,h end}
  local win={getDesktopDimensions=function() return dw or w,dh or h end}
  local function read(p)
    if pw and p==base.."/status" then return "connected" end
    if pw and p==base.."/modes" then return pw.."x"..ph end
  end
  D.detect(g,win,nil,nil,read,function()return {base} end)
end
-- Actual RG52 Mini support report: native portrait, SDL landscape.
detect(1280,720,720,1280)
assert(D.rotated and D.native_w==720 and D.native_h==1280)
assert(D.physical_w==1280 and D.physical_h==720)
near(D.scale_x,1.5);near(D.scale_y,1.5);near(D.x,160);near(D.y,0)
local x,y=D.to_logical(640,360);near(x,320);near(y,240)
assert(D.to_logical(159,360)==nil)
-- Regular landscape and inverse orientation.
detect(1280,720,1280,720);assert(not D.rotated);near(D.scale_x,1.5);near(D.scale_y,1.5)
detect(720,1280,1280,720);assert(D.rotated);near(D.scale_x,1.125);near(D.scale_y,1.125)
-- Reduced surface; reciprocal aspect and desktop corroboration.
detect(640,360,720,1280);assert(D.rotated);near(D.scale_x,.75);near(D.scale_y,.75)
detect(640,480,720,1280,1280,720);assert(D.rotated);near(D.scale_x,.75);near(D.scale_y,1)
-- Full square layout: compensate a stretched SDL framebuffer without distortion.
detect(640,480,720,720);assert(not D.rotated and D.layout=="square" and D.logical_h==640);near(D.scale_x,1);near(D.scale_y,.75);near(D.y,0)
detect(720,720,720,720);near(D.scale_x,1.125);near(D.scale_y,1.125);near(D.x,0);near(D.y,0)
local sx,sy=D.to_logical(360,360);near(sx,320);near(sy,320)
assert(D.to_logical(719,719)~=nil)
-- Native R36S and no hardware probe.
detect(640,480,640,480);assert(not D.rotated and D.logical_h==480 and D.layout=="classic");near(D.scale_x,1);near(D.scale_y,1);assert(not D.needs_canvas())
detect(640,480);assert(not D.rotated and not D.needs_canvas())
-- Ambiguous opposing aspects are not treated as known rotation.
detect(640,480,480,800);assert(not D.rotated)
local M=require("core.manual_display")
local m=M.identify("AISLPC RG52 Mini");assert(m.name=="AISLPC RG52 Mini" and m.w==1280 and m.h==720)
print("PASS rotated panels, RG52 Mini, proportional viewport, input mapping, square compensation and 640x480 fallback")
