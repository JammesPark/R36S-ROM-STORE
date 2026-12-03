-- =============================================================================
--  R36S ROM STORE - thread de downloads pequenos (catalogo e capas)
--  Recebe pedidos pelo canal "hub_fetch_req" e responde em "hub_fetch_res".
--  Pedido: { id=, url=, out=, kind="catalog"|"cover", part=BYTES (opcional) }
-- =============================================================================
require("love.timer")

local fetch_sh, channel = ...
channel = channel or "hub_fetch"
local REQ = love.thread.getChannel(channel .. "_req")
local RES = love.thread.getChannel(channel .. "_res")

local function shq(s) return "'" .. tostring(s or ""):gsub("'", "'\\''") .. "'" end

local function fsize(p)
  local f = io.open(p, "rb")
  if not f then return 0 end
  local s = f:seek("end")
  f:close()
  return s or 0
end

local function read_head(p, n)
  local f = io.open(p, "rb")
  if not f then return "" end
  local s = f:read(n) or ""
  f:close()
  return s
end

-- LuaJIT builds differ in os.execute return conventions. Read an explicit
-- numeric shell status instead of interpreting a boolean or wait status.
local function run_status(cmd)
  local pipe = io.popen(cmd .. "; printf '\\n%d\\n' \"$?\"")
  if not pipe then return 1 end
  local data = pipe:read("*a") or ""
  pipe:close()
  return tonumber(data:match("(%d+)%s*$")) or 1
end
local reasons = { [0]="ok",[5]="proxy DNS",[6]="DNS",[7]="connection",[18]="partial",[22]="HTTP",[23]="write",[28]="timeout",[35]="TLS",[52]="empty reply",[56]="receive",[60]="certificate",[63]="size limit",[77]="CA certificate",[127]="curl unavailable" }
local function describe(rc) return "rc=" .. tostring(rc) .. (reasons[rc] and " (" .. reasons[rc] .. ")" or "") end

while true do
  local req = REQ:demand()
  if type(req) == "table" and req.t == "quit" then break end
  if type(req) == "table" and req.url and req.out then
    local t0 = love.timer.getTime()
    local attempts = {}
    local tmp = req.out .. ".tmp"
    local rcf = req.out .. ".rc"
    local pidf = req.out .. ".pid"
    os.remove(tmp); os.remove(rcf)
    local maxt = req.kind == "catalog" and 25 or 30
    local rc
    if req.kind == "own_catalog" then
      -- Same endpoint, normal then IPv4; never relax HTTPS/certificate checks.
      for _, v4 in ipairs({false, true}) do
        os.remove(tmp)
        local status = run_status("sh " .. shq(fetch_sh) .. " system-curl " .. (v4 and "-4 " or "")
          .. "--proto '=https' --proto-redir '=https' -fsSL --connect-timeout 8 --max-time 25 --max-filesize 4194304 -o "
          .. shq(tmp) .. " -- " .. shq(req.url))
        rc = status
        if rc == 0 and fsize(tmp) == 0 then rc = 52 end
        attempts[#attempts+1] = (v4 and "IPv4" or "auto") .. ": " .. describe(rc)
        if rc == 0 and fsize(tmp) > 0 then break end
        if rc == 22 or rc == 35 or rc == 51 or rc == 53 or rc == 54 or rc == 58 or rc == 59 or rc == 60 or rc == 63 or rc == 77 or rc == 83 or rc == 90 or rc == 91 or rc == 127 then break end
      end
    elseif (req.kind == "cover" or req.kind == "cover_all")
        and req.url:match("^https://r36s%-roms%-covers%.james%-spanico%.workers%.dev/") then
      -- Uma tentativa curta por capa; retry com intervalo no cache.
      local status = run_status("sh " .. shq(fetch_sh) .. " system-curl --proto '=https' --proto-redir '=https' -fsSL --connect-timeout 5 --max-time 12 --max-filesize 2097152 -o "
        .. shq(tmp) .. " " .. shq(req.url))
      rc = status
    elseif req.kind == "theme_revision" then
      local ok = run_status("sh " .. shq(fetch_sh) .. " system-curl --proto '=https' --proto-redir '=https' -fsSL --connect-timeout 8 --max-time 20 --max-filesize 1048576 -H 'Accept: application/vnd.github+json' -o "
        .. shq(tmp) .. " " .. shq(req.url))
      rc = ok
    elseif req.kind == "ota_feed" then
      local ok = run_status("sh " .. shq(fetch_sh) .. " system-curl --proto '=https' --proto-redir '=https' -fsSL --max-time 30 --max-filesize 262144 -o "
        .. shq(tmp) .. " " .. shq(req.url))
      rc = ok
    elseif req.part then
      -- so o comeco do arquivo (manifesto de um pacote .zip)
      local ok = run_status("sh " .. shq(fetch_sh) .. " part " .. shq(req.url) .. " " .. shq(tmp) .. " "
        .. math.floor(tonumber(req.part) or 262144) .. " >/dev/null 2>&1")
      rc = ok
    else
      local status = run_status("sh " .. shq(fetch_sh) .. " get " .. shq(req.url) .. " " .. shq(tmp) .. " "
        .. shq(pidf) .. " " .. shq(rcf) .. " " .. maxt .. " >/dev/null 2>&1")
      local rcs = read_head(rcf, 16)
      rc = tonumber(rcs:match("^%s*(%d+)%s*$")) or status
    end
    os.remove(rcf); os.remove(pidf)
    local size = fsize(tmp)
    local okres = (rc == 0 and size > 0)
    local reason = okres and "" or (#attempts > 0 and table.concat(attempts, " / ") or describe(rc))
    if okres and (req.kind == "cover" or req.kind == "cover_all") then
      local h = read_head(tmp, 12)
      local is_png = h:sub(1, 8) == "\137PNG\r\n\26\n"
      local is_jpg = h:sub(1, 3) == "\255\216\255"
      if not (is_png or is_jpg) then okres = false; reason = "nao e imagem" end
    end
    if okres then
      if not os.rename(tmp, req.out) then okres = false; reason = "falha ao salvar"; os.remove(tmp) end
    else
      os.remove(tmp)
    end
    RES:push({ id = req.id, kind = req.kind, ok = okres, out = req.out, reason = reason, https = req.url:match("^https://") ~= nil, secs = math.floor(love.timer.getTime()-t0) })
  end
end
