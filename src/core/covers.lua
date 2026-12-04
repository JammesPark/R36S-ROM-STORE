-- =============================================================================
--  Capas: download sob demanda, cache em disco e poucas imagens na memoria
-- =============================================================================
local C = require("config")
local U = require("lib.util")
local Fetcher = require("core.fetcher")

local Covers = { mem = {}, order = {}, state = {}, retry_at = {}, failures = {}, dir = "covers" }
local function failed(key, reason)
  local n = math.min(4, (Covers.failures[key] or 0) + 1)
  Covers.failures[key] = n
  Covers.retry_at[key] = love.timer.getTime() + 10 * 2 ^ (n - 1)
  Covers.state[key] = "failed"
  U.log("capa: tentativa falhou", key, tostring(reason))
end
local function ready(key)
  Covers.retry_at[key], Covers.failures[key] = nil, nil
end

local poll_decode,trim_cache
function Covers.begin_frame(profile)
  Covers.decode_budget=profile and profile.decode or 2
  Covers.profile_count=profile and profile.covers or nil
  Covers.profile_bytes=profile and profile.mb*1024*1024 or nil
  Covers.image_limit=profile and (profile.fps==30 and 384 or profile.fps==45 and 512 or 768) or 768
  if poll_decode then poll_decode() end
  if trim_cache then trim_cache() end
end
function Covers.set_online(online) Covers.online=online end
-- Release only decoded in-memory images, never disk cache or ROM data.
function Covers.memory_pressure(active)
  Covers.memory_limit=active and math.min(12,C.COVER_CACHE_MAX) or nil
  if active then
    while #Covers.order>math.min(12,C.COVER_CACHE_MAX) do
      local old=table.remove(Covers.order,1)
      local img=Covers.mem[old]
      if img and img.release then img:release() end
      Covers.mem[old]=nil
      if Covers.state[old]=="ready" then Covers.state[old]="disk" end
    end
  end
end

function Covers.init()
  love.filesystem.createDirectory(Covers.dir)
  Covers.abs_dir = love.filesystem.getSaveDirectory() .. "/" .. Covers.dir
end

local function hash(s)
  local h = 5381
  for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
  return string.format("%08x", h)
end

local function file_name(p) return p.slug .. "_" .. hash(p.cover) .. ".img" end
local function file_for(p) return Covers.dir .. "/" .. file_name(p) end

local function texture_bytes(img)
  if img and img.getDimensions then local w,h=img:getDimensions();return w*h*4 end
  return 0
end
trim_cache=function()
  local total=0
  for _,img in pairs(Covers.mem) do total=total+texture_bytes(img) end
  local count=math.min(Covers.memory_limit or C.COVER_CACHE_MAX,Covers.profile_count or C.COVER_CACHE_MAX)
  local bytes=Covers.profile_bytes or math.huge
  if Covers.memory_limit then bytes=math.min(bytes,12*1024*1024) end
  while #Covers.order>1 and (#Covers.order>count or total>bytes) do
    local old = table.remove(Covers.order, 1)
    local img = Covers.mem[old]
    total=total-texture_bytes(img)
    if img and img.release then img:release() end
    Covers.mem[old] = nil
    if Covers.state[old] == "ready" then Covers.state[old] = "disk" end
  end
end
local function touch(key)
  for i,k in ipairs(Covers.order) do if k==key then table.remove(Covers.order,i);break end end
  table.insert(Covers.order,key)
  trim_cache()
end

local function load_image(key, path_in_save, abs)
  if Covers.decode_budget then Covers.decode_budget=Covers.decode_budget-1 end
  local ok, img = pcall(function()
    if abs then
      local data = U.read_file(abs)
      if not data then error("sem arquivo") end
      local fd = love.filesystem.newFileData(data, "cover")
      return love.graphics.newImage(love.image.newImageData(fd))
    end
    return love.graphics.newImage(path_in_save)
  end)
  if ok and img then
    img:setFilter("linear", "linear")
    Covers.mem[key] = img
    Covers.state[key] = "ready"
    ready(key)
    touch(key)
    return img
  end
  U.log("capa invalida:", key, tostring(img))
  failed(key, "imagem invalida")
  return nil
end

