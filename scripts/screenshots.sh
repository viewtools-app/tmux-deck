#!/bin/sh
# Regenerates docs/images/*.png from a debug build against throwaway tmux servers (see DemoRunner),
# so no real host or session ever shows up. Needs tmux, vim, python3 on this Mac.
set -eu
cd "$(dirname "$0")/.."
# Shown in the screenshots as pane paths.
if ioreg -n Root -d1 | grep -q '"CGSSessionScreenIsLocked"=Yes'; then
    echo "screen is locked: windows cannot be captured, unlock it first" >&2
    exit 1
fi
ROOT="${TD_DEMO_ROOT:-/tmp/td-demo/home}"
OUT="docs/images"
APP=.build/debug/TmuxDeck
HOSTS='("@local", "devbox", "wslbox", "nas")'

if [ -e "$ROOT" ] && [ ! -e "$ROOT/.td-demo" ]; then
    echo "$ROOT exists and was not made by this script; set TD_DEMO_ROOT" >&2
    exit 1
fi

cleanup() {
    for h in local devbox wslbox; do TMUX_TMPDIR="$ROOT/$h" tmux kill-server 2>/dev/null || true; done
    rm -rf "$ROOT"
}
cleanup
trap cleanup EXIT

# t <host> <tmux args...>: tmux on that host's demo server.
t() { h=$1; shift; HOME="$ROOT/$h" TMUX_TMPDIR="$ROOT/$h" tmux -f /dev/null "$@"; }

for h in local devbox wslbox; do mkdir -p "$ROOT/$h/Projects"; done
touch "$ROOT/.td-demo"
mkdir -p "$ROOT/nas" && touch "$ROOT/nas/offline"

# devbox: an API with an editor and a log tail, a web dev server, a data job.
P="$ROOT/devbox/Projects"
mkdir -p "$P/api/logs" "$P/web" "$P/etl"
cat > "$P/api/server.go" <<'EOF'
package main

import (
	"log"
	"net/http"
	"time"
)

func main() {
	mux := http.NewServeMux()
	mux.HandleFunc("/healthz", func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
	})
	mux.Handle("/login", rateLimit(5, time.Minute, http.HandlerFunc(login)))

	log.Println("listening on :8080")
	log.Fatal(http.ListenAndServe(":8080", mux))
}
EOF
cat > "$P/api/logs/api.log" <<'EOF'
12:04:51 INFO  listening on :8080
12:04:53 INFO  GET  /healthz            200   0.4ms
12:05:02 INFO  POST /login              200  41.2ms  user=ana
12:05:07 INFO  GET  /v1/orders?page=2   200  12.8ms
12:05:09 WARN  POST /login              429   0.3ms  rate limited ip=192.0.2.17
12:05:15 INFO  GET  /v1/orders/8812     200   6.1ms
12:05:21 INFO  PATCH /v1/orders/8812    204  18.9ms
12:05:30 INFO  GET  /healthz            200   0.3ms
EOF
t devbox new-session -d -s acme-api -n main -c "$P/api" -x 160 -y 16 "vim -u NONE -c 'syntax on' server.go"
t devbox select-pane -t acme-api -T "server.go (~/Projects/api)"
t devbox split-window -t acme-api -h -c "$P/api" "tail -n 50 -f logs/api.log"
t devbox select-pane -t acme-api:main.1 -T "api.log"
t devbox select-pane -t acme-api:main.0

cat > "$P/web/dev.py" <<'EOF'
import time
print("\n  VITE v6.2.0  ready in 412 ms\n")
print("  ➜  Local:   http://localhost:5173/")
print("  ➜  Network: use --host to expose\n")
for f in ["src/App.tsx", "src/routes/Orders.tsx", "src/components/Table.tsx"]:
    time.sleep(0.3)
    print(f"12:05:{10 + len(f) % 40:02d} [vite] hmr update /{f}", flush=True)
time.sleep(100000)
EOF
t devbox new-session -d -s acme-web -n main -c "$P/web" "python3 dev.py"
t devbox select-pane -t acme-web -T "vite dev"

cat > "$P/etl/run.py" <<'EOF'
import time
for i, table in enumerate(["customers", "orders", "order_items", "invoices", "payments"], 1):
    print(f"[{i}/5] syncing {table:<12} ... done ({i * 18_204:,} rows)", flush=True)
    time.sleep(0.2)
print("[6/6] rebuilding aggregates ...", flush=True)
time.sleep(100000)
EOF
t devbox new-session -d -s globex-etl -n main -c "$P/etl" "python3 run.py"
t devbox new-session -d -s scratch -c "$P"

# Demo tmux.conf files, read by the config editor (HOME is the host dir). wslbox differs a little so Copy To has a diff.
cat > "$ROOT/devbox/.tmux.conf" <<'EOF'
# Prefix: Ctrl-a is easier to reach than Ctrl-b
unbind C-b
set -g prefix C-a
bind C-a send-prefix

# General
set -g mouse on
set -g history-limit 50000
set -g base-index 1
setw -g pane-base-index 1
set -g renumber-windows on
set -g default-terminal "tmux-256color"
set -sg escape-time 10
set -g focus-events on

# Status bar
set -g status-position top
set -g status-interval 5
set -g status-style "bg=colour236,fg=colour250"
set -g status-left "#S "
set -g status-right "%H:%M"

# Splits keep the current path
bind | split-window -h -c "#{pane_current_path}"
bind - split-window -v -c "#{pane_current_path}"
bind r source-file ~/.tmux.conf \; display "Reloaded"
EOF
cat > "$ROOT/wslbox/.tmux.conf" <<'EOF'
# General
set -g mouse on
set -g history-limit 10000
set -g base-index 0
set -g default-terminal "screen-256color"
set -sg escape-time 500

