local L=require("lib.i18n").L
local T=require("ui.theme")
local G=require("ui.gfx")
local H=require("core.shield_history")
local DB=require("core.shield_db")
local Update=require("core.shield_update")
local S={}
function S:enter() self.sel=1;self.generation=nil;self.next_quarantine=0 end
function S:draw()
 local d=H.load();local rows=d.rows
 if self.generation~=(Update.generation or 0) then local _,n=DB.load();self.count=n;self.generation=Update.generation or 0 end
 if not self.next_quarantine or App.t>=self.next_quarantine then self.qcount=DB.quarantine_count();self.next_quarantine=App.t+1 end
 G.header("ROM Shield",L("Proteção sob demanda"))
 G.panel(12,54,T.W-24,128,{bg=T.c.bg1})
 G.text_fit(T.f.bodyb,L("Verificação automática de ROMs e BIOS"),24,64,T.W-48,T.c.green)
 G.text_fit(T.f.small,L("Base local: ")..H.VERSION.." / "..tostring(self.count or 0),24,87,T.W-48,T.c.dim)
 G.text_fit(T.f.small,string.format(L("Análises: %d  •  Arquivos: %d"),d.scans or 0,d.files or 0),24,109,T.W-48,T.c.text)
 G.text_fit(T.f.small,string.format(L("Bloqueios: %d  •  Detecções de assinatura: %d"),d.blocked or 0,d.threats or 0),24,130,T.W-48,T.c.text)
 G.text_fit(T.f.small,L("Atualização: ")..Update.last().."  •  "..L("Quarentena: ")..tostring(self.qcount or 0).."/"..DB.SLOTS,24,151,T.W-48,T.c.dim)
 local status=Update.state=="running" and L("Atualizando base de segurança...") or Update.state=="failed" and L("Atualização indisponível; base local mantida.") or Update.state=="partial" and L("Atualização parcial; base local mantida.") or Update.state=="ok" and L("Base de segurança atualizada.") or L("Histórico de segurança")
 G.text_fit(T.f.small,self.thread and L("ROM Shield: escaneando...") or status,16,191,T.W-32,T.c.accent)
 local top=214
 if H.save_error then G.text_fit(T.f.small,L("Não foi possível salvar o histórico de segurança."),16,214,T.W-32,T.c.red);top=235 end
 if #rows==0 then G.text_fit(T.f.body,L("Nenhuma verificação registrada."),16,230,T.W-32,T.c.dim)
 else
  local visible=math.max(1,math.floor((T.H-top-42)/50))
  self.sel=math.max(1,math.min(#rows,self.sel))
  local start=math.max(1,self.sel-visible+1)
  for i=start,math.min(#rows,start+visible-1) do
   local s=rows[i];local y=top+(i-start)*50;local on=i==self.sel
   local c=s.state=="clear" and T.c.green or s.state=="blocked" and T.c.red or T.c.yellow
   G.panel(12,y,T.W-24,46,{bg=on and T.c.bg3 or T.c.bg1,border=on and T.c.accent or T.c.line})
   G.text_fit(T.f.bodyb,s.name or "?",22,y+3,T.W-44,T.c.text)
   G.text_fit(T.f.small,H.line(s,true),22,y+24,T.W-44,c)
  end
 end
 G.hints({{"a",L("Detalhes")},{"x",L("Testar proteção")},{"y",L("Atualizar")},{"select",L("Quarentena")},{"b",L("Voltar")}})
end
function S:action(act)
 local rows=H.load().rows
 if act=="b" then if not self.thread then App.pop() end
 elseif act=="up" then self.sel=math.max(1,self.sel-1)
 elseif act=="down" then self.sel=math.min(math.max(1,#rows),self.sel+1)
 elseif act=="a" and rows[self.sel] then
  local s=rows[self.sel]
  App.show_dialog({title="ROM Shield",kind=s.state=="blocked" and "warn" or "info",body=table.concat({s.name or "?",H.line(s),H.details(s),s.date or "",L("Base local: ")..(s.version or "?"),s.code or "",s.quarantine and (L("Quarentena: ")..s.quarantine) or ""},"\n")})
 elseif act=="y" then
  if Update.start(true) then App.toast(L("Atualizando base de segurança..."),"info") end
 elseif act=="select" then
  App.show_dialog({title=L("Quarentena"),kind="warn",body=L("Excluir todos os arquivos isolados? Não restaura nem altera arquivos originais."),
    buttons={{label=L("Excluir"),fn=function() if not require("core.installer").busy() and not require("core.bios").busy() then DB.clear_quarantine() end end},{label=L("Voltar")}},sel=2})
 elseif act=="x" and not self.thread then
  local ch=love.thread.getChannel("rom_shield_selftest");ch:clear()
  self.thread=love.thread.newThread("threads/shield_selftest.lua");self.thread:start()
 end
end
function S:update()
 if not self.thread then return end
 local m=love.thread.getChannel("rom_shield_selftest"):pop()
 if m or self.thread:getError() or not self.thread:isRunning() then
  self.thread=nil
  local ok=m and m.ok
  App.show_dialog({title="ROM Shield",kind=ok and "info" or "warn",body=ok and L("Teste aprovado: EICAR e SHA-256 reconhecidos pelos dois mecanismos.") or L("Teste incompleto ou falhou: verifique o Python 3 e os logs.")})
 end
end
return S