-- A single in-flight decode avoids accumulating abandoned pages.
local function async_decode(key,path,abs,remote)
  if not love.thread or Covers.worker_disabled then return false end
  if not Covers.worker then
    local ok=pcall(function()
      Covers.req=love.thread.getChannel("rom_cover_decode_req")
      Covers.res=love.thread.getChannel("rom_cover_decode_res")
      Covers.req:clear();Covers.res:clear()
      Covers.worker=love.thread.newThread("threads/cover_decode_thread.lua")
      Covers.worker:start(Covers.req,Covers.res)
    end)
    if not ok then Covers.worker=nil;Covers.worker_disabled=true;return false end
  end
  if Covers.decode_job then return true end
  Covers.decode_job={key=key,path=path,remote=remote,generation=Covers.generation or 0}
  Covers.req:push({path=path,abs=abs,limit=Covers.image_limit or 768})
  Covers.state[key]="decoding"
  return true
end
poll_decode=function()
  if not Covers.worker then return end
  local err=Covers.worker:getError()
  if err then
    local j=Covers.decode_job
    if j then Covers.state[j.key]="disk" end
    Covers.worker=nil;Covers.decode_job=nil;Covers.worker_disabled=true
    U.log("cover decoder fallback:",err)
    return
  end
  local msg=Covers.res:pop()
  if not msg then return end
  local j=Covers.decode_job;Covers.decode_job=nil
  if not j or j.generation~=(Covers.generation or 0) then
    if msg.image then msg.image:release() end
    return
  end
  if msg.image then
    local ok,img=pcall(love.graphics.newImage,msg.image)
    msg.image:release()
    if ok and img then
      img:setFilter("linear","linear");Covers.mem[j.key]=img;Covers.state[j.key]="ready"
      ready(j.key);touch(j.key)
    else
      failed(j.key,"GPU upload failed")
    end
  else
    failed(j.key,msg.error)
    if j.remote and j.path then love.filesystem.remove(j.path) end
  end
end

--- Devolve a imagem (ou nil enquanto carrega/sem capa). Nunca bloqueia na rede.
function Covers.get(p)
  if not p or type(p.cover) ~= "string" or p.cover == "" then return nil end
  -- A imagem em memoria tambem depende da URL; atualizacoes de capa nao ficam presas ao slug.
  local key = file_name(p)
  local img = Covers.mem[key]
  if img then touch(key); return img end
  local st = Covers.state[key]
  if st == "loading" or st=="decoding" then return nil end
  if st == "failed" and love.timer.getTime() < (Covers.retry_at[key] or 0) then return nil end

  -- capa local (caminho relativo a pasta do app)
  if not p.cover:match("^https?://") then
    if Covers.decode_budget and Covers.decode_budget<=0 then return nil end
    local abs = p.cover:sub(1, 1) == "/" and p.cover or (C.APP_DIR .. "/" .. p.cover)
    if p.cover:sub(1,1)~="/" and love.filesystem.getInfo(p.cover) then
      if async_decode(key,p.cover,nil,false) then return nil end
      return load_image(key,p.cover)
    end
    if U.file_size and U.file_size(abs) or (not U.file_size and U.read_file(abs)) then
      if async_decode(key,nil,abs,false) then return nil end
      return load_image(key,nil,abs)
    end
    failed(key, "arquivo local ausente")
    return nil
  end

  local f = file_for(p)
  if love.filesystem.getInfo(f) then
    if Covers.decode_budget and Covers.decode_budget<=0 then return nil end
    if async_decode(key,f,nil,true) then return nil end
    local cached = load_image(key, f)
    if cached then return cached end
    love.filesystem.remove(f)
    return nil
  end

  if Covers.online==false then return nil end
  Covers.state[key] = "loading"
  Fetcher.get("cover", p.cover, Covers.abs_dir .. "/" .. file_name(p), function(ok, _, reason)
    if ok then
      Covers.state[key] = "disk"
      ready(key)
    elseif reason == "cancelado" then
      Covers.state[key] = nil
    else
      failed(key, reason)
    end
  end)
  return nil
end

--- caminho absoluto da capa ja baixada (ou nil)
function Covers.disk_file(p)
  if not p or not p.cover or p.cover == "" then return nil end
  if not p.cover:match("^https?://") then
    local abs = p.cover:sub(1, 1) == "/" and p.cover or (C.APP_DIR .. "/" .. p.cover)
    return U.file_size(abs) and abs or nil
  end
  if love.filesystem.getInfo(file_for(p)) then return Covers.abs_dir .. "/" .. file_name(p) end
  return nil
