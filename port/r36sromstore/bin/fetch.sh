#!/bin/sh
# R36S ROM STORE - auxiliar de download (curl com fallback para wget)
#
# Uso:
#   fetch.sh get  URL SAIDA ARQ_PID ARQ_RC [MAX_SEGUNDOS]
#       Baixa URL para SAIDA. Grava o PID do processo de download em ARQ_PID
#       (para permitir cancelar) e o codigo de saida final em ARQ_RC.
#       Tenta retomar (-C -) em quedas de conexao, ate 3 tentativas.
#   fetch.sh head URL
#       Imprime o tamanho (Content-Length) final do arquivo, se o servidor informar.
#   fetch.sh part URL SAIDA BYTES
#       Baixa so o comeco do arquivo (os primeiros BYTES), para ler o manifesto
#       de um pacote .zip sem baixar tudo. Codigo de saida 0 se gravou algo.
#
# Codigos em ARQ_RC: 0 = ok; 143/137 = cancelado; outros = erro do curl/wget.

case "${R36SBR_LD_SET:-}" in
  1) export LD_LIBRARY_PATH="$R36SBR_LD_ORIG"; unset LD_PRELOAD ;;
  0) unset LD_LIBRARY_PATH LD_PRELOAD ;;
esac
if [ "$1" = "system-curl" ]; then shift; exec curl -q "$@"; fi

MODE="$1"
URL="$2"
UA="Mozilla/5.0 (R36S-ROM-STORE/BETA)"

have() { command -v "$1" >/dev/null 2>&1; }

# Bundled binary is copied into a private executable directory: SD cards may
# be mounted noexec. Verify its packaged digest before running it.
ARIA=""
ARIA_ORIGIN=""
ARIA_CA=""
ARIA_TMP=""
clean_aria() {
  if [ -n "$ARIA_TMP" ]; then rm -rf -- "$ARIA_TMP"; ARIA_TMP=""; fi
}
select_aria() {
  ARIA=""; ARIA_ORIGIN=""; ARIA_CA=""
  case "$(uname -m)" in
    aarch64|arm64)
      bd=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
      if [ -f "$bd/aria2c-arm64" ] && [ ! -L "$bd/aria2c-arm64" ] &&
         [ -f "$bd/aria2c-arm64.sha256" ] && [ ! -L "$bd/aria2c-arm64.sha256" ] && have sha256sum; then
        for ca in /etc/ssl/certs/ca-certificates.crt /etc/ssl/cert.pem /etc/pki/tls/certs/ca-bundle.crt; do
          if [ -s "$ca" ]; then ARIA_CA="--ca-certificate=$ca"; break; fi
        done
        if [ -n "$ARIA_CA" ]; then
          for base in ${ROM_ARIA_BASE:-/tmp /dev/shm}; do
            ARIA_TMP=$(umask 077; mktemp -d "$base/r36s-rom-aria2.XXXXXXXX" 2>/dev/null) || continue
            if cp -- "$bd/aria2c-arm64" "$ARIA_TMP/aria2c-arm64" &&
               (cd "$ARIA_TMP" && sha256sum -c "$bd/aria2c-arm64.sha256" >/dev/null 2>&1) &&
               chmod 700 "$ARIA_TMP/aria2c-arm64" &&
               OPENSSL_CONF=/dev/null OPENSSL_MODULES=/nonexistent "$ARIA_TMP/aria2c-arm64" --version >/dev/null 2>&1; then
              ARIA="$ARIA_TMP/aria2c-arm64"; ARIA_ORIGIN="bundled"; return 0
            fi
            clean_aria
          done
        fi
      fi ;;
  esac
  ARIA_CA=""
  if have aria2c && aria2c --version >/dev/null 2>&1; then ARIA=aria2c; ARIA_ORIGIN=system; return 0; fi
  return 1
}
trap clean_aria 0
if [ "$MODE" = "rom-aria" ]; then
  case "$URL" in https://*) ;; *) exit 60 ;; esac
  case "$4" in 1|2|4|8) ;; *) exit 2 ;; esac
  ROM_ARIA_BASE="$5"
  select_aria || exit 127
  EXTRA=""
  if [ "$ARIA_ORIGIN" = bundled ]; then
    export OPENSSL_CONF=/dev/null OPENSSL_MODULES=/nonexistent
  else
    EXTRA="--follow-torrent=false --follow-metalink=false"
  fi
  exec "$ARIA" $ARIA_CA $EXTRA --no-conf=true --enable-rpc=false --no-netrc=true \
    --check-certificate=true --file-allocation=none --enable-mmap=false \
    --auto-file-renaming=false --allow-overwrite=false --continue=true --always-resume=true \
    --split="$4" --max-connection-per-server="$4" --min-split-size=4M --piece-length=1M \
    --allow-piece-length-change=false --disk-cache=8M --auto-save-interval=2 \
    --stream-piece-selector=inorder --max-tries=1 --timeout=20 --connect-timeout=12 \
    --summary-interval=1 --show-console-readout=true --human-readable=false \
    --truncate-console-readout=false --enable-color=false --user-agent="$UA" \
    --dir="$3" --out=multi -- "$URL"
