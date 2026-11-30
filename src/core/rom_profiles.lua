-- User-provided EASYROMS directory inventory. Presence is not a performance guarantee.
local L=require("lib.i18n").L
local P={}
local folders={}
for id in ([[
3do advision alg amiga amigacd32 amstradcpc apple2 arcade arduboy astrocde
atari2600 atari5200 atari7800 atari800 atarijaguar atarilynx atarist atarixegs atomiswave
bbcmicro c128 c16 c64 cavestory channelf coco3 coleco cps1 cps2 cps3
daphne doom dos dragon32 dreamcast easyrpg enterprise famicom fds gameandwatch
gamegear gametank gb gba gbc genesis gx4000 intellivision j2me lowresnx
mame mame2003 mastersystem megadrive megaduck msumd msx msx2 mv n64 n64dd naomi nds
neogeo neogeocd nes ngp ngpc odyssey2 openbor palm pc98 pcengine pcenginecd pcfx
pico pico-8 piece pokemonmini psp pspminis psx puzzlescript satellaview saturn
scummvm scv sega32x segacd sfc sg-1000 sgb snes snes-hacks snesmsu1 solarus
sufami supergrafx supervision thomson ti99 tic80 turbografx turbografxcd tvc
uzebox vectrex vic20 videopac vircon32 virtualboy vmac vmu wasm4 wolf
wonderswan wonderswancolor x1 x68000 zx81 zxspectrum
]]):gmatch("%S+") do folders[id]=true end
-- Folder spelling differences, not additional supported platforms.
local aliases={
  ["psp-minis"]="pspminis",neocd="neogeocd",sgfx="supergrafx",sg1000="sg-1000",
  ["pc-engine"]="pcengine",["pc-engine-cd"]="pcenginecd",["sega-cd"]="segacd",
  ["sega-32x"]="sega32x",["neo-geo-cd"]="neogeocd",["neo-geo"]="neogeo",
  ["wonderswan-color"]="wonderswancolor",["pokemon-mini"]="pokemonmini",
  ["game-and-watch"]="gameandwatch",fbneo="arcade",["final-burn-neo"]="arcade"
}
function P.visible(id,profile)
  if profile~="r36s" then return true end
  id=tostring(id or ""):lower()
  return folders[aliases[id] or id]==true
end
function P.label(profile)
  return profile=="r36s" and L("R36S/Variantes") or L("Outros consoles")
end
function P.choose(open)
  App.show_dialog({title=L("Selecione seu dispositivo"),kind="info",list=true,
    body=L("R36S/Variantes: Catálogo compatível com o console").."\n\n"..L("Outros consoles: catálogo completo. O desempenho depende do aparelho."),
    buttons={{label=L("R36S/Variantes"),fn=function()open("r36s")end},
      {label=L("Outros consoles"),fn=function()open("all")end},
      {label=L("CANCELAR")}},sel=1})
end
return P
