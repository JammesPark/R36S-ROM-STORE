#!/bin/bash
# =============================================================================
#  R36S ROM STORE (BETA) - launcher
#  Ports para o R36S (dArkOS / ArkOS e derivados).
#  Usa o runtime LOVE 11.5 do PortMaster, do mesmo jeito que o KMP.
# =============================================================================

XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
XDG_DATA_HOME_ORIG="$XDG_DATA_HOME"
# ambiente original do sistema (usado ao iniciar um port pelo hub)
BR_LD_SET=${LD_LIBRARY_PATH+1}; BR_LD_ORIG="$LD_LIBRARY_PATH"
BR_SDL_SET=${SDL_GAMECONTROLLERCONFIG+1}; BR_SDL_ORIG="$SDL_GAMECONTROLLERCONFIG"

SCRIPT_REAL=$(readlink -f -- "${BASH_SOURCE[0]}" 2>/dev/null || printf '%s' "${BASH_SOURCE[0]}")
SCRIPT_PARENT=$(dirname -- "$SCRIPT_REAL")
# BEGIN R36S PortMaster discovery
# Configuration and runtime trees can be separate on ROCKNIX.
R36S_OS_ID=""
if [ -r /etc/os-release ]; then
  R36S_OS_ID=$(sed -n 's/^ID=//p' /etc/os-release | head -n 1 | tr -d '"')
fi
R36S_PM_CANDIDATES=(
  /opt/system/Tools/PortMaster /opt/tools/PortMaster
  "$XDG_DATA_HOME/PortMaster" "$SCRIPT_PARENT/PortMaster"
  /roms/ports/PortMaster /roms2/ports/PortMaster
  /storage/roms/ports/PortMaster /storage/roms2/ports/PortMaster
)
case "${R36S_OS_ID,,}" in
  rocknix)
    R36S_PM_CANDIDATES+=("/storage/.config/PortMaster" "/usr/config/PortMaster")
    ;;
esac
r36s_find_pm_control() {
  local d
  for d in "$@"; do
    if [ -f "$d/control.txt" ] && [ -r "$d/control.txt" ]; then
      printf '%s\n' "$d"; return 0
    fi
  done
  return 1
}
r36s_find_pm_runtime() {
  local d
  for d in "$@"; do
    if [ -f "$d/runtimes/love_11.5/love.txt" ] && [ -r "$d/runtimes/love_11.5/love.txt" ]; then
      printf '%s\n' "$d"; return 0
    fi
  done
  return 1
}
R36S_PM_CONTROL=$(r36s_find_pm_control "${R36S_PM_CANDIDATES[@]}") || R36S_PM_CONTROL=""
controlfolder=${R36S_PM_CONTROL:-/roms/ports/PortMaster}
HAS_PM=0
if [ -n "$R36S_PM_CONTROL" ]; then
  if source "$R36S_PM_CONTROL/control.txt"; then
    # Some firmware control scripts export a conventional alias that may
    # not exist on this device. Prefer a real runtime tree when available.
    case "${CFW_NAME:-$R36S_OS_ID}" in
      ROCKNIX|Rocknix|rocknix)
        pm_runtime=$(r36s_find_pm_runtime "$controlfolder" "${R36S_PM_CANDIDATES[@]}") || pm_runtime=""
        [ -n "$pm_runtime" ] && controlfolder="$pm_runtime"
        ;;
    esac
    [ -f "${controlfolder}/mod_${CFW_NAME}.txt" ] && source "${controlfolder}/mod_${CFW_NAME}.txt"
    if [ "$controlfolder" != "$R36S_PM_CONTROL" ] && [ ! -f "${controlfolder}/mod_${CFW_NAME}.txt" ] && [ -f "$R36S_PM_CONTROL/mod_${CFW_NAME}.txt" ]; then
      source "$R36S_PM_CONTROL/mod_${CFW_NAME}.txt"
    fi
    if declare -F get_controls >/dev/null; then get_controls; fi
    HAS_PM=1
  fi
fi
# END R36S PortMaster discovery

# A loja usa o mesmo cartao onde o launcher foi realmente colocado.
# PortMaster pode indicar outro cartao em control.txt; nao confundir essa opcao
# com o local onde a propria loja esta instalada.
directory=${directory:-roms}
SCRIPT_REAL=$(readlink -f -- "${BASH_SOURCE[0]}" 2>/dev/null || true)
SCRIPT_PARENT=$(dirname -- "$SCRIPT_REAL")
if [ -n "$SCRIPT_REAL" ] && [ -d "$SCRIPT_PARENT/r36sromstore" ]; then
  PORTSD="$SCRIPT_PARENT"
else
  PORTSD="/$directory/ports"