fi
if [ "$MODE" = "aria2-status" ]; then
  if select_aria; then printf '%s\n' "$ARIA_ORIGIN"; exit 0; fi
  printf 'unavailable\n'; exit 1
fi

# HTTPS requests never fall back to HTTP or bypass TLS verification.
# Legacy explicit HTTP catalog entries remain supported; no implicit downgrade.
case "$URL" in
  https://*) PROTO='=https' ;;
  http://*) PROTO='=http,https' ;;
  *) PROTO='=https' ;;
esac
# Old wget versions cannot reliably constrain redirect protocols; fail closed
# instead of following unverified redirects when curl is absent.
wget_safe() { wget --no-config --max-redirect=0 "$@"; }

if [ "$MODE" = "head" ]; then
  if have curl; then
    OUT=$(curl -q --proto "$PROTO" --proto-redir '=https' -fsIL --max-time 20 -A "$UA" -- "$URL" 2>/dev/null) || exit $?
    # Use only the final HTTP response, not Content-Length from a redirect.
    printf '%s\n' "$OUT" | tr -d '\r' | awk 'tolower($1) ~ /^http\// {n=""} tolower($1)=="content-length:" {n=$2} END {if(n!="")print n}'
  elif have wget; then
    OUT=$(wget_safe --spider -S -T 20 -U "$UA" -- "$URL" 2>&1) || exit $?
    printf '%s\n' "$OUT" | tr -d '\r' | grep -i 'content-length:' | tail -n 1 | awk '{print $2}'
  fi
  exit 0
fi

if [ "$MODE" = "part" ]; then
  OUTFILE="$3"
  BYTES="$4"
  [ -n "$BYTES" ] || BYTES=262144
  case "$BYTES" in ""|*[!0-9]*) exit 2 ;; esac
  [ "$BYTES" -gt 0 ] && [ "$BYTES" -le 4194304 ] || exit 2
  LAST=$((BYTES - 1))
  rm -f "$OUTFILE"
  if have curl; then
    curl -q --proto "$PROTO" --proto-redir '=https' -fLsS --connect-timeout 20 --max-time 40 --max-filesize "$BYTES" -r "0-$LAST" -A "$UA" -o "$OUTFILE" -- "$URL" || { rc=$?; rm -f "$OUTFILE"; exit "$rc"; }
  else
    exit 127
  fi
  [ -s "$OUTFILE" ] && exit 0
  exit 1
fi

