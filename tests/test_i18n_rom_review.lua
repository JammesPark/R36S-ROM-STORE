-- Regression of the shared translation mechanism and ROM-specific labels.
dofile("tools/tests/test_spanish_i18n.lua")
local I=require("lib.i18n")
local en,es,ru=require("i18n.en"),require("i18n.es"),require("i18n.ru")
local n=0
for k,v in pairs(en) do assert(v~="" and es[k] and es[k]~="" and ru[k] and ru[k]~="",k);n=n+1 end
for k in pairs(es) do assert(en[k],k) end
for k in pairs(ru) do assert(en[k],k) end
I.set("ru")
package.loaded["lib.util"]={slug=function(s)return s end}
local C=require("core.categories")
local T=require("core.tools")
for _,lang in ipairs({"ru","es","en","pt-BR","ru","es","pt-BR"}) do
  I.set(lang);C.relocalize();T.relocalize()
  for _,list in ipairs({C.SECTIONS,C.LIST,C.TEST_TYPES,T.LIST}) do
    for _,item in ipairs(list) do
      assert(item._i18n_source)
      for field,k in pairs(item._i18n_source) do assert(item[field]==I.L(k),lang..": "..k) end
    end
  end
  assert(C.BY_ID.acao._i18n_source.name=="Ação")
  assert(I.tr(I.L("Configurações"))==I.L("Configurações"))
end
print("PASS parity "..n.." keys and repeated language switches")

-- Exercise actual dynamic messages, including cache invalidation on language change.
local RC=require("core.rom_compat")
RC.env={soc="rk3326",systems={}}
local cache_env=RC.env
local cases={
  {"ps2","incompatible","O hardware RK3326 não possui capacidade prática para este sistema."},
  {"psp","experimental","Desempenho limitado; emulador não confirmado."},
  {"nes","unverified","Não foi possível confirmar o emulador deste sistema."}
}
package.loaded["config"]={VERSION_NUM="0.7.8-beta"}
package.loaded["core.prefs"]={get=function() return "1" end}
package.loaded["core.update"]={info={notes="- Test note 123"}}
package.loaded["lib.util"].safe_utf8=function(s)return s end
local N=require("core.updnotice")
N.version="0.7.9-beta"
local function contains(s,part) assert(s:find(part,1,true),part.." not in "..s) end
for _,lang in ipairs({"pt-BR","ru","es","en","pt-BR"}) do
  I.set(lang);RC.relocalize()
  assert(RC.env==cache_env)
  assert(RC.labels.compatible==I.L("Compatível"))
  assert(RC.filters.recommended==I.L("Compatíveis e parciais"))
  for _,v in ipairs(cases) do
    local r=RC.evaluate(v[1])
    assert(r.status==v[2] and r.reason==I.L(v[3]),lang..": "..v[1])
  end
  local popup=N.popup_body()
  contains(popup,I.L("Nova versão: ").."0.7.9-beta")
  contains(popup,I.L("Versão instalada: ").."0.7.8-beta")
  contains(popup,I.L("Novidade: ").."Test note 123")
  contains(popup,I.L("Deseja baixar a atualização agora?"))
  contains(string.format(I.L("Arquivos registrados: %d"),23),"23")
  contains(string.format(I.L("%s ROMs no catálogo"),"15652"),"15652")
  contains(string.format(I.L("%d sistemas"),50),"50")
  contains(string.format(I.L("PARTE %d"),4),"4")
end
print("PASS dynamic messages, version and numeric formatting, compatibility cache")

-- Source uppercase must not reverse-map to an obsolete synonymous key.
I.set("pt-BR")
assert(I.tr(I.upper("Utilidades e Ferramentas"))==I.upper("Utilidades e Ferramentas"))
for _,lang in ipairs({"en","es","ru"}) do
  I.set(lang)
  assert(I.L("Grade Jedi")~="Grade Jedi")
  assert(I.L("Interface em blocos, destaque vertical, atalhos e paletas personalizáveis da R36S ROM STORE.")~="Interface em blocos, destaque vertical, atalhos e paletas personalizáveis da R36S ROM STORE.")
end
print("PASS visual labels and built-in theme descriptions")
