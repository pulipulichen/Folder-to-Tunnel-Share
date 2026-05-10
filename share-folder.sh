#!/bin/sh

set -eu

usage() {
  echo "Usage: $0 <folder> [port]"
  echo
  echo "Shares <folder> as a static website through Cloudflare Tunnel."
  echo "The public tunnel URL is written to cloudflared-tunnel-url.txt."
  echo "A short URL is written to cloudflared-tunnel-short-url.txt when available."
}

fail() {
  echo "Error: $*" >&2
  exit 1
}

need_command() {
  command -v "$1" >/dev/null 2>&1 || fail "required command not found: $1"
}

get_script_dir() {
  script_path=$0
  case "$script_path" in
    */*) ;;
    *)
      if [ -f "$script_path" ]; then
        script_path=./$script_path
      else
        script_path=$(command -v "$script_path")
      fi
      ;;
  esac

  CDPATH= cd "$(dirname "$script_path")" && pwd -P
}

setup_cloudflared() {
  if command -v cloudflared >/dev/null 2>&1; then
    CLOUDFLARED_BIN=$(command -v cloudflared)
    return
  fi

  CLOUDFLARED_BIN="$SCRIPT_DIR/cloudflared"
  if [ -x "$CLOUDFLARED_BIN" ]; then
    return
  fi

  echo "cloudflared not found. Downloading to: $CLOUDFLARED_BIN"
  download_url="https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64"

  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$download_url" -o "$CLOUDFLARED_BIN"
  elif command -v wget >/dev/null 2>&1; then
    wget -q "$download_url" -O "$CLOUDFLARED_BIN"
  else
    fail "cloudflared not found, and neither curl nor wget is available to download it"
  fi

  chmod +x "$CLOUDFLARED_BIN"
}

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  usage
  exit 0
fi

[ "$#" -ge 1 ] || {
  usage
  exit 1
}

need_command python3
need_command sed

SCRIPT_DIR=$(get_script_dir)
setup_cloudflared

TARGET_DIR=$1
[ -d "$TARGET_DIR" ] || fail "folder does not exist: $TARGET_DIR"
TARGET_DIR=$(cd "$TARGET_DIR" && pwd -P)

PORT=${2:-}
if [ -z "$PORT" ]; then
  PORT=$(python3 "$SCRIPT_DIR/scripts/free-port.py")
fi

case "$PORT" in
  *[!0-9]* | "")
    fail "port must be a number"
    ;;
esac

URL_FILE="$SCRIPT_DIR/cloudflared-tunnel-url.txt"
SHORT_URL_FILE="$SCRIPT_DIR/cloudflared-tunnel-short-url.txt"
LOG_FILE=$(mktemp "${TMPDIR:-/tmp}/cloudflared-tunnel.XXXXXX.log")

HTTP_PID=
TUNNEL_PID=

cleanup() {
  [ -n "${TUNNEL_PID:-}" ] && kill "$TUNNEL_PID" >/dev/null 2>&1 || true
  [ -n "${HTTP_PID:-}" ] && kill "$HTTP_PID" >/dev/null 2>&1 || true
  : >"$URL_FILE"
  : >"$SHORT_URL_FILE"
  rm -f "$LOG_FILE"
}

trap cleanup EXIT INT TERM

echo "Serving: $TARGET_DIR"
echo "Local URL: http://127.0.0.1:$PORT"

(cd "$TARGET_DIR" && python3 -m http.server "$PORT" --bind 127.0.0.1 >/dev/null 2>&1) &
HTTP_PID=$!

sleep 1
kill -0 "$HTTP_PID" >/dev/null 2>&1 || fail "failed to start local static server on port $PORT"

"$CLOUDFLARED_BIN" tunnel --url "http://127.0.0.1:$PORT" >"$LOG_FILE" 2>&1 &
TUNNEL_PID=$!

echo "Waiting for Cloudflare Tunnel URL..."

URL=
i=0
while [ "$i" -lt 60 ]; do
  URL=$(sed -n 's/.*\(https:\/\/[-a-zA-Z0-9.]*\.trycloudflare\.com\).*/\1/p' "$LOG_FILE" | sed -n '1p')
  if [ -n "$URL" ]; then
    break
  fi

  if ! kill -0 "$TUNNEL_PID" >/dev/null 2>&1; then
    echo "cloudflared exited before a URL was created. Last output:" >&2
    sed -n '1,120p' "$LOG_FILE" >&2
    exit 1
  fi

  i=$((i + 1))
  sleep 1
done

[ -n "$URL" ] || {
  echo "Timed out waiting for Cloudflare Tunnel URL. Last output:" >&2
  sed -n '1,120p' "$LOG_FILE" >&2
  exit 1
}

printf '%s\n' "$URL" >"$URL_FILE"

echo "Public URL: $URL"
echo "Saved to: $URL_FILE"

echo "Creating short URL..."
if SHORT_URL=$(python3 "$SCRIPT_DIR/scripts/shorten-url.py" "$URL"); then
  printf '%s\n' "$SHORT_URL" >"$SHORT_URL_FILE"
  echo "Short URL: $SHORT_URL"
  echo "Saved to: $SHORT_URL_FILE"
else
  echo "Warning: failed to create short URL. Public URL is still available." >&2
fi

echo
echo "Keep this process running while sharing. Press Ctrl+C to stop."

wait "$TUNNEL_PID"