fi
GAMEDIR="$PORTSD/r36sromstore"
CONFDIR="$GAMEDIR/conf"
[ -f "$GAMEDIR/game.love" ] && [ ! -L "$GAMEDIR" ] || { echo "Instale o pacote completo em r36sromstore."; exit 1; }
# Preserva a identidade de salvamento LÖVE e migra dados sem sobrescrever.
LEGACY="$PORTSD/r36sromsstore"
if [ -d "$LEGACY" ] && [ ! -L "$LEGACY" ] && [ ! -e "$GAMEDIR/.legacy_migrated_v2" ]; then
  python3 "$GAMEDIR/bin/migrate_userdata.py" "$LEGACY" "$GAMEDIR" || exit 1
fi
mkdir -p "$CONFDIR" "$GAMEDIR/tmp"
cd "$GAMEDIR" || exit 1

> "$GAMEDIR/log.txt" && exec > >(tee "$GAMEDIR/log.txt") 2>&1
echo "[launcher] R36S ROM STORE BETA - $(date)"
echo "[launcher] GAMEDIR=$GAMEDIR  PortMaster=$HAS_PM ($controlfolder)"
echo "[launcher] runtime discovery v2; OS=$R36S_OS_ID; control=${R36S_PM_CONTROL:-not-found}"
for pm_dir in "${R36S_PM_CANDIDATES[@]}"; do
  [ -d "$pm_dir" ] || continue
  echo "[launcher] PM candidate: $pm_dir"
  [ ! -f "$pm_dir/runtimes/love_11.5/love.txt" ] || echo "[launcher] LÖVE descriptor: $pm_dir/runtimes/love_11.5/love.txt"
done
# Prefer PortMaster firmware metadata, then standard os-release; no required .OS.
if [ -z "${CFW_NAME:-}" ] && [ -r /etc/os-release ]; then
  CFW_NAME=$(sed -n 's/^ID=//p' /etc/os-release | head -n 1 | tr -d '"')
fi
DEVICE_ARCH=${DEVICE_ARCH:-$(uname -m)}

