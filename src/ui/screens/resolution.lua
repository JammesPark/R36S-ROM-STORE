-- Resolution trial adapted from R36S PORT HUB 0.5.5 by Lag do Lira (GPL-3.0).
local L=require("lib.i18n").L
local T=require("ui.theme")
local G=require("ui.gfx")
local D=require("core.manual_display")
local P=require("core.prefs")
local S={fixed_text=true,no_shot=true}
local VIS=7
local ROW=42
function S:enter(params)
  pcall(D.identify)
  self.items=D.list(love.window);table.insert(self.items,1,{label=L("Automático (Recomendado)"),auto=true});self.sel=1;self.top=0
  local saved=P.get("display_mode") or "auto"
  for i,m in ipairs(self.items) do if m.label==saved then self.sel=i end end
  self.top=math.max(0,self.sel-VIS)
  self.first=params and params.first
  local requested=params and (params.boot or params.auto_try)
  if requested then
    for i,m in ipairs(self.items) do if m.label==requested then self.sel=i;self.top=math.max(0,i-VIS) end end
    local w,h=D.parse(requested)
    if w then self:test({label=requested,w=w,h=h},true) end
  end
end
function S:test(m,boot)
  self.previous_pref=not boot and (P.get("display_mode") or "auto") or "auto"
  -- Mark any trial on disk before changing graphics. A power cut never
  -- automatically retries the unconfirmed mode.
  if not D.persist("display_mode","auto") then
    App.toast(L("Não foi possível salvar a proteção da resolução."),"warn");return
  end
  local old,err,x,y
  if m.auto then old,err=D.auto(love.window)
  else old,err,x,y=D.try(love.window,m.w,m.h) end
  App.configure_display()
  if old then
    self.old=old;self.pending=m.auto and "auto" or m.label
    self.deadline=love.timer.getTime()+15;App.resolution_trial=self
  else
    -- Restore the previous confirmed preference only if its graphics mode is
    -- actually still active; a boot-time failure always keeps Auto.
    local pw,ph=D.parse(self.previous_pref)
    local cw,ch=D.current(love.window)
    if pw and pw==cw and ph==ch then D.persist("display_mode",self.previous_pref) end
    App.toast(L("Resolução recusada pelo sistema.")..(x and y and (" "..x.."x"..y) or ""),"warn")
  end
end
function S:restore()
  if self.old then
    local old=self.old;self.old=nil;self.deadline=nil;App.resolution_trial=nil
    local ok=D.restore(love.window,old)
    App.configure_display()
    local pw,ph=D.parse(self.previous_pref)
    local cw,ch=D.current(love.window)
    if ok and pw and pw==cw and ph==ch then D.persist("display_mode",self.previous_pref) end
    App.toast(ok and L("Resolução anterior restaurada.") or L("Não foi possível restaurar o modo de vídeo. Reinicie o aplicativo."),ok and "info" or "error")
  end
end
function S:leave() self:restore() end
function S:on_start() if self.old then return end;return false end
function S:update()
  if self.deadline and love.timer.getTime()>=self.deadline then self:restore() end
end
function S:action(act)
  if self.old then
    if act=="a" then
      if not D.persist("display_mode",self.pending or "auto") then self:restore();App.toast(L("Não foi possível salvar a resolução."),"warn");return end
      self.old=nil;self.deadline=nil;App.resolution_trial=nil;App.toast(L("Resolução confirmada e salva."),"ok")
    elseif act=="b" then self:restore() end
    return
  end
  if act=="b" then App.pop();return end
  if #self.items==0 then return end
  if act=="up" then self.sel=math.max(1,self.sel-1)
  elseif act=="down" then self.sel=math.min(#self.items,self.sel+1)
  elseif act=="l1" then self.sel=math.max(1,self.sel-VIS)
  elseif act=="r1" then self.sel=math.min(#self.items,self.sel+VIS)
  elseif act=="a" then
    local m=self.items[self.sel]
    self:test(m)
  end
  if self.sel<=self.top then self.top=self.sel-1 end
  if self.sel>self.top+VIS then self.top=self.sel-VIS end
end
function S:draw()
  G.header(L("Resolução da tela"),L("Aparência"))
  local w,h=D.current(love.window)
  local V=require("core.display")
  G.text_fit(T.f.small,L("Modo gráfico: ")..tostring(w).."x"..tostring(h).."  |  "..L("Painel: ")..V.label(),16,53,T.W-32,T.c.text)
  local dv=D.device
  G.text_fit(T.f.small,dv and dv.name and (dv.name.." • "..dv.w.."x"..dv.h) or L("Resoluções comuns e detectadas. A testa; confirme em 15 s."),16,75,T.W-32,T.c.dim)
  for i=self.top+1,math.min(#self.items,self.top+VIS) do
    local m=self.items[i];local y=100+(i-self.top-1)*ROW
    local on=i==self.sel
    G.rect(14,y,T.W-28,39,on and T.c.bg3 or T.c.bg1,6)
    if on then G.frame(14,y,T.W-28,39,T.c.accent,6,2) end
    G.text_fit(T.f.bodyb,m.label,26,y+10,T.W-245,T.c.text)
    local saved=P.get("display_mode") or "auto"
    if (m.auto and saved=="auto") or (not m.auto and saved==m.label) then
      G.tag(L("ESCOLHIDA"),T.W-155,y+10,T.c.green,T.c.bg0)
    elseif m.device or m.physical then
      G.tag(L("DO CONSOLE"),T.W-155,y+10,T.c.accent2 or T.c.accent,T.c.bg0)
    elseif m.reported then
      G.tag(L("DETECTADA"),T.W-155,y+10,T.c.accent2 or T.c.accent,T.c.bg0)
    elseif m.common then
      G.text_fit(T.f.small,L("Não anunciada"),T.W-155,y+10,130,T.c.dim)
    end
  end
  if #self.items>VIS then
    local bh=VIS*ROW-3;local th=math.max(16,bh*VIS/#self.items)
    local ty=100+(bh-th)*self.top/(#self.items-VIS)
    G.rect(T.W-10,100,3,bh,T.c.bg1,1);G.rect(T.W-10,ty,3,th,T.c.accent,1)
  end
  G.text_fit(T.f.small,L("Nem toda resolução da lista é suportada pelo console."),16,401,T.W-32,T.c.dim)
  if self.old then
    G.panel(70,150,T.W-140,170,{bg=T.c.bg1})
    G.text(T.f.h3,L("Manter esta resolução?"),90,172,T.c.text,"center",T.W-180)
    G.text(T.f.body,tostring(math.max(0,math.ceil(self.deadline-love.timer.getTime()))).." s",90,215,T.c.yellow,"center",T.W-180)
    G.text_fit(T.f.small,L("A confirma; B ou fim do prazo restaura."),90,264,T.W-180,T.c.text)
  end
  G.hints({{"dpad",L("Escolher")},{"a",self.old and L("Manter") or L("Testar")},{"b",L("Voltar")}})
end
return S
