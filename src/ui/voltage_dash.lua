-- Voltage home: approved 2-column 11-entry menu, live featured ROM and counters.
local L=require("lib.i18n").L
local I18N=require("lib.i18n")
local T=require("ui.theme")
local G=require("ui.gfx")
local U=require("lib.util")
local C=require("config")
local Catalog=require("core.catalog")
local Covers=require("core.covers")
local V=require("ui.voltage")
local D={}
local function items(self)
  if not self.voltage_items or self.voltage_lang~=I18N.lang then
    self.voltage_items=require("ui.menu_entries").items()
    self.voltage_lang=I18N.lang
  end
  self.voltage_sel=math.max(1,math.min(#self.voltage_items,self.voltage_sel or 1))
  return self.voltage_items
end
function D.update(S,self,dt)
  if self.dash_dirty then self.voltage_items=nil;self.dash_dirty=false end
end
local function featured(self) return self.featured and self.featured[self.feat_i or 1] end
local function format_num(n)
  return tostring(n or 0):reverse():gsub("(%d%d%d)","%1."):reverse():gsub("^%.","")
end
function D.geometry(w,h)
  local margin,gap=15,15
  local x,y=margin,63
  local totalw=w-margin*2
  local height=h-y-49
  local hero=math.floor(totalw*.415)
  local right=x+hero+gap
  local rw=w-margin-right
  local tilegap=5
  local th=math.floor((height-30-5*tilegap)/6)
  return {x=x,y=y,hero=hero,h=height,rx=right,rw=rw,tw=math.floor((rw-tilegap)/2),th=th,gap=tilegap}
end
function D.draw(S,self)
  local list=items(self)
  local q=D.geometry(T.W,T.H)
  local x,y,w,h=q.x,q.y,q.hero,q.h
  local ink,acid=T.c.bg0,T.c.accent
  G.rect(0,0,T.W,49,T.c.bg0,0)
  G.rect(0,48,T.W,1,T.c.line)
  V.brand(G,16,9,30)
  G.rect(126,11,1,24,T.c.line)
  G.text_fit(T.f.bodyb,"VOLTAGE",138,15,100,acid,true)
  local clock=require("core.clock").time()
  local cf=T.base_font(T.f.bodyb)
  local cx=T.W-14-cf:getWidth(clock)
  G.text(cf,clock,cx,15,T.c.text)
  local _,wc,off=S.wifi_state()
  S.wifi_icon(cx-104,16,wc,off)
  S.draw_battery(self,15,cx-10)
  S.draw_update_notice(self,cx-115,240,15)
  -- Left acid panel; use real catalog cover, not concept artwork.
  G.color(acid);love.graphics.polygon("fill",x,y,x+w,y,x+w,y+h-25,x+w-30,y+h,x,y+h)
  local big=T.text_font("h1",math.min(43,math.floor(w/6)))
  G.text_fit(big,"VOLTAGE",x+13,y+13,w-26,ink,true)
  G.text(T.f.bodyb,"E D I T I O N",x+15,y+53,ink)
  local p=featured(self)
  local cy=y+79
  local ch=math.max(80,h-159)
  G.rect(x+13,cy,w-26,ch,ink,0)
  if p then
    G.cover(Covers.get(p),p,x+13,cy,w-26,ch,Covers.is_loading(p),App.t,{borderless=true})
    G.rect(x+13,cy,w-26,23,ink,0,.88)
    G.text_fit(T.f.small,L("Em destaque"),x+20,cy+4,w-40,acid)
    G.rect(x+13,cy+ch-24,w-26,24,ink,0,.9)
    G.text_fit(T.f.bodyb,p.name,x+20,cy+ch-21,w-40,T.c.text)
  else
    V.icon("library",x+w/2-24,cy+ch/2-24,acid,2)
  end
  if self.voltage_hero then G.frame(x+10,cy-3,w-20,ch+6,ink,0,3) end
  local roms,systems=Catalog.totals()
  local yy=y+h-70
  G.rect(x+14,yy,w-28,2,ink,0)
  G.text_fit(T.f.h1,format_num(roms),x+15,yy+6,w*.61-20,ink)
  G.text(T.f.small,"ROMs",x+16,yy+34,ink)
  local sx=x+math.floor(w*.64)
  G.text_fit(T.f.h1,tostring(systems),sx,yy+6,w*.36-15,ink)
  G.text_fit(T.f.small,L("Sistemas"),sx,yy+34,w*.36-15,ink)
  G.text(T.f.bodyb,L("Início"),q.rx,y+1,T.c.text)
  G.text_fit(T.f.small,string.format("%02d / %02d",self.voltage_sel,#list),q.rx+q.rw-74,y+3,74,acid)
  G.rect(q.rx,y+24,q.rw,1,T.c.line,0)
  for i,it in ipairs(list) do
    local col,row=(i-1)%2,math.floor((i-1)/2)
    local tx=q.rx+col*(q.tw+q.gap)
    local ty=y+30+row*(q.th+q.gap)
    local tw=i==#list and #list%2==1 and q.rw or q.tw
    local on=not self.voltage_hero and self.voltage_sel==i
    local fg=on and ink or T.c.text
    V.shape("fill",tx,ty,tw,q.th,on and acid or T.c.bg2,1,9)
    local icon=on and ink or T.c.dim
    V.icon(it.id,tx+8,ty+(q.th-24)/2,icon,1)
    local font,lines,lh=G.fit_lines(T.base_font(T.f.bodyb),it.label,tw-49,q.th-9,true)
    local top=ty+math.floor((q.th-#lines*lh)/2)
    for j,line in ipairs(lines) do G.text(font,line,tx+39,top+(j-1)*lh,fg) end
    G.text(T.text_font("small",9),string.format("%02d",i),tx+tw-18,ty+2,on and ink or T.c.faint)
  end
  local hints={{"dpad",L("Navegar")},{"a",L("Selecionar")},{"b",L("Voltar")},{"x",L("Pesquisar")},{"l1",""},{"r1",L("Destaque")}}
  if require("core.updnotice").pending() then hints[#hints+1]={"select",L("Atualizar")} end
  G.hints(hints,nil,T.W-118,true)
  G.menu_identity("Voltage Edition",C.VERSION,T.W-12,nil,105)
end
function D.action(S,self,act)
  local list=items(self)
  local i,n=self.voltage_sel,#list
  if act=="b" then
    if require("core.prefs").get("exit_mode")=="quit" and not C.OS_MODE then App.quit() else S.exit_dialog() end
  elseif act=="select" and require("core.updnotice").pending() then App.push("update")
  elseif act=="x" or act=="y" then App.push("search")
  elseif act=="l1" or act=="r1" then S.feat_go(self,act=="r1" and 1 or -1,true)
  elseif act=="a" then
    if self.voltage_hero then local p=featured(self);if p then App.push("details",{port=p}) else S.open("roms") end
    else S.open(list[i].id) end
  elseif self.voltage_hero then
    if act=="right" then self.voltage_hero=false end
  elseif act=="left" then
    if i%2==0 then self.voltage_sel=i-1 else self.voltage_hero=true end
  elseif act=="right" then
    if i%2==1 and i<n then self.voltage_sel=i+1 end
  elseif act=="up" then
    if i>2 then self.voltage_sel=i-2 end
  elseif act=="down" then
    self.voltage_sel=math.min(n,i+2)
  end
end
return D
