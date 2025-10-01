#!/usr/bin/env bash
# start.sh — robust starter for a Node.js project (index.js)
# Usage:
#   ./start.sh           -> installs deps (if needed) and runs in background (nohup)
#   ./start.sh foreground -> runs in foreground (useful for debugging)
#   ./start.sh stop      -> stops backgrounded process (if started by this script)
#   ./start.sh restart   -> restarts

set -euo pipefail
SCRIPT_NAME="$(basename "$0")"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_ENTRY="index.js"
LOG_DIR="$PROJECT_DIR/logs"
OUT_LOG="$LOG_DIR/out.log"
ERR_LOG="$LOG_DIR/err.log"
PID_FILE="$PROJECT_DIR/run.pid"
MODE="${1:-}"

info(){ echo -e "\e[32m[INFO]\e[0m $*"; }
warn(){ echo -e "\e[33m[WARN]\e[0m $*"; }
err(){ echo -e "\e[31m[ERROR]\e[0m $*" >&2; }

cd "$PROJECT_DIR"

# helper: check file existence
require_file(){
  if [ ! -f "$1" ]; then
    err "Required file '$1' not found in $PROJECT_DIR"
    exit 1
  fi
}

# stop function
stop_app(){
  if [ -f "$PID_FILE" ]; then
    PID="$(cat "$PID_FILE")"
    if ps -p "$PID" > /dev/null 2>&1; then
      info "Stopping process $PID ..."
      kill "$PID" && sleep 1
      if ps -p "$PID" > /dev/null 2>&1; then
        warn "Process $PID still running; sending SIGKILL ..."
        kill -9 "$PID" || true
      fi
    else
      warn "No running process with PID $PID"
    fi
    rm -f "$PID_FILE"
    info "Stopped."
  else
    warn "No pid file ($PID_FILE) found. Is the app running?"
  fi
}

if [ "$MODE" = "stop" ]; then
  stop_app
  exit 0
fi

if [ "$MODE" = "restart" ]; then
  stop_app
  shift
  MODE="${1:-}"
fi

# verify entry
require_file "$APP_ENTRY"
require_file "package.json"

# check node & npm
if ! command -v node >/dev/null 2>&1; then
  err "Node.js not found. Please install Node.js (recommended v14+)."
  exit 1
fi

if ! command -v npm >/dev/null 2>&1; then
  err "npm not found. Install Node.js (which includes npm)."
  exit 1
fi

NODE_VERSION="$(node -v)"
info "Using Node: $NODE_VERSION"
info "Using npm: $(npm -v)"

# install dependencies (prefer npm ci if lockfile present)
if [ -f "package-lock.json" ]; then
  info "Found package-lock.json — running 'npm ci' for reproducible install..."
  npm ci
else
  info "No lockfile found — running 'npm install'..."
  npm install
fi

# run build if script exists
if npm run | grep -q " build"; then
  # only run build if a build script exists
  if grep -q "\"build\"" package.json 2>/dev/null || npm run | grep -q " build"; then
    info "Running 'npm run build' (found in package.json)..."
    npm run build || warn "Build script returned non-zero exit code — continuing."
  fi
fi

# ensure logs dir exists
mkdir -p "$LOG_DIR"

# Run app
if [ "$MODE" = "foreground" ]; then
  info "Starting $APP_ENTRY in foreground (logs -> $OUT_LOG, $ERR_LOG)..."
  # stream both stdout and stderr to console and also tee to log files
  # Using exec to ensure correct signal passing
  exec bash -lc "node $APP_ENTRY 2> >(tee -a \"$ERR_LOG\" >&2) | tee -a \"$OUT_LOG\""
else
  info "Starting $APP_ENTRY in background (nohup). Logs: $OUT_LOG, $ERR_LOG"
  nohup node "$APP_ENTRY" >> "$OUT_LOG" 2>> "$ERR_LOG" &
  PID=$!
  echo "$PID" > "$PID_FILE"
  disown "$PID" || true
  info "Started with PID $PID (pidfile: $PID_FILE)."
  info "To stop: ./$SCRIPT_NAME stop"
  info "To run in foreground: ./$SCRIPT_NAME foreground"
fi

exit 0