end

--- garante a capa em disco e chama cb(caminho ou nil)
function Covers.fetch_file(p, cb)
  local f = Covers.disk_file(p)
  if f or not p or not p.cover or not p.cover:match("^https?://") then cb(f); return end
  Fetcher.get("cover", p.cover, Covers.abs_dir .. "/" .. file_name(p), function(ok)
    if ok then Covers.state[file_name(p)] = "disk" end
    cb(ok and Covers.disk_file(p) or nil)
  end)
end

function Covers.is_loading(p)
  return p and p.cover and (Covers.state[file_name(p)] == "loading" or Covers.state[file_name(p)]=="decoding")
end

--- Ao trocar de catalogo/tela: libera pedidos pendentes
function Covers.reset_pending()
  Covers.focus_owner, Covers.focus_token = nil, nil
  Fetcher.drop_covers()
  -- Os callbacks dos pedidos cancelados limpam o estado; manter o download ativo.
end

-- A fila de tela deve seguir a posicao atual, nao as paginas ja abandonadas.
-- Preserva o download em andamento e o cache; cancela apenas pedidos visuais na fila.
function Covers.focus_view(owner, token, selected)
  if Covers.focus_owner == owner and Covers.focus_token == token then return false end
  Fetcher.drop_covers()
  Covers.focus_owner, Covers.focus_token = owner, token
  if selected and not selected.builtin then Covers.get(selected) end
  return true
end

--- Apaga as capas baixadas (serao baixadas de novo quando aparecerem)
function Covers.clear_disk()
  Covers.generation=(Covers.generation or 0)+1
  for _, f in ipairs(love.filesystem.getDirectoryItems(Covers.dir)) do
    love.filesystem.remove(Covers.dir .. "/" .. f)
  end
  for k, img in pairs(Covers.mem) do if img.release then img:release() end end
  Covers.mem, Covers.order, Covers.state, Covers.retry_at, Covers.failures = {}, {}, {}, {}, {}
end

-- ---------------------------------------------------------------------------
-- Baixar todas as capas do catalogo (Configuracoes > Armazenamento)
-- Uma capa por vez, na mesma fila das capas da tela (tipo proprio, para que a
-- troca de tela nao cancele o lote). So capas da internet que ainda nao estao
-- no console. Cancelar: termina a capa em andamento e para.
Covers.bulk = nil

--- ports do catalogo com capa da internet que ainda nao foi baixada
function Covers.missing(ports)
  local list = {}
  for _, p in ipairs(ports or {}) do
    if p.cover and p.cover:match("^https?://") and not Covers.disk_file(p) then list[#list + 1] = p end
  end
  return list
end

--- inicia o lote. on_done(job) ao terminar ou cancelar
function Covers.bulk_start(ports, on_done)
  if Covers.bulk then return false end
  local list = Covers.missing(ports)
  local job = { list = list, total = #list, i = 0, ok = 0, failed = 0, cancel = false, on_done = on_done }
  Covers.bulk = job
  local function step()
    if job.cancel or job.i >= job.total then
      Covers.bulk = nil
      job.finished = true
      U.log("capas: lote terminado", job.ok, "ok,", job.failed, "falhas de", job.total, job.cancel and "(cancelado)" or "")
      if job.on_done then pcall(job.on_done, job) end
      return
    end
    job.i = job.i + 1
    local p = job.list[job.i]
    job.cur = p
    if Covers.disk_file(p) then job.ok = job.ok + 1; return step() end
    Fetcher.get("cover_all", p.cover, Covers.abs_dir .. "/" .. file_name(p), function(ok)
      if ok then
        job.ok = job.ok + 1
        if Covers.state[file_name(p)] ~= "ready" then Covers.state[file_name(p)] = "disk" end
      else
        job.failed = job.failed + 1
      end
      step()
    end)
  end
  step()
  return true
end

function Covers.bulk_cancel()
  if Covers.bulk then Covers.bulk.cancel = true end
end

--- Tentar de novo capas que falharam (ex.: depois de reconectar)
function Covers.retry_failed()
  for k, v in pairs(Covers.state) do
    if v == "failed" then Covers.state[k], Covers.retry_at[k], Covers.failures[k] = nil, nil, nil end
  end
end

return Covers
