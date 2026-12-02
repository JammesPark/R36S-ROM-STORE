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

MODE="$1"
URL="$2"
UA="Mozilla/5.0 (R36SPORTSBR-STORE/BETA)"

have() { command -v "$1" >/dev/null 2>&1; }

# Erros de TLS/certificado: consoles com relogio/certificados antigos falham aqui.
is_tls_error() {
  case "$1" in 35|51|53|54|58|59|60|77|83|90|91) return 0 ;; esac
  return 1
}

if [ "$MODE" = "head" ]; then
  if have curl; then
    OUT=$(curl -sIL --max-time 20 -A "$UA" "$URL" 2>/dev/null)
    RC=$?
    if is_tls_error "$RC"; then OUT=$(curl -sIL -k --max-time 20 -A "$UA" "$URL" 2>/dev/null); fi
    echo "$OUT" | tr -d '\r' | grep -i '^content-length:' | tail -n 1 | awk '{print $2}'
  elif have wget; then
    wget --spider -S --no-check-certificate -T 20 -U "$UA" "$URL" 2>&1 | tr -d '\r' \
      | grep -i 'content-length:' | tail -n 1 | awk '{print $2}'
  fi
  exit 0
fi

if [ "$MODE" = "part" ]; then
  OUTFILE="$3"
  BYTES="${4:-262144}"
  LAST=$((BYTES - 1))
  rm -f "$OUTFILE"
  if have curl; then
    curl -L -s --connect-timeout 20 --max-time 40 -r "0-$LAST" -A "$UA" "$URL" 2>/dev/null | head -c "$BYTES" > "$OUTFILE"
    if [ ! -s "$OUTFILE" ]; then
      curl -L -s -k --connect-timeout 20 --max-time 40 -r "0-$LAST" -A "$UA" "$URL" 2>/dev/null | head -c "$BYTES" > "$OUTFILE"
    fi
  elif have wget; then
    wget -q -O - --no-check-certificate -T 30 -U "$UA" "$URL" 2>/dev/null | head -c "$BYTES" > "$OUTFILE"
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
  # $1 = extra flags (ex.: -k). Roda em segundo plano e espera, para que o PID
  # gravado seja o do curl/wget (assim o cancelamento interrompe de verdade).
  if have curl; then
    if [ "$MAXT" -gt 0 ] 2>/dev/null; then MT="--max-time $MAXT"; else MT=""; fi
    if [ -s "$OUTFILE" ]; then RESUME="-C -"; else RESUME=""; fi
    # shellcheck disable=SC2086
    curl -q -L -f -s -S --connect-timeout 20 --speed-limit 1 --speed-time 60 $MT $RESUME $1 \
      -A "$UA" -o "$OUTFILE" "$URL" &
  elif have wget; then
    W=""
    [ -n "$1" ] && W="--no-check-certificate"
    # shellcheck disable=SC2086
    wget -q -c -t 1 -T 30 $W -U "$UA" -O "$OUTFILE" "$URL" &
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
    https://*) if have aria2c && aria2c --version >/dev/null 2>&1; then ARIA=aria2c; fi ;;
  esac
fi
if [ -n "$ARIA" ]; then
  ADIR="$OUTFILE.accel"
  AMARK="$RCFILE.aria2"
  if mkdir "$ADIR" && printf '1\n' > "$AMARK"; then
    [ ! -e "$RCFILE.cancel" ] || cancel
    "$ARIA" --no-conf=true --enable-rpc=false --follow-torrent=false --follow-metalink=false \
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
FLAGS=""
RC=1
while [ $ATTEMPT -lt 4 ]; do
  [ ! -e "$RCFILE.cancel" ] || cancel
  ATTEMPT=$((ATTEMPT + 1))
  run_dl "$FLAGS"
  RC=$?
  [ $RC -eq 0 ] && break
  # cancelado (SIGTERM/SIGKILL)
  if [ $RC -eq 143 ] || [ $RC -eq 137 ] || [ $RC -eq 130 ]; then break; fi
  if is_tls_error "$RC" && [ -z "$FLAGS" ]; then
    echo "[fetch] erro TLS ($RC); tentando novamente sem verificar certificado" >&2
    FLAGS="-k"
    continue
  fi
  # 33 = servidor nao aceita retomar: recomeca do zero
  if [ $RC -eq 33 ]; then rm -f "$OUTFILE"; continue; fi
  # quedas de conexao/tempo esgotado: tenta retomar
  case "$RC" in 7|18|28|52|55|56|92|4) sleep 2; continue ;; esac
  break
done

finish "$RC"
exit "$RC"