# BEGIN R36S runtime compatibility
# Never install system libraries or add an empty/current-directory search path.
r36s_add_libpath() {
  [ -n "$1" ] && [ -d "$1" ] || return 0
  case "$1" in *:*) return 0 ;; esac
  case ":$R36S_LIBPATH:" in *":$1:"*) return 0 ;; esac
  R36S_LIBPATH="$R36S_LIBPATH${R36S_LIBPATH:+:}$1"
}
r36s_add_existing_paths() {
  local rest="$1" item
  while [ -n "$rest" ]; do
    item="${rest%%:*}"
    case "$item" in /*) r36s_add_libpath "$item" ;; esac
    case "$rest" in *:*) rest="${rest#*:}" ;; *) break ;; esac
  done
}
r36s_probe_love() {
  local binary="$1" paths="$2" report rc
  [ -f "$binary" ] && [ -x "$binary" ] || { echo "[runtime] Not executable: $binary"; return 1; }
  if command -v ldd >/dev/null 2>&1; then
    report=$(LD_LIBRARY_PATH="$paths" ldd "$binary" 2>&1)
    printf '[runtime] ldd %s:\n%s\n' "$binary" "$report"
    # Skip an impossible primary probe on the affected firmware only.
    case "${CFW_NAME:-}:${3:-}" in
      AmberELEC:primary|AmberElec:primary|amberelec:primary)
        if printf '%s\n' "$report" | grep -Eq '^[[:space:]]*libtheoradec\.so\.1[[:space:]]*=>[[:space:]]*not found[[:space:]]*$'; then
          echo "[runtime] Skipping failed version probe: codec missing (ldd)"
          return 1
        fi ;;
    esac
  fi
  if command -v timeout >/dev/null 2>&1; then
    report=$(LD_LIBRARY_PATH="$paths" timeout 10 "$binary" --version 2>&1); rc=$?
  else
    report=$(LD_LIBRARY_PATH="$paths" "$binary" --version 2>&1); rc=$?
  fi
  printf '[runtime] Version probe rc=%s: %s\n' "$rc" "$report"
  [ "$rc" -eq 0 ] && printf '%s\n' "$report" | grep -Eq '(^|[^0-9])11\.5([^0-9.]|$)'
}
r36s_check_compat() {
  local dir="$1" expected name actual
  [ -r "$dir/SHA256SUMS.txt" ] && command -v sha256sum >/dev/null 2>&1 || return 1
  for name in libtheoradec.so.1 libogg.so.0; do
    [ -f "$dir/$name" ] && [ ! -L "$dir/$name" ] || return 1
    expected=$(awk -v n="$name" '$2==n { print $1 }' "$dir/SHA256SUMS.txt")
    [[ "$expected" =~ ^[a-fA-F0-9]{64}$ ]] || return 1
    actual=$(sha256sum "$dir/$name") || return 1
    [ "${actual%% *}" = "$expected" ] || return 1
  done
}
r36s_select_love() {
  local system_love runtime_dir arch pm_paths probe_kind=other
  R36S_LOVE_BINARY=""
  R36S_LIBPATH=""
  arch="${DEVICE_ARCH:-$(uname -m)}"
  case "$arch" in arm64) arch=aarch64 ;; esac
  echo "[runtime] Firmware=${CFW_NAME:-unknown} Arch=$arch GLIBC=${CFW_GLIBC:-unknown}"
  # ROCKNIX may have a separate configuration root. Never execute a
  # random binary from a recursive search; only known PortMaster descriptors.
  local runtime_root="$controlfolder"
  case "${CFW_NAME,,}" in
    rocknix)
      if declare -F r36s_find_pm_runtime >/dev/null; then
        runtime_root=$(r36s_find_pm_runtime "$controlfolder" "${R36S_PM_CANDIDATES[@]}") || runtime_root="$controlfolder"
      fi ;;
  esac
  if [ "$HAS_PM" = 1 ] && [ -f "$runtime_root/runtimes/love_11.5/love.txt" ]; then
    local controlfolder="$runtime_root"
    runtime_dir="$controlfolder/runtimes/love_11.5"
    echo "[runtime] PortMaster descriptor: $runtime_dir/love.txt"
    pm_paths="${LD_LIBRARY_PATH:-}"
    unset LOVE_BINARY LOVE_RUN LOVE_GPTK
    # PortMaster sets the executable and runtime location; its documented
    # LOVE_RUN is env LD_LIBRARY_PATH=runtime:existing executable.
    if ! source "$runtime_dir/love.txt"; then
      echo "[runtime] PortMaster descriptor could not be loaded"
      unset LOVE_BINARY
    fi
    r36s_add_libpath "$runtime_dir/libs.$arch"
    r36s_add_libpath "$GAMEDIR/libs.$arch"
    r36s_add_existing_paths "$pm_paths"
    r36s_add_existing_paths "${LD_LIBRARY_PATH:-}"
    r36s_add_libpath "$controlfolder/libs.$arch"
    r36s_add_libpath "$controlfolder/libs/$arch"
    r36s_add_libpath "$controlfolder/libs"
    [ "$arch" = aarch64 ] && probe_kind=primary
    if r36s_probe_love "${LOVE_BINARY:-}" "$R36S_LIBPATH" "$probe_kind"; then
      R36S_LOVE_BINARY="$LOVE_BINARY"
      return 0
    fi
    # Private fallback is restricted to the reported firmware/architecture.
    # Do not shadow a functioning PortMaster runtime on other firmware.
    case "$CFW_NAME:$arch" in
      AmberELEC:aarch64|AmberElec:aarch64|amberelec:aarch64)
        if r36s_check_compat "$GAMEDIR/runtime-compat/aarch64"; then
          r36s_add_libpath "$GAMEDIR/runtime-compat/aarch64"
        else
          echo "[runtime] Private codec bundle missing or invalid"
        fi
        if [[ ":$R36S_LIBPATH:" == *":$GAMEDIR/runtime-compat/aarch64:"* ]] && r36s_probe_love "${LOVE_BINARY:-}" "$R36S_LIBPATH"; then
          R36S_LOVE_BINARY="$LOVE_BINARY"
          echo "[runtime] Using private AmberELEC compatibility libraries"
          return 0
        fi ;;
    esac
  fi
  # A firmware-provided LÖVE is a safe fallback only if it is 11.5 and starts.
  system_love=$(command -v love 2>/dev/null) || system_love=""
  R36S_LIBPATH=""
  r36s_add_existing_paths "$BR_LD_ORIG"
  local -a system_candidates=("$system_love")
  case "${CFW_NAME,,}" in
    rocknix) r36s_add_libpath /usr/lib/compat; system_candidates+=(/usr/bin/love /usr/local/bin/love) ;;
  esac
  for system_love in "${system_candidates[@]}"; do
    [ -n "$system_love" ] && [ -x "$system_love" ] || continue
    if r36s_probe_love "$system_love" "$R36S_LIBPATH"; then
      R36S_LOVE_BINARY="$system_love"
      LOVE_GPTK=$(basename "$system_love")
      echo "[runtime] Using firmware LÖVE 11.5"
      return 0
    fi
  done
  echo "[runtime] No working LÖVE 11.5. Update PortMaster or install the validated private package."
  return 1
}
r36s_privileged() {
  if [ "$(id -u)" = 0 ]; then "$@"
  elif command -v sudo >/dev/null 2>&1; then sudo -n "$@"
  else "$@"; fi
}
# END R36S runtime compatibility

# AmberELEC: do not race its in-memory game metadata. Prepare local artwork,
# then repair the active gamelist once the frontend has saved and stopped.
AMBER_COVER_PENDING=0
AMBER_COVER_HELPER="$GAMEDIR/bin/es_cover_amberelec.py"
case "${CFW_NAME:-}" in
  AmberELEC|AmberElec|amberelec)
    if command -v python3 >/dev/null 2>&1 && [ -f "$AMBER_COVER_HELPER" ]; then
      python3 "$AMBER_COVER_HELPER" prepare "$PORTSD" "$GAMEDIR"
      AMBER_COVER_RC=$?
      export R36SBR_AMBER_COVER_MANAGED=1
      [ "$AMBER_COVER_RC" = 10 ] && AMBER_COVER_PENDING=1
    fi ;;
esac


# Dados do app (cache do catalogo, capas, registro de instalados)
export XDG_DATA_HOME="$CONFDIR"

# Informacoes que o app usa para saber onde instalar
export R36SBR_XDG_ORIG="$XDG_DATA_HOME_ORIG"
[ -d "$controlfolder" ] && export R36SBR_PM_DIR="$controlfolder"
export R36SBR_DIR="$GAMEDIR"
export R36SBR_LD_ORIG="$BR_LD_ORIG"
if [ -n "$BR_LD_SET" ]; then export R36SBR_LD_SET=1; else export R36SBR_LD_SET=0; fi
export R36SBR_PORTS_DIR="$PORTSD"

rm -f "$CONFDIR/.restart_es"
rm -f "$CONFDIR/.run_tool"
rm -f "$CONFDIR/.run_port"
rm -f "$CONFDIR/.run_game"
rm -f "$CONFDIR/.power"
rm -f "$CONFDIR/.es_theme"
rm -f "$CONFDIR/.restart_app"

# -----------------------------------------------------------------------------
# Atualizacoes da loja (Configuracoes > Downloads e atualizacoes > Atualizacoes)
# O app grava um diario em backups/.journal:
#   state=applying -> a instalacao foi interrompida no meio: restaura o backup
#   state=pending  -> instalada; ao abrir, vira "booting"
#   state=booting  -> se o app fechar sem confirmar que abriu, restaura o backup
# So arquivos da loja ("R36S ROM STORE.sh" e r36sromstore/...) sao tocados.
# -----------------------------------------------------------------------------
UPD_J="$GAMEDIR/backups/.journal"
upd_get() { sed -n "s/^$1=//p" "$UPD_J" 2>/dev/null | head -n 1; }
upd_restore() {
  id="$1"
  case "$id" in ""|.|..|*[!A-Za-z0-9._-]*) return 1 ;; esac
  B="$GAMEDIR/backups/$id"
  [ -d "$B/files" ] || [ -f "$B/added.txt" ] || return 1
  # arquivos que a atualizacao criou
  if [ -f "$B/added.txt" ]; then
    while IFS= read -r rel; do
      case "$rel" in ""|/*|*..*) continue ;; esac
      case "$rel" in "R36S ROM STORE.sh"|r36sromstore/*) rm -f -- "$PORTSD/$rel" ;; esac
    done < "$B/added.txt"
  fi
  # arquivos antigos de volta (copia + troca por renomeacao)
  if [ -d "$B/files" ]; then
    ( cd "$B/files" && find . -type f ) | while IFS= read -r f; do
      rel="${f#./}"
      case "$rel" in *..*) continue ;; esac
      case "$rel" in "R36S ROM STORE.sh"|r36sromstore/*) ;; *) continue ;; esac
      case "$rel" in r36sromstore/conf/*|r36sromstore/backups/*|r36sromstore/update/*|r36sromstore/gravacoes/*|r36sromstore/logs/*|r36sromstore/bios/*|r36sromstore/bios_url.txt) continue ;; esac
      dst="$PORTSD/$rel"
      mkdir -p "$(dirname "$dst")"
      cp -p "$B/files/$rel" "$dst.r36sbr_restore" && mv -f "$dst.r36sbr_restore" "$dst"
      case "$rel" in *.sh|r36sromstore/bin/*) chmod +x "$dst" 2>/dev/null ;; esac
    done
  fi
  sync
  return 0
}
upd_recover() {
  UPD_ID=$(upd_get backup)
  echo "[launcher] Atualizacao: restaurando a versao anterior (backup $UPD_ID; motivo: $1)"
  if upd_restore "$UPD_ID"; then
    { echo "from=$(upd_get from)"; echo "to=$(upd_get to)"; echo "package=$(upd_get package)"; echo "reason=$1"; } > "$GAMEDIR/backups/.last_recovery"
    rm -f "$UPD_J"
    sync
    return 0
  fi
  echo "[launcher] Atualizacao: backup $UPD_ID nao encontrado; nada foi restaurado"
  mv -f "$UPD_J" "$UPD_J.invalido" 2>/dev/null
  return 1
}
# R36 Hub OS (menu de recuperacao): volta para o ultimo backup feito antes de
# uma atualizacao do hub e sai, sem abrir o app
if [ "$1" = "--restaurar-ultimo-backup" ]; then
  LAST_B=$(ls -1dt "$GAMEDIR"/backups/*/ 2>/dev/null | head -n 1)
  LAST_ID=$(basename "${LAST_B%/}" 2>/dev/null)
  if [ -n "$LAST_ID" ] && upd_restore "$LAST_ID"; then
    rm -f "$UPD_J"
    echo "Versao anterior restaurada (backup $LAST_ID)."
    exit 0
  fi
  echo "Nenhum backup de atualizacao encontrado."
  exit 1