# O feed oficial fornece tamanho e SHA-256. O transporte exige HTTPS com
# certificado válido também nos redirecionamentos para os arquivos da release.
if [ "$MODE" = "get-ota" ]; then
  curl -q --proto '=https' --proto-redir '=https' --fail --silent --show-error \
    --location --connect-timeout 15 --speed-limit 1 --speed-time 60 \
    --max-time 600 --retry 0 --output "$3" -- "$URL" &
  pid=$!
  echo "$pid" > "$4"
  wait "$pid"
  rc=$?
  printf '%s\n' "$rc" > "$5.tmp" && mv -f "$5.tmp" "$5"
  exit "$rc"
fi

if [ "$MODE" != "get" ]; then
  echo "modo invalido" >&2
  exit 2
fi

OUTFILE="$3"
PIDFILE="$4"
RCFILE="$5"
MAXT="${6:-0}"
# Optional catalog byte count, only passed when server reports no length.
HINT="${8:-0}"
case "$HINT" in ""|*[!0-9]*) HINT=0 ;; esac
[ "${#HINT}" -le 15 ] || HINT=0
LAST_SHORT=0

rm -f "$RCFILE"
mkdir -p "$(dirname "$OUTFILE")" 2>/dev/null
CPID=""
finish() { printf '%s\n' "$1" > "$RCFILE.tmp" && mv -f "$RCFILE.tmp" "$RCFILE"; }
cancel() {
  trap '' TERM INT
  if [ -n "$CPID" ]; then kill -TERM "$CPID" 2>/dev/null; wait "$CPID" 2>/dev/null; fi
  finish 143
  exit 143
}
trap cancel TERM INT
printf '%s\n' "$$" > "$PIDFILE.owner" || exit 23
[ ! -e "$RCFILE.cancel" ] || cancel

run_dl() {
  # Roda em segundo plano e espera, para que o PID
  # gravado seja o do curl/wget (assim o cancelamento interrompe de verdade).
  if have curl; then
    if [ "$MAXT" -gt 0 ] 2>/dev/null; then MT="--max-time $MAXT"; else MT=""; fi
    if [ -s "$OUTFILE" ]; then RESUME="-C -"; else RESUME=""; fi
    # shellcheck disable=SC2086
    curl -q --proto "$PROTO" --proto-redir '=https' -L -f -s -S --connect-timeout 20 --speed-limit 1 --speed-time 60 $MT $RESUME \
      -A "$UA" -o "$OUTFILE" -- "$URL" &
  elif have wget; then
    wget --no-config --max-redirect=0 -q -c -t 1 -T 30 -U "$UA" -O "$OUTFILE" -- "$URL" &
  else
    finish 127
    exit 127
  fi
  CPID=$!
  if ! printf '%s\n' "$CPID" > "$PIDFILE"; then
    kill -TERM "$CPID" 2>/dev/null; wait "$CPID" 2>/dev/null
    CPID=""; finish 23; exit 23
  fi
  if [ -e "$RCFILE.cancel" ]; then cancel; fi
  wait "$CPID"
  result=$?
  CPID=""
  rm -f "$PIDFILE"
  return "$result"
}

# Experimental: only the ROM installer requests segmented downloads.
# Keep random-access data separate from OUTFILE until explicit success.
CONNECTIONS="${7:-1}"
case "$CONNECTIONS" in 2|4) ;; *) CONNECTIONS=1 ;; esac
ARIA=""
if [ "$CONNECTIONS" -gt 1 ] && [ ! -e "$OUTFILE" ]; then
  case "$URL" in
    https://*) select_aria || : ;;
  esac
