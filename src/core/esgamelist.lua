local L=require("lib.i18n").L
-- R36S ROM STORE: versao modificada em 2026-11-15. GPL-3.0.
-- Base: R36S PORT HUB, por Lag do Lira (creditos em NOTICE.md).
-- =============================================================================
--  Capa do R36S ROM STORE na lista de Ports do EmulationStation.
--
--  O EmulationStation mostra imagens a partir de /roms/ports/gamelist.xml.
--  Quem instala pelo PortMaster ja ganha a entrada (via gameinfo.xml); quem so
--  extrai o ZIP na pasta ports nao. Aqui o hub cuida SO da propria entrada:
--   * sem entrada: acrescenta uma, antes de </gameList>;
--   * com entrada: completa tags ausentes e corrige somente caminhos legados
--     gravados pela própria loja; preserva imagens de usuário e scraper;
--   * nao mexe em nenhum outro jogo; copia de seguranca na 1a alteracao;
--     grava num arquivo temporario e troca de uma vez.
--  A imagem aparece depois que o EmulationStation recarrega a lista.
-- =============================================================================
local U = require("lib.util")
local C = require("config")

local E = {}

-- The private OTA uses its own launcher and directory. Never edit the official
-- entry when booting the experimental channel, or the reverse.
local SCRIPT = C.EXPERIMENTAL_CHANNEL and "R36S ROM STORE Experimental.sh" or "R36S ROM STORE.sh"
local APP_FOLDER = C.EXPERIMENTAL_CHANNEL and "r36sromstore_experimental" or "r36sromstore"
-- 0.7.0 used this exact launcher and directory. The old executable can
-- intentionally remain on the SD as a working backup; do not remove it.
local LEGACY_SCRIPT = "R36S ROMS STORE.sh"
local LEGACY_FOLDER = "r36sromsstore"
local TAGS = {
  { "image", "cover.png" },
  { "thumbnail", "cover.png" },
  { "marquee", "logo.png" },
  { "fanart", "fanart.png" },
}
local function image_path(tg) return "./" .. APP_FOLDER .. "/" .. tg[2] end
local function canonical(path)
  if not U.capture or not U.shq then return nil end
  local value=(U.capture("readlink -f -- "..U.shq(path).." 2>/dev/null") or ""):match("^%s*(.-)%s*$")
  return value~="" and value or nil