fi

case "$(upd_get state)" in
  applying) upd_recover "instalacao interrompida" ;;
  booting) upd_recover "a versao nova nao abriu" ;;
esac
UPD_RETRY=0

# O app pode pedir para abrir uma ferramenta externa (ex.: R36S Analog Tester).
# Ela roda com o app fechado (tela e controles livres) e, ao sair dela,
# o R36S ROM STORE abre de novo, na tela de onde a ferramenta foi chamada.
# Espera limitada; nunca encerra outros processos do sistema.
wait_display_free() {
  i=0
  while [ "$i" -lt 16 ] && command -v pgrep >/dev/null 2>&1 && pgrep -x 'retroarch|retroarch32|ppsspp|PPSSPPSDL|drastic|mupen64plus|flycast|duckstation|scummvm|dosbox|dosbox-pure|openbor|amiberry|hypseus|yabasanshiro|gzdoom|lzdoom|solarus-run|fake08|pico8_64|easyrpg-player|mednafen|melonDS|desmume|love' >/dev/null 2>&1; do
    sleep 0.5; i=$((i + 1))
  done
  sleep 1
}
# OpenAL fallback only for sessions with neither a PipeWire nor PulseAudio socket.
# Keep firmware or user-provided driver choices and never modify system services.
if [ -z "${ALSOFT_DRIVERS:-}" ] && [ -d /dev/snd ]; then
  audio_runtime="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
  if [ ! -S "$audio_runtime/pipewire-0" ] && [ ! -S "$audio_runtime/pulse/native" ] && [ -z "${PULSE_SERVER:-}" ]; then
    export ALSOFT_DRIVERS="alsa,pulse,"
    echo "[launcher] Audio fallback: ALSA preferred (no session audio socket)"
  fi