# Status bar
set -g status-position bottom
set -g status-style "bg=black,fg=white"
set -g status-right "%H:%M"

bind | split-window -h
bind - split-window -v
EOF

# wslbox: a blog with an idle shell and dotfiles open in vim.
P="$ROOT/wslbox/Projects"
mkdir -p "$P/blog" "$P/dotfiles"
printf 'set -g mouse on\nset -g history-limit 50000\nset -g base-index 1\n' > "$P/dotfiles/tmux.conf"
t wslbox new-session -d -s personal-blog -c "$P/blog"
t wslbox new-session -d -s personal-dotfiles -c "$P/dotfiles" "vim -u NONE tmux.conf"

# This Mac: monitoring + notes, a tmux.conf for the config editor, workspace projects for New Session.
H="$ROOT/local"
mkdir -p "$H/Projects/api" "$H/Projects/web" "$H/Projects/docs"
cat > "$H/.tmux.conf" <<'EOF'
# Prefix
unbind C-b
set -g prefix C-a
bind C-a send-prefix

set -g mouse on
set -g history-limit 50000
set -g base-index 1
setw -g pane-base-index 1
set -g renumber-windows on
set -g status-position top
set -g default-terminal "tmux-256color"
set -sg escape-time 10
EOF
t local new-session -d -s monitor -c "$H" "top -o cpu -stats pid,command,cpu,mem"
t local new-session -d -s notes -c "$H/Projects/docs"
sleep 2

# A saved session that is not running on devbox (same JSON the app writes: seconds since 1970).
mkdir -p "$ROOT/snapshots"
NOW=$(date +%s)
cat > "$ROOT/snapshots/devbox.json" <<EOF
[
  {
    "name": "acme-docs",
    "created": $((NOW - 259200)),
    "savedAt": $((NOW - 7200)),
    "windows": [
      {"index": 0, "name": "edit", "layout": "bf2e,160x16,0,0,0", "active": true,
       "panes": [{"path": "$ROOT/devbox/Projects/web", "active": true}]},
      {"index": 1, "name": "build", "layout": "bf2e,160x16,0,0,1", "active": false,
       "panes": [{"path": "$ROOT/devbox/Projects/api", "active": true}]}
    ]
  }
]
EOF

mkdir -p "$OUT"
# Keep the display awake for the whole run; a sleeping or locked screen makes blank shots.
caffeinate -d -i -w $$ &
swift build
# The app writes the file only when the window is drawn (and the sheet is up); wait for it, retry a whole
# launch up to 3 times, and fail the script if a shot never appears (never leave a blank one behind).
shot() { # shot <file> <delay> [env...]
    file=$1 delay=$2; shift 2
    n=0
    while [ "$n" -lt 3 ]; do
        n=$((n + 1))
        rm -f "$OUT/$file"
        env TD_DEMO="$ROOT" TD_SNAPSHOT="$PWD/$OUT/$file" TD_SNAPSHOT_DELAY="$delay" "$@" \
            "$APP" -enabledHosts "$HOSTS" -hiddenSessions '{}' &
        pid=$!
        waited=0
        while [ ! -s "$OUT/$file" ] && [ "$waited" -lt $((delay + 12)) ]; do sleep 1; waited=$((waited + 1)); done
        sleep 1
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
        [ -s "$OUT/$file" ] && break
    done
    if [ ! -s "$OUT/$file" ]; then echo "FAILED: $OUT/$file (screen locked or asleep?)" >&2; exit 1; fi
    echo "$OUT/$file"
}
shot_pair() { # shot_pair <name> <delay> [env...]: <name>-light.png and <name>-dark.png
    name=$1 delay=$2; shift 2
    shot "$name-light.png" "$delay" TD_APPEARANCE=light "$@"
    shot "$name-dark.png" "$delay" TD_APPEARANCE=dark "$@"
}
shot_pair all 7
shot_pair session 8 TD_SELECT=devbox/acme-api
shot_pair offline 7 TD_VIEW=host:nas
shot_pair multi 8 TD_SELECT=devbox/acme-api,devbox/acme-web
shot_pair saved 8 TD_VIEW=saved TD_SELECT=devbox/acme-docs
shot tint-orange.png 8 TD_APPEARANCE=light TD_TINT=orange TD_SELECT=devbox/acme-api
cp "$OUT/session-light.png" "$OUT/session.png"
shot config.png 8 TD_OPEN=tmux-config TD_CONFIG_HOST=devbox TD_SNAPSHOT_TITLE="Tmux Config"
for tab in general hosts workspace terminal editor; do
    title="$(printf '%s' "$tab" | awk '{print toupper(substr($0,1,1)) substr($0,2)}')"
    shot_pair "settings-$tab" 8 TD_OPEN=settings TD_SETTINGS="$tab" TD_SNAPSHOT_TITLE="$title"
done
shot_pair rename 9 TD_RENAME=devbox/acme-api TD_SNAPSHOT_TITLE="Tmux Deck"
shot_pair create 8 TD_CREATE=1 TD_SNAPSHOT_TITLE="Tmux Deck"
shot_pair copy 10 TD_OPEN=tmux-config TD_CONFIG_HOST=devbox TD_COPY=1 TD_SNAPSHOT_TITLE="Tmux Config"
shot_pair config 8 TD_OPEN=tmux-config TD_CONFIG_HOST=devbox TD_CONFIG_EDIT=1 TD_SNAPSHOT_TITLE="Tmux Config"
