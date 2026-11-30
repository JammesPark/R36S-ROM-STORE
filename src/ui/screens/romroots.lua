local L=require("lib.i18n").L
local G=require("ui.gfx")
local T=require("ui.theme")
local R=require("core.romstorage")
local P=require("core.prefs")
local S={fixed_text=true}
function S:enter()
  self.card="sd1";self.sel=1;self.top=0;self:reload()
end
function S:reload()
  self.items={{label=L("Automático (Recomendado)")}}
  for _,d in ipairs(R.choices(false)) do
    if d.card==self.card then self.items[#self.items+1]={label=d.root,root=d.root} end
  end
  self.sel=1;self.top=0
  local v=P.get("rom_root_"..self.card)
  for i,m in ipairs(self.items) do if m.root==v then self.sel=i end end
end
function S:action(a)
  if a=="b" then App.pop();return end
  if a=="left" or a=="right" or a=="l1" or a=="r1" then self.card=self.card=="sd1" and "sd2" or "sd1";self:reload()
  elseif a=="up" then self.sel=math.max(1,self.sel-1)
  elseif a=="down" then self.sel=math.min(#self.items,self.sel+1)
  elseif a=="a" then
    local m=self.items[self.sel]
    if R.select(self.card,m.root) then App.toast(L("Pasta de ROMs selecionada."),"ok");self:reload()
    else App.toast(L("Armazenamento indisponível."),"warn") end
  end
end
function S:draw()
  G.header(L("Pasta de ROMs"),self.card:upper())
  G.text_fit(T.f.small,L("Esquerda/direita: trocar cartão. Escolha somente destinos detectados."),16,52,T.W-32,T.c.dim)
  local v=P.get("rom_root_"..self.card)
  if self.sel<=self.top then self.top=self.sel-1 end
  if self.sel>self.top+7 then self.top=self.sel-7 end
  for i=self.top+1,math.min(#self.items,self.top+7) do
    local m=self.items[i];local y=80+(i-self.top-1)*46
    G.rect(14,y,T.W-28,40,i==self.sel and T.c.bg3 or T.c.bg1,6)
    if i==self.sel then G.frame(14,y,T.W-28,40,T.c.accent,6,2) end
    G.text_fit(T.f.bodyb,m.label,24,y+10,T.W-150,T.c.text)
    if m.root==v then G.tag(L("EM USO"),T.W-120,y+10,T.c.green,T.c.bg0) end
  end
  G.hints({{"dpad",L("Escolher")},{"a",L("Confirmar")},{"b",L("Voltar")}})
end
return S