end
-- Resolve aliases by comparing the actual Ports directories, not just
-- basenames; this also works for an old launcher that was removed.
local function same_ports_path(path,dir,relative)
  if path=="./"..relative or path==relative or path==dir.."/"..relative then return true end
  if path:sub(1,1)~="/" or path:sub(-#relative-1)~="/"..relative then return false end
  local parent=path:sub(1,#path-#relative-1)
  local a,b=canonical(parent),canonical(dir)
  return a~=nil and a==b
end
local function launcher_path(block)
  local p=block:match("<path>%s*(.-)%s*</path>")
  if p then return (p:gsub("&amp;","&")) end
end
local function old_entry(block,dir)
  if C.EXPERIMENTAL_CHANNEL then return false end
  local p=launcher_path(block)
  return p and same_ports_path(p,dir,LEGACY_SCRIPT)
end
local function file_present(path)
  if U.exists then return U.exists(path) end
  return U.file_size(path)~=nil
end

-- Match only paths formerly written by this app, not arbitrary custom artwork.
local function migrate_image(block, tg, dir)
  local tag, file = tg[1], tg[2]
  -- Do not create a metadata reference to an absent image.
  if not U.file_size(dir .. "/" .. APP_FOLDER .. "/" .. file) then return block end
  local target = image_path(tg)
  local legacy = LEGACY_FOLDER .. "/" .. file
  block = block:gsub("(<"..tag..">)(.-)(</"..tag..">)", function(open, value, close)
    local lead, path, tail = value:match("^(%s*)(.-)(%s*)$")
    if path == "" or same_ports_path(path,dir,legacy) then
      return open..lead..target..tail..close
    end
    return open..value..close
  end)
  -- Empty XML fields may be serialized as <image/> or <image />.
  return (block:gsub("<"..tag.."%s*/>", "<"..tag..">"..target.."</"..tag..">"))
end

local DESC = "Central de ports e ferramentas para o R36S: instale jogos e utilitários, transfira arquivos por FTP, gerencie o Wi-Fi, personalize temas e verifique o console."
-- descricao antiga escrita pelo proprio hub (versoes anteriores): e trocada pela nova
local OLD_DESC = "Loja de ports para o R36S: baixe e instale jogos e utilitários, acompanhe downloads, use o servidor FTP e gerencie o Wi-Fi."

local function esc(s)
  return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- Migrate only the known 0.7.0 fields; keep favorite, playcount,
-- scraper metadata, attributes and custom artwork from the original record.
local function migrate_identity(block)
  block=block:gsub("(<path>)(.-)(</path>)",function(open,value,close)
    local lead,_,tail=value:match("^(%s*)(.-)(%s*)$")
    return open..lead.."./"..esc(SCRIPT)..tail..close
  end,1)
  block=block:gsub("(<name>%s*)R36S ROMS STORE(%s*</name>)","%1R36S ROM STORE%2",1)
  block=block:gsub("(<developer>%s*)R36S ROMS STORE(%s*</developer>)","%1R36S ROM STORE%2",1)
  return block
end

local function entry(nl)
  local t = {
    "\t<game>",
    "\t\t<path>./" .. esc(SCRIPT) .. "</path>",
    "\t\t<name>" .. (C.EXPERIMENTAL_CHANNEL and "R36S ROM STORE Experimental" or "R36S ROM STORE") .. "</name>",
    "\t\t<desc>" .. esc(DESC) .. "</desc>",
  }
  for _, tg in ipairs(TAGS) do
    if U.file_size(C.PORTS_DIR:gsub("/+$","").."/"..APP_FOLDER.."/"..tg[2]) then
      t[#t + 1] = "\t\t<" .. tg[1] .. ">" .. image_path(tg) .. "</" .. tg[1] .. ">"
    end
  end
  t[#t + 1] = "\t\t<developer>Comunidade R36S</developer>"
  t[#t + 1] = "\t\t<genre>Other</genre>"
  t[#t + 1] = "\t</game>"
  return table.concat(t, nl) .. nl
end

--- devolve "added" | "updated" | nil (nada a fazer) e uma mensagem de erro se falhar
function E.ensure()
  local dir = C.PORTS_DIR:gsub("/+$", "")
  -- Only advertise artwork actually located in the current channel folder.
  if not U.file_size(dir .. "/" .. APP_FOLDER .. "/cover.png") then return nil, L("capa ausente em ") .. dir .. "/" .. APP_FOLDER .. "/cover.png" end
  local path = dir .. "/gamelist.xml"
  local text = U.read_file(path)
  local out, what
  if not text or not text:find("%S") then
    out = '<?xml version="1.0"?>\n<gameList>\n' .. entry("\n") .. "</gameList>\n"
    what = "added"
  else
    local nl = text:find("\r\n", 1, true) and "\r\n" or "\n"
    -- ArchR indexes the last metadata record for a duplicate game path.
    -- Repair EVERY exact entry for our launcher, preserving other games and
    -- custom media. Never use a basename match alone for an absolute path.
    local matched, changed, images_changed = 0, false, false
    -- Prefer existing current entries. When only a legacy record exists,
    -- migrate it in place if the old launcher is gone; otherwise copy its
    -- metadata to a new entry while retaining the runnable legacy backup.
    local current,legacy_count=false,0
    local legacy_active=not C.EXPERIMENTAL_CHANNEL and file_present(dir.."/"..LEGACY_SCRIPT)
    for blk in text:gmatch("<game[%s>].-</game>") do
      local p=launcher_path(blk)
      if p and same_ports_path(p,dir,SCRIPT) then current=true
      elseif old_entry(blk,dir) then legacy_count=legacy_count+1 end
    end
    local migrated=false
    local pieces, pos = {}, 1
    while true do
      local a,b = text:find("<game[%s>].-</game>",pos)
      if not a then pieces[#pieces+1]=text:sub(pos);break end
      pieces[#pieces+1]=text:sub(pos,a-1)
      local block=text:sub(a,b)
      local p=launcher_path(block)
      local same=p and same_ports_path(p,dir,SCRIPT)
      local migrate=not current and not migrated and old_entry(block,dir)
      local original=block
      if migrate then
        migrated=true
        block=migrate_identity(block)
        same=true
      end
      if same then
        matched=matched+1
        local nblock=block
        for _,tg in ipairs(TAGS) do nblock=migrate_image(nblock,tg,dir) end
        local child=block:match("\n([ \t]*)<") or "\t\t"
        local gind=text:sub(1,a-1):match("\n([ \t]*)$") or "\t"
        local add={}
        for _,tg in ipairs(TAGS) do
          if not nblock:find("<"..tg[1].."[%s>]") and not nblock:find("<"..tg[1].."/>")
              and U.file_size(dir.."/"..APP_FOLDER.."/"..tg[2]) then
            add[#add+1]=child.."<"..tg[1]..">"..image_path(tg).."</"..tg[1]..">"..nl
          end
        end
        if migrate or nblock~=block or #add>0 then images_changed=true end
        local od="<desc>"..esc(OLD_DESC).."</desc>"
        local i=nblock:find(od,1,true)
        if i then nblock=nblock:sub(1,i-1).."<desc>"..esc(DESC).."</desc>"..nblock:sub(i+#od) end
        if #add>0 then
          local close=nblock:find("</game>%s*$")
          local head=nblock:sub(1,close-1):gsub("[ \t]*$","")
          nblock=head..(head:sub(-1)=="\n" and "" or nl)..table.concat(add)..gind.."</game>"
        end
        if migrate or nblock~=block then changed=true end
        -- Keep the exact old record if the legacy launcher still exists.
        if migrate and (legacy_active or legacy_count>1) then
          -- A copied record is a different game path: do not reuse a
          -- scraper/launcher database ID from the retained legacy record.
          nblock=nblock:gsub("^(<game[^>]-)%s+id%s*=%s*\"[^\"]*\"","%1",1)
          nblock=nblock:gsub("^(<game[^>]-)%s+id%s*=%s*'[^']*'","%1",1)
          block=original..nl..gind..nblock
        else block=nblock end
      end
      pieces[#pieces+1]=block
      pos=b+1
    end
    if matched>0 then
      if not changed then return nil end
      out=table.concat(pieces)
      what=images_changed and "updated" or "desc"
    else
      local a=nil
      local p0=1
      while true do
        local x=text:find("</gameList>",p0,true)
        if not x then break end
        a,p0=x,x+1
      end
      if not a then return nil,L("gamelist.xml sem </gameList>") end
      out=text:sub(1,a-1):gsub("[ \t]*$","")..entry(nl)..text:sub(a)
      what="added"
    end
    -- copia de seguranca (so uma vez)
    local bak = path .. ".r36sbr.bak"
    if not U.file_size(bak) and not U.write_file(bak, text) then return nil, L("não foi possível salvar backup de gamelist.xml") end
  end
  local tmp = path .. ".r36sbr.tmp"
  if not U.write_file(tmp, out) then return nil, L("sem permissão de escrita em ") .. dir end
  local ok, err = os.rename(tmp, path)
  if not ok then os.remove(tmp); return nil, tostring(err) end
  return what
end

-- ===========================================================================
--  Capa dos ports instalados pelo hub na lista de Ports do EmulationStation
--  * a capa e a mesma do catalogo (a que aparece no hub); sem ela, usa a
--    cover.png/screenshot.png que o proprio port trouxer;
--  * a imagem fica dentro da pasta do port (ou em ports/images, se o port nao
--    tiver uma pasta so) com o nome <id>-cover.png/.jpg;
--  * sem entrada no gamelist.xml: cria uma (nome, descricao, capa, genero);
--    com entrada: so completa image/thumbnail que faltam, nunca troca o que o
--    usuario, o PortMaster ou um scraper colocaram;
--  * nao mexe em nenhum outro jogo; copia de seguranca na 1a alteracao.
--  O registro do que foi feito fica no installed.json, para a desinstalacao
--  desfazer so o que o hub criou.
-- ===========================================================================
local IMG_TAGS = { "image", "thumbnail" }

local function gamelist_path(dir) return (dir or C.PORTS_DIR) .. "/gamelist.xml" end

--- grava o gamelist.xml (copia de seguranca na 1a vez; troca atomica)
local function save_list(old_text, out, dir)
  local path = gamelist_path(dir)
  if old_text then
    local bak = path .. ".r36sbr.bak"
    if not U.file_size(bak) then U.write_file(bak, old_text) end
  end
  local tmp = path .. ".r36sbr.tmp"
  if not U.write_file(tmp, out) then return nil, L("sem permissão de escrita em ") .. (dir or C.PORTS_DIR) end
  local ok, err = os.rename(tmp, path)
  if not ok then os.remove(tmp); return nil, tostring(err) end
  return true
end

--- bloco <game> cujo <path> e o script (devolve inicio, fim, bloco)
local function find_block(text, script)
  local pos = 1
  while true do
    local a, b = text:find("<game[%s>].-</game>", pos)
    if not a then return nil end
    local blk = text:sub(a, b)
    local p = blk:match("<path>%s*(.-)%s*</path>")
    if p then
      p = p:gsub("&amp;", "&")
      if p == "./" .. script or p == script or p:sub(-#script - 1) == "/" .. script then return a, b, blk end
    end
    pos = b + 1
  end
end

local function has_tag(block, tag)
  return block:find("<" .. tag .. "[%s>]") or block:find("<" .. tag .. "/>")
end

--- tipo real da imagem pelo conteudo
local function img_ext(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local h = f:read(8) or ""
  f:close()
  if h:sub(1, 8) == "\137PNG\r\n\26\n" then return "png" end
  if h:sub(1, 3) == "\255\216\255" then return "jpg" end
  return nil
end

local function copy_file(src, dst)
  local data = U.read_file(src)
  if not data or #data == 0 then return false end
  return U.write_file(dst, data) and true or false
end

--- acrescenta/completa a entrada de um port. Devolve info { mode, script, image } ou nil, erro
local function write_entry(p, script, rel_img, dir)
  local path = gamelist_path(dir)
  local text = U.read_file(path)
  local function tags_for(ind, nl)
    local t = {}
    for _, tg in ipairs(IMG_TAGS) do t[#t + 1] = ind .. "<" .. tg .. ">" .. esc(rel_img) .. "</" .. tg .. ">" .. nl end
    return t
  end
  local function new_entry(nl)
    local t = { "\t<game>", "\t\t<path>./" .. esc(script) .. "</path>", "\t\t<name>" .. esc(p.name or script) .. "</name>" }
    local desc = p.description and p.description ~= "" and p.description or p.short
    if desc and desc ~= "" then t[#t + 1] = "\t\t<desc>" .. esc(desc) .. "</desc>" end
    for _, tg in ipairs(IMG_TAGS) do t[#t + 1] = "\t\t<" .. tg .. ">" .. esc(rel_img) .. "</" .. tg .. ">" end
    if p.category and p.category ~= "" then t[#t + 1] = "\t\t<genre>" .. esc(p.category) .. "</genre>" end
    t[#t + 1] = "\t</game>"
    return table.concat(t, nl) .. nl
  end
  local out, mode
  if not text or not text:find("%S") then
    out = '<?xml version="1.0"?>\n<gameList>\n' .. new_entry("\n") .. "</gameList>\n"
    mode = "added"
  else
    local nl = text:find("\r\n", 1, true) and "\r\n" or "\n"
    local s, e, block = find_block(text, script)
    if block then
      local add_tags = {}
      for _, tg in ipairs(IMG_TAGS) do if not has_tag(block, tg) then add_tags[#add_tags + 1] = tg end end
      if #add_tags == 0 then return { mode = "kept", script = script } end
      local child = block:match("\n([ \t]*)<") or "\t\t"
      local gind = text:sub(1, s - 1):match("\n([ \t]*)$") or "\t"
      local close = block:find("</game>%s*$")
      local head = block:sub(1, close - 1):gsub("[ \t]*$", "")
      local ins = {}
      for _, tg in ipairs(add_tags) do ins[#ins + 1] = child .. "<" .. tg .. ">" .. esc(rel_img) .. "</" .. tg .. ">" .. nl end
      out = text:sub(1, s - 1) .. head .. (head:sub(-1) == "\n" and "" or nl) .. table.concat(ins) .. gind .. "</game>" .. text:sub(e + 1)
      mode = "updated"
    else
      local a, p0 = nil, 1
      while true do
        local x = text:find("</gameList>", p0, true)
        if not x then break end
        a, p0 = x, x + 1
      end
      if not a then return nil, L("gamelist.xml sem </gameList>") end
      out = text:sub(1, a - 1):gsub("[ \t]*$", "") .. new_entry(nl) .. text:sub(a)
      mode = "added"
    end
  end
  local ok, err = save_list(text, out, dir)
  if not ok then return nil, err end
  return { mode = mode, script = script, image = rel_img }
end

--- Coloca a capa de um port recem-instalado no gamelist.xml.
--- entries = itens instalados (nomes em /roms/ports). cover_file = capa do
--- catalogo ja baixada (caminho absoluto) ou nil. Devolve info ou nil, motivo.
function E.add_port(p, entries, cover_file, ports_dir)
  local dir = ports_dir or C.PORTS_DIR
  local scripts, folders = {}, {}
  for _, n in ipairs(entries or {}) do
    if n:lower():match("%.sh$") then scripts[#scripts + 1] = n
    elseif U.is_dir(dir .. "/" .. n) then folders[#folders + 1] = n end
  end
  if #scripts == 0 then return nil, L("port sem script .sh") end
  local slug = U.slug(p.id or p.name or scripts[1])
  -- 1) capa do catalogo, copiada para junto do port
  local rel, abs_img
  local ext = cover_file and img_ext(cover_file)
  if ext then
    local sub = (#folders == 1) and folders[1] or "images"
    if sub == "images" then U.exec_ok("mkdir -p " .. U.shq(dir .. "/images")) end
    abs_img = dir .. "/" .. sub .. "/" .. slug .. "-cover." .. ext
    if not copy_file(cover_file, abs_img) then return nil, L("não foi possível copiar a capa") end
    rel = "./" .. sub .. "/" .. slug .. "-cover." .. ext
  else
    -- 2) imagem que o proprio port trouxe
    for _, f in ipairs(folders) do
      for _, cand in ipairs({ "cover.png", "cover.jpg", "screenshot.png", "screenshot.jpg" }) do
        if not rel and img_ext(dir .. "/" .. f .. "/" .. cand) then rel = "./" .. f .. "/" .. cand end
      end
    end
  end
  if not rel then return nil, L("sem capa") end
  local done = {}
  for _, sc in ipairs(scripts) do
    local info, err = write_entry(p, sc, rel, dir)
    if not info then return nil, err end
    if info.mode ~= "kept" then done[#done + 1] = info end
  end
  return { entries = done, image_file = abs_img, ports_dir = dir }
end

--- Desfaz o que add_port fez (na desinstalacao): remove a entrada criada pelo
--- hub ou so as tags de imagem que ele acrescentou. Nunca mexe em outras.
function E.remove_port(info)
  if type(info) ~= "table" then return nil end
  local path = gamelist_path(info.ports_dir)
  local text = U.read_file(path)
  local changed = false
  if text then
    for _, it in ipairs(info.entries or {}) do
      local s, e, block = find_block(text, it.script or "")
      if block then
        local nblock
        if it.mode == "added" then
          -- remove o bloco inteiro (e a quebra de linha que sobra)
          local before = text:sub(1, s - 1):gsub("[ \t]*$", "")
          local after = text:sub(e + 1):gsub("^\r?\n", "")
          text = before .. after
          changed = true
        elseif it.mode == "updated" and it.image then
          nblock = block
          for _, tg in ipairs(IMG_TAGS) do
            local pat = "\n[ \t]*<" .. tg .. ">" .. esc(it.image):gsub("%p", "%%%0") .. "</" .. tg .. ">"
            nblock = nblock:gsub(pat, "")
          end
          if nblock ~= block then
            text = text:sub(1, s - 1) .. nblock .. text:sub(e + 1)
            changed = true
          end
        end
      end
    end
    if changed then save_list(nil, text, info.ports_dir) end
  end
  if info.image_file and U.file_size(info.image_file) then os.remove(info.image_file) end
  return changed
end

return E