fi
if [ -n "$ARIA" ]; then
  ADIR="$OUTFILE.accel"
  AMARK="$RCFILE.aria2"
  if mkdir "$ADIR" && printf '1\n' > "$AMARK"; then
    [ ! -e "$RCFILE.cancel" ] || cancel
    # Bundled build has BitTorrent/Metalink compiled out; those flags are
    # recognized only on full system builds.
    ARIA_EXTRA=""
    if [ "$ARIA_ORIGIN" = system ]; then ARIA_EXTRA="--follow-torrent=false --follow-metalink=false"; fi
    # Apply bundled OpenSSL settings only inside the child process.
    if [ "$ARIA_ORIGIN" = bundled ]; then
      ARIA_ENV="OPENSSL_CONF=/dev/null OPENSSL_MODULES=/nonexistent"
    else ARIA_ENV=""; fi
    env $ARIA_ENV "$ARIA" $ARIA_CA $ARIA_EXTRA --no-conf=true --enable-rpc=false \
      --check-certificate=true --no-netrc=true --file-allocation=none --enable-mmap=false \
      --auto-file-renaming=false --allow-overwrite=false --continue=false \
      --max-concurrent-downloads=1 --max-connection-per-server="$CONNECTIONS" --split="$CONNECTIONS" \
      --min-split-size=8M --connect-timeout=20 --timeout=30 --lowest-speed-limit=1 \
      --max-tries=2 --retry-wait=3 --human-readable=false --enable-color=false \
      --summary-interval=1 --show-console-readout=true --download-result=hide \
      --user-agent="$UA" --dir="$ADIR" --out=payload -- "$URL" &
    CPID=$!
    if ! printf '%s\n' "$CPID" > "$PIDFILE"; then cancel; fi
    [ ! -e "$RCFILE.cancel" ] || cancel
    wait "$CPID"
    RC=$?
    CPID=""
    rm -f "$PIDFILE"
    [ ! -e "$RCFILE.cancel" ] || cancel
    if [ "$RC" -eq 0 ] && [ -s "$ADIR/payload" ] && [ ! -e "$ADIR/payload.aria2" ]; then
      if mv "$ADIR/payload" "$OUTFILE"; then
        rm -rf "$ADIR"
        finish 0
        exit 0
      fi
      finish 23
      exit 23
    fi
    case "$RC" in
      3|24) finish 22; exit 22 ;;
      9) finish 23; exit 23 ;;
      130|137|143) finish "$RC"; exit "$RC" ;;
    esac
    # Never resume curl from a sparse segmented file.
    rm -rf "$ADIR" || { finish 23; exit 23; }
    rm -f "$AMARK" || { finish 23; exit 23; }
    echo "[fetch] aria2 unavailable or failed; restarting with conventional downloader" >&2
  else
    finish 23
    exit 23
  fi
fi

ATTEMPT=0
RC=1
while [ $ATTEMPT -lt 4 ]; do
  [ ! -e "$RCFILE.cancel" ] || cancel
  ATTEMPT=$((ATTEMPT + 1))
  run_dl
  RC=$?
  if [ "$RC" -eq 0 ]; then
    if [ "$HINT" -gt 0 ] 2>/dev/null && [ -f "$OUTFILE" ]; then
      NOW=$(wc -c < "$OUTFILE" 2>/dev/null)
      if [ "$NOW" -lt "$((HINT - HINT / 20))" ] 2>/dev/null; then
        if [ "$NOW" -gt "$LAST_SHORT" ] && [ "$ATTEMPT" -lt 4 ]; then
          LAST_SHORT="$NOW"
          echo "[fetch] short response without server size; trying resume" >&2
          continue
        fi
        echo "[fetch] incomplete response after resume attempts" >&2
        RC=18
      fi
    fi
    break
  fi
  # cancelado (SIGTERM/SIGKILL)
  if [ $RC -eq 143 ] || [ $RC -eq 137 ] || [ $RC -eq 130 ]; then break; fi
  # Certificate failures are final; never retry with insecure TLS.
  case "$RC" in 35|51|53|54|58|59|60|77|83|90|91) break ;; esac
  # 33 = servidor nao aceita retomar: recomeca do zero
  if [ $RC -eq 33 ]; then rm -f "$OUTFILE"; continue; fi
  # quedas de conexao/tempo esgotado: tenta retomar
  case "$RC" in 7|18|28|52|55|56|92|4) sleep 2; continue ;; esac
  break
done

finish "$RC"
exit "$RC"
