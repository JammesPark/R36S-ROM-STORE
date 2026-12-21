-- =============================================================================
--  Tela de abertura: logo, nome, slogan, BETA e carregamento REAL
--  Cada etapa da inicializacao roda em um quadro; a barra mostra quantas
--  etapas ja terminaram (nada de porcentagem inventada ou espera artificial).
-- =============================================================================
local L = require("lib.i18n").L
local T = require("ui.theme")
local G = require("ui.gfx")
local C = require("config")
local lg = love.graphics

local S = {}
local SLOGAN = "Your ROMs. Your Console. Your Adventure."

function S:enter(p)
  self.steps = p.steps or {}
  self.i = 0
  self.completed = 0
  self.msg = L("Iniciando...")
  self.done = false
  self.pending = false
  self.running = false
  self.generation = (self.generation or 0) + 1
  self.drawn = false
  self.on_done = p.on_done
end

function S:update()
  if self.done or self.running or not self.drawn then return end
  -- Publish the next stage label and render it BEFORE synchronous work.
  -- Fast stages run directly; long CPU stages explicitly opt into slicing.
  if not self.pending then
    self.i=self.i+1
    local st=self.steps[self.i]
    if not st then
      self.done=true
      if self.on_done then self.on_done() end
      return
    end
    self.msg=st[1]
    self.pending=true
    self.drawn=false
    return
  end
  local st=self.steps[self.i]
  local started=love.timer.getTime()
  local idx=self.i
  if st then
      require("lib.util").log("boot: start",idx,st[1])
      local generation=self.generation
      local function finish(ok,e)
        if generation~=self.generation then return end
        self.running=false
        self.pending=false
        self.completed=idx
        require("lib.util").log("boot:",idx,string.format("%.0f ms",(love.timer.getTime()-started)*1000))
        if not ok then print("[r36sbr] etapa de inicializacao falhou: " .. tostring(st[1]) .. ": " .. tostring(e)) end
      end
      if st.cooperative then
        self.running=true
        -- Reuse the boot budget (40 ms) from love.update. Only one job,
        -- no per-record sleep, and no menu until the whole stage finishes.
        require("core.frame_jobs").start(st[2],finish)
      else
        finish(pcall(st[2]))
      end
  end
end

function S:draw()
  self.drawn = true
  -- logo centralizada
  local img_w, img_h = 252, 170
  local lx = (T.W - img_w) / 2
  G.logo(lx, 70, "splash")
  G.text(T.f.pix16, "R36S ROM STORE", 0, 249, T.c.text, "center", T.W)
  G.text(T.f.body, C.EDITION == "Experimental" and "— EXPERIMENTAL —" or "— BETA —", 0, 275, T.c.accent, "center", T.W)
  G.text(T.f.body, SLOGAN, 0, 298, T.c.accent2, "center", T.W)
  local tag = C.VERSION
  local tw = T.f.pix8:getWidth(tag) + 12
  G.tag(tag, (T.W - tw) / 2, 322, T.c.accent, T.c.bg0, T.f.pix8)
  -- barra de carregamento (etapas concluidas / total)
  local n = math.max(1, #self.steps)
  local frac = math.min(1, math.max(0, (self.completed or 0)) / n)
  G.progress(170, 372, T.W - 340, 10, frac, T.c.accent)
  G.text(T.f.small, self.msg or "", 0, 392, T.c.dim, "center", T.W)
end

function S:action() end   -- nada a fazer durante o carregamento

return S
