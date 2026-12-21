local L=require("lib.i18n").L
local H={MAX=80,VERSION="2 (EICAR + SHA-256)"}
local FILE="rom_shield_history.json"
function H.is_block(code)
 return code=="shield_blocked" or code=="shield_limit" or code=="unsafe_zip"
end
local function number(v) return math.max(0,math.floor(tonumber(v) or 0)) end
function H.event(job,m)
 if m.state~="scanning" and m.state~="clear" then return end
 job.shield={state=m.state,files=number(m.files),bytes=number(m.bytes),ms=number(m.ms),signatures=number(m.signatures)}
end
function H.load()
 if H.data then return H.data end
 local ok,raw=pcall(function() return love.filesystem.read(FILE) end)
 local d=ok and raw and require("lib.json").decode(raw) or nil
 if type(d)~="table" or type(d.rows)~="table" then d={rows={},scans=0,files=0,blocked=0,threats=0} end
 H.data=d
 return d
end
function H.finish(job,name,kind,result,code)
 if job.shield_saved then return end
 if not job.shield and not H.is_block(code) then return end
 local s=job.shield or {files=0,bytes=0,ms=0}
 if H.is_block(code) then s.state="blocked"
 elseif s.state~="clear" then s.state="incomplete" end
 s.code=code;s.quarantine=job.shield_quarantine;s.date=os.date("%Y-%m-%d %H:%M:%S")
 s.name=tostring(name or kind):sub(1,180);s.kind=kind;s.version=H.VERSION.." / "..number(s.signatures)
 job.shield=s;job.shield_saved=true
 local d=H.load()
 d.scans=number(d.scans)+1;d.files=number(d.files)+number(s.files)
 if s.state=="blocked" then d.blocked=number(d.blocked)+1 end
 if code=="shield_blocked" then d.threats=number(d.threats)+1 end
 table.insert(d.rows,1,s)
 while #d.rows>H.MAX do table.remove(d.rows) end
 local ok,saved=pcall(function() return love.filesystem.write(FILE,require("lib.json").encode(d)) end)
 H.save_error=not (ok and saved)
end
function H.line(s,short)
 if not s then return "" end
 if s.state=="clear" then return short and L("ROM Shield: verificação concluída") or L("ROM Shield: nenhuma ameaça detectada pelas regras disponíveis.") end
 if s.state=="blocked" then return L("ROM Shield: instalação bloqueada.") end
 if s.state=="scanning" then return L("ROM Shield: escaneando...") end
 return L("ROM Shield: verificação não concluída.")
end
function H.details(s)
 return string.format(L("%d arquivos verificados • %s • %.1f s"),number(s.files),require("lib.util").format_bytes(number(s.bytes)),number(s.ms)/1000)
end
return H