fi
while true; do

  # versao recem-instalada: esta abertura precisa ser confirmada pelo app
  if [ "$(upd_get state)" = "pending" ]; then
    sed -i 's/^state=pending$/state=booting/' "$UPD_J" 2>/dev/null
    sync
  fi

  if r36s_select_love; then
    (
      export LD_LIBRARY_PATH="$R36S_LIBPATH"
      if [ -n "${sdl_controllerconfig:-}" ]; then export SDL_GAMECONTROLLERCONFIG="$sdl_controllerconfig"; fi
      # ArchR's default PM helper matches app_id against the binary basename,
      # which is not necessarily the SDL window's actual app_id.
      # Preserve the original helper for dual-screen devices and other firmwares.
      archr_pid_fullscreen=0
      fullscreen_pid=""
      case "${CFW_NAME,,}" in
        archr|arch-r)
          if [ "${DEVICE_HAS_DUAL_SCREEN:-false}" != true ] \
            && { [ -n "${SWAYSOCK:-}" ] || [[ "${UI_SERVICE:-}" == *sway* ]]; } \
            && command -v python3 >/dev/null 2>&1 && command -v swaymsg >/dev/null 2>&1 \
            && [ -f "$GAMEDIR/bin/archr_fullscreen.py" ]; then
            archr_pid_fullscreen=1
          fi ;;
      esac
      if [ "$archr_pid_fullscreen" = 1 ]; then
        # Retain the dialog-close side effect of the ArchR PortMaster helper.
        if [ "$HAS_PM" = 1 ] && [ -n "${PM_PIPE:-}" ] && [ -e "$PM_PIPE" ] \
          && declare -F PortMasterDialogExit >/dev/null; then
          PortMasterDialogExit
        fi
      elif [ "$HAS_PM" = 1 ] && declare -F pm_platform_helper >/dev/null; then
        pm_platform_helper "$R36S_LOVE_BINARY"
      fi
      # Only start the mapper after the dependency probe; clean up our own PID.
      mapper_pid=""
      if [ "$HAS_PM" = 1 ] && [ -n "${GPTOKEYB:-}" ] && [ -n "${LOVE_GPTK:-}" ]; then
        $GPTOKEYB "$LOVE_GPTK" &
        mapper_pid=$!
      fi
      trap 'if [ -n "$fullscreen_pid" ]; then kill "$fullscreen_pid" 2>/dev/null || :; wait "$fullscreen_pid" 2>/dev/null || :; fi; if [ -n "$mapper_pid" ]; then kill "$mapper_pid" 2>/dev/null || :; wait "$mapper_pid" 2>/dev/null || :; fi' EXIT
      if [ "$archr_pid_fullscreen" = 1 ]; then
        "$R36S_LOVE_BINARY" "$GAMEDIR/game.love" <&0 &
        love_pid=$!
        # Use the firmware's own Python and swaymsg library environment.
        (
          if [ -n "$BR_LD_SET" ]; then export LD_LIBRARY_PATH="$BR_LD_ORIG"; else unset LD_LIBRARY_PATH; fi
          exec python3 "$GAMEDIR/bin/archr_fullscreen.py" "$love_pid"
        ) &
        fullscreen_pid=$!
        wait "$love_pid"
      else
        "$R36S_LOVE_BINARY" "$GAMEDIR/game.love"
      fi
    )
    LOVE_RC=$?
    if [ "$HAS_PM" = 1 ] && declare -F pm_finish >/dev/null; then pm_finish; fi
  else
    LOVE_RC=127
  fi


  # O app fechou com erro (ex.: travou sem conseguir gravar o proprio registro):
  # guarda uma copia do log desta execucao em r36sromstore/logs/
  if [ -n "$LOVE_RC" ] && [ "$LOVE_RC" != "0" ]; then
    mkdir -p "$GAMEDIR/logs"
    LOGF="$GAMEDIR/logs/erro_$(date +%Y%m%d_%H%M%S)_saida.txt"
    { echo "R36S ROM STORE - o aplicativo fechou com o codigo $LOVE_RC"; echo "Data: $(date)"; echo "Sistema: $CFW_NAME  Arquitetura: $DEVICE_ARCH";
      if [ "$LOVE_RC" = 137 ]; then
        echo "SIGKILL (137): external termination; out-of-memory is not confirmed."
        echo "Memory snapshot after exit:"
        grep -E "^(MemTotal|MemAvailable|MemFree|SwapTotal|SwapFree):" /proc/meminfo 2>/dev/null || :
        echo "Kernel OOM counter (system-wide, not proof for this process):"
        grep "^oom_kill " /proc/vmstat 2>/dev/null || :
      fi
      echo "============================================================"; tail -n 200 "$GAMEDIR/log.txt"; } > "$LOGF" 2>/dev/null
    sed -i -E 's/(PASS |[Ss]enha[ =:]+|[Pp]assword[ =:]+|psk[ =:]+)[^ ]+/\1******/g' "$LOGF" 2>/dev/null
    echo "[launcher] Registro do erro salvo em $LOGF"
  fi
  LAST_LOVE_RC="${LOVE_RC:-0}"
  LOVE_RC=""

  # o app nao confirmou que a versao nova abriu: volta para a anterior e abre de novo
  if [ "$(upd_get state)" = "booting" ]; then
    if upd_recover "a versao nova fechou antes de abrir" && [ "$UPD_RETRY" = "0" ]; then
      UPD_RETRY=1
      continue
    fi
  fi

  # o app pediu para reiniciar (ex.: depois de instalar uma atualizacao)
  if [ -f "$CONFDIR/.restart_app" ]; then
    rm -f "$CONFDIR/.restart_app"
    echo "[launcher] Reiniciando o R36S ROM STORE"
    continue
  fi

  # o app pediu para abrir um jogo da Biblioteca (emuladores). Linha 1: sistema
  # (para voltar ao mesmo lugar); linha 2: o comando do es_systems.cfg ja com
  # %ROM%/%EMULATOR%/%CORE% preenchidos pelo app (igual ao EmulationStation).
  if [ -f "$CONFDIR/.run_game" ]; then
    GAME_SYS=$(sed -n 1p "$CONFDIR/.run_game" 2>/dev/null | tr -cd 'A-Za-z0-9_-')
    GAME_CMD=$(sed -n 2p "$CONFDIR/.run_game" 2>/dev/null)
    rm -f "$CONFDIR/.run_game"
    if [ -n "$GAME_CMD" ]; then
      echo "[launcher] Abrindo jogo ($GAME_SYS): $GAME_CMD"
      sync
      (
        cd "${HOME:-/home/ark}" 2>/dev/null || cd /
        unset R36SBR_DIR R36SBR_PORTS_DIR R36SBR_PM_DIR R36SBR_XDG_ORIG R36SBR_RETURN
        export XDG_DATA_HOME="$XDG_DATA_HOME_ORIG"
        if [ -n "$BR_LD_SET" ]; then export LD_LIBRARY_PATH="$BR_LD_ORIG"; else unset LD_LIBRARY_PATH; fi
        if [ -n "$BR_SDL_SET" ]; then export SDL_GAMECONTROLLERCONFIG="$BR_SDL_ORIG"; else unset SDL_GAMECONTROLLERCONFIG; fi
        bash -c "$GAME_CMD"
      )
      GAME_RC=$?
      echo "[launcher] Jogo encerrado (codigo $GAME_RC); voltando ao R36S ROM STORE"
      wait_display_free
      export R36SBR_RETURN="game|$GAME_SYS"
    fi
    continue
  fi

  # o app pediu para iniciar um port (Detalhes do port > INICIAR). So um script
  # .sh que existe na raiz da pasta de ports; roda com o ambiente original do
  # sistema e, ao sair do jogo, o R36S ROM STORE abre de novo na pagina do port.
  if [ -f "$CONFDIR/.run_port" ]; then
    PORT_REQ=$(head -n 1 "$CONFDIR/.run_port" 2>/dev/null)
    rm -f "$CONFDIR/.run_port"
    PORT_SH=${PORT_REQ%%|*}
    PORT_META=${PORT_REQ#*|}
    PORT_ID=$(printf '%s' "${PORT_META%%|*}" | tr -cd 'A-Za-z0-9_-')
    PORTS_ROOT="/$directory/ports"
    # terceiro campo: somente SD1 ou SD2, sem aceitar caminhos arbitrarios
    case "${PORT_META#*|}" in
      sd1) PORTS_ROOT="/roms/ports" ;;
      sd2) PORTS_ROOT="/roms2/ports" ;;
    esac
    case "$PORT_SH" in
      ""|*/*|*..*) PORT_SH="" ;;
      *.sh|*.SH) ;;
      *) PORT_SH="" ;;
    esac
    if [ -n "$PORT_SH" ] && [ -f "$PORTS_ROOT/$PORT_SH" ]; then
      echo "[launcher] Iniciando port: $PORT_SH"
      sync
      (
        cd "$PORTS_ROOT" || exit 1
        unset R36SBR_DIR R36SBR_PORTS_DIR R36SBR_PM_DIR R36SBR_XDG_ORIG R36SBR_RETURN
        export XDG_DATA_HOME="$XDG_DATA_HOME_ORIG"
        if [ -n "$BR_LD_SET" ]; then export LD_LIBRARY_PATH="$BR_LD_ORIG"; else unset LD_LIBRARY_PATH; fi
        if [ -n "$BR_SDL_SET" ]; then export SDL_GAMECONTROLLERCONFIG="$BR_SDL_ORIG"; else unset SDL_GAMECONTROLLERCONFIG; fi
        bash "./$PORT_SH"
      )
      PORT_RC=$?
      echo "[launcher] Port encerrado (codigo $PORT_RC); voltando ao R36S ROM STORE"
      wait_display_free
      export R36SBR_RETURN="port|$PORT_ID"
    else
      echo "[launcher] Pedido de port ignorado (script invalido): $PORT_REQ"
    fi
    continue
  fi

  [ -f "$CONFDIR/.run_tool" ] || break
  TOOL_REQ=$(head -n 1 "$CONFDIR/.run_tool" 2>/dev/null)
  rm -f "$CONFDIR/.run_tool"
  TOOL_ID=${TOOL_REQ%%|*}
  case "$TOOL_ID" in
    analog_tester) TOOL_SH="$GAMEDIR/tools/R36S_Analog_Tester.sh" ;;
    *) TOOL_SH="" ;;
  esac
  [ -n "$TOOL_SH" ] && [ -f "$TOOL_SH" ] || break
  echo "[launcher] Abrindo ferramenta: $TOOL_ID"
  bash "$TOOL_SH"
  echo "[launcher] Ferramenta encerrada; voltando ao R36S ROM STORE"
  export R36SBR_RETURN="$TOOL_REQ"
done

# AmberELEC uses emustation.service, not emulationstation.service.
# Only repair on successful normal exit, never during a power/theme request.
# The transient unit survives the frontend stopping its own child launcher.
if [ "$AMBER_COVER_PENDING" = 1 ] && [ "${LAST_LOVE_RC:-1}" = 0 ] \
    && [ "$R36HUBOS" != 1 ] && [ ! -f "$CONFDIR/.power" ] && [ ! -f "$CONFDIR/.es_theme" ]; then
  if command -v systemd-run >/dev/null 2>&1 && systemctl is-active --quiet emustation.service \
      && r36s_privileged systemd-run --no-block --collect --unit="r36s-rom-cover-$" \
          "$(command -v python3)" "$AMBER_COVER_HELPER" repair "$PORTSD" "$GAMEDIR"; then
    echo "[es-cover] One-time frontend reload scheduled for metadata repair"
    rm -f "$CONFDIR/.restart_es"
  else
    echo "[es-cover] Could not start detached repair; no frontend stopped"
  fi
fi

# R36 Hub OS: nao ha EmulationStation para reiniciar (a interface e o proprio hub)
if [ "$R36HUBOS" = "1" ]; then rm -f "$CONFDIR/.restart_es" "$CONFDIR/.es_theme"; fi

# O app pede para reiniciar o EmulationStation (para a lista de Ports atualizar)
if [ -f "$CONFDIR/.restart_es" ] && [ ! -f "$CONFDIR/.power" ]; then
  rm -f "$CONFDIR/.restart_es"
  # Loja de Temas pediu para ativar um tema: o ThemeSet do es_settings.cfg (o mesmo
  # que o menu do EmulationStation grava) so e trocado com o EmulationStation parado,
  # porque ele guarda as configuracoes na memoria. Backup antes; se a troca nao
  # conferir, o arquivo original volta.
  THEME_REQ=""
  if [ -f "$CONFDIR/.es_theme" ]; then
    THEME_REQ=$(head -n 1 "$CONFDIR/.es_theme" | tr -cd 'A-Za-z0-9._-')
    rm -f "$CONFDIR/.es_theme"
    # so um tema que existe numa pasta de temas do EmulationStation
    THEME_OK=""
    for TD in /etc/emulationstation/themes "${HOME:-/home/ark}/.emulationstation/themes" "/$directory/themes"; do
      [ -n "$THEME_REQ" ] && [ -d "$TD/$THEME_REQ" ] && THEME_OK=1
    done
    [ -n "$THEME_OK" ] || THEME_REQ=""
  fi
  echo "[launcher] Reiniciando EmulationStation... ${THEME_REQ:+(tema: $THEME_REQ)}"
  sync
  if [ -n "$THEME_REQ" ]; then
    # A troca precisa do EmulationStation parado, mas este launcher e filho dele:
    # um "systemctl stop" aqui mataria o proprio launcher (e o EmulationStation
    # nao voltaria). Por isso a troca roda numa unidade separada do systemd.
    ESCFG="${HOME:-/home/ark}/.emulationstation/es_settings.cfg"
    [ -f "$ESCFG" ] || ESCFG="/home/ark/.emulationstation/es_settings.cfg"
    APPLY="$GAMEDIR/bin/es_theme_apply.sh"
    if command -v systemd-run >/dev/null 2>&1 && [ -f "$APPLY" ] \
        && r36s_privileged systemd-run --no-block --collect --unit="r36sbr-es-theme-$$" \
             /bin/bash "$APPLY" "$THEME_REQ" "$ESCFG" "$CONFDIR" >/dev/null 2>&1; then
      echo "[launcher] Tema sendo aplicado fora do EmulationStation (systemd-run)"
    else
      # sem systemd-run/sudo: so reinicia, sem trocar o tema (nada fica parado)
      echo "[launcher] systemd-run indisponivel: tema NAO aplicado; reiniciando o EmulationStation"
      ( sleep 1; r36s_privileged systemctl restart emulationstation ) &
    fi
  else
    ( sleep 1; r36s_privileged systemctl restart emulationstation ) &
  fi
fi

# O app pede para desligar ou reiniciar o console (Sair -> Desligar/Reiniciar console).
# So acontece depois que o app fechou; grava o cartao antes.
if [ -f "$CONFDIR/.power" ]; then
  POWER_REQ=$(head -n 1 "$CONFDIR/.power" 2>/dev/null)
  rm -f "$CONFDIR/.power" "$CONFDIR/.restart_es"
  case "$POWER_REQ" in
    poweroff|reboot)
      echo "[launcher] Pedido do app: $POWER_REQ"
      sync
      sleep 1
      r36s_privileged systemctl "$POWER_REQ" 2>/dev/null \
        || r36s_privileged "$POWER_REQ"
      ;;
  esac
fi

# codigo de saida do app (o supervisor do R36 Hub OS usa para detectar falhas)
exit "${LAST_LOVE_RC:-0}"
