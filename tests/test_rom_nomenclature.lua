package.path="src/?.lua;src/?/init.lua;"..package.path
local I=require("lib.i18n")
local keys={
 "O catálogo não contém uma lista de itens válida.",
 "O R36S ROM STORE vai fechar e %s vai abrir.\nAo sair, a loja abre de novo.\n\nScript: %s",
 "Utilitários e Ferramentas",
 "O link de download deste item ainda não foi cadastrado.",
 "Este item ainda não tem link de download.",
 "Esta ROM não está instalada.",
 ".\nNa loja, pressione SELECT sobre um item para marcar com a estrela.",
 "Nenhum item de ",
 "Não existem itens disponíveis nesta categoria.",
 "Nenhum item ainda",
 "Não existem itens disponíveis em "
}
for _,lang in ipairs({"en","es","ru"}) do
 I.set(lang)
 local d=require("i18n."..lang)
 for _,key in ipairs(keys) do
  assert(d[key] and d[key]~="" and d[key]~=key,lang..": "..key)
  assert(I.L(key)==d[key])
 end
 assert(string.format(I.L(keys[2]),"Test","test.sh"):find("test.sh",1,true))
end
local function read(path)local f=assert(io.open(path,"rb"));local s=f:read("*a");f:close();return s end
local c=read("src/core/catalog.lua")
assert(c:find("list = data.ports or data.games or data.jogos",1,true))
assert(c:find("%d ROMs, %d sistemas, %d utilitarios, %d categorias",1,true))
assert(not c:find("%d ports, %d categorias",1,true))
local about=read("src/ui/screens/about.lua")
assert(about:find("Baseado no R36S PORT HUB, por Lag do Lira",1,true))
local main=read("src/main.lua")
assert(main:find("gamelist.xml: entrada da ROM STORE",1,true))
assert(main:find("C.PORTS_DIR",1,true))
print("ROM nomenclature: catalog counts, four languages, legacy data schema and original credits preserved")
