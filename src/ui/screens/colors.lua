-- Explicit palette picker. A applies, B returns, X restores original.
local T=require("ui.theme")
local G=require("ui.gfx")
local L=require("lib.i18n").L
local Themes=require("core.themes")
local Schemes=require("ui.color_schemes")
local S={}
function S:enter()
  self.sel=1
  for i,p in ipairs(Schemes.LIST) do if p.id==Themes.color_id() then self.sel=i;break end end
end
function S:draw()
  local th=Themes.by_id[Themes.current]
  G.header(L("Cores"),th and th.name or "")
  if not th then G.hints({{"b",L("Voltar")}});return end
  local cols=3
  local rows=math.ceil(#Schemes.LIST/cols)
  local gap=8
  local w=math.floor((T.W-24-(cols-1)*gap)/cols)
  local h=math.floor((T.H-112-(rows-1)*gap)/rows)
  for i,p in ipairs(Schemes.LIST) do
    local x=12+((i-1)%cols)*(w+gap)
    local y=63+math.floor((i-1)/cols)*(h+gap)
    local c=Schemes.resolve(th.colors,th.style,p.id)
    local active=p.id==Themes.color_id()
    G.rect(x,y,w,h,c.bg1,5)
    G.frame(x,y,w,h,i==self.sel and T.c.accent or T.c.line,5,i==self.sel and 3 or 1)
    local sw=math.floor((w-18)/4)
    for j,k in ipairs({"bg0","bg2","accent","accent2"}) do G.rect(x+9+(j-1)*sw,y+8,sw,math.max(12,h-42),c[k],0) end
    local label=L(p.label)
    G.text_fit(T.f.bodyb,label,x+9,y+h-26,w-18-(active and 18 or 0),c.text)
    if active then G.text(T.f.bodyb,"✓",x+w-22,y+h-26,c.accent) end
  end
  G.text_fit(T.f.small,L("A cor fica salva por tema."),12,44,T.W-24,T.c.dim)
  G.hints({{"dpad",L("Navegar")},{"a",L("Aplicar")},{"x",L("Original")},{"b",L("Voltar")}},nil,nil,true)
end
function S:action(act)
  local n=#Schemes.LIST
  local i=self.sel or 1
  if act=="b" then App.pop()
  elseif act=="a" then Themes.set_color(Schemes.LIST[i].id)
  elseif act=="x" then Themes.set_color("original");self.sel=1
  elseif act=="left" then self.sel=math.max(1,i-1)
  elseif act=="right" then self.sel=math.min(n,i+1)
  elseif act=="up" then self.sel=math.max(1,i-3)
  elseif act=="down" then self.sel=math.min(n,i+3) end
end
return S
