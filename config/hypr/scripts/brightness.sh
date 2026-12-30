#!/bin/bash
# Set brightness on all DDC/CI monitors together.
#   brightness.sh get        print saved level as waybar JSON
#   brightness.sh up|down    step saved level by $STEP and apply
#   brightness.sh set N      set saved level to N and apply
#   brightness.sh restore    re-apply saved level (hypridle on-resume)
#   brightness.sh dim        set monitors to 1 without touching saved level (hypridle on-timeout)
#   brightness.sh init       re-detect monitor buses and apply saved level (run at login)
#   brightness.sh menu       pick a level from a wofi menu (waybar left-click)

STEP=5
DEFAULT=75
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/hypr-brightness"
LEVEL_FILE="$CACHE/level"
BUS_FILE="$CACHE/buses"
LOCK="$CACHE/apply.lock"
WAYBAR_SIGNAL=8

mkdir -p "$CACHE"

level() { cat "$LEVEL_FILE" 2>/dev/null || echo "$DEFAULT"; }

detect_buses() {
    ddcutil detect --terse 2>/dev/null | awk '/I2C bus:/{sub("/dev/i2c-","",$3); print $3}' > "$BUS_FILE"
}

# Set one monitor, read back, retry: a monitor waking from idle can drop the write.
set_bus() {
    local bus=$1 v=$2 try
    for try in 1 2 3 4; do
        ddcutil --bus "$bus" setvcp 10 "$v" >/dev/null 2>&1
        ddcutil --bus "$bus" getvcp 10 --brief 2>/dev/null | awk '{print $4}' | grep -qx "$v" && return 0
        sleep 1
    done
    return 1
}

# Push one value to every monitor in parallel.
push() {
    [ -s "$BUS_FILE" ] || detect_buses
    while read -r bus; do
        set_bus "$bus" "$1" &
    done < "$BUS_FILE"
    wait
}

menu() {
    local pick
    pick=$(printf '%s\n' 100 75 50 25 10 | wofi --dmenu --prompt "Brightness (now $(level)%)" --lines 6 --width 250) || exit 0
    pick=${pick%%%}
    [[ "$pick" =~ ^[0-9]+$ ]] && save "$pick"
}

# Apply the saved level. Rapid scrolling only queues the latest value:
# whoever holds the lock keeps applying until the monitors match the file.
apply() {
    (
        flock -n 9 || exit 0
        applied=""
        while [ "$(level)" != "$applied" ]; do
            applied=$(level)
            push "$applied"
        done
    ) 9>"$LOCK" &
}

refresh_bar() { pkill -RTMIN+$WAYBAR_SIGNAL waybar 2>/dev/null; }

save() {
    local v=$1
    (( v < 0 )) && v=0
    (( v > 100 )) && v=100
    echo "$v" > "$LEVEL_FILE"
    refresh_bar
    apply
}

case "$1" in
    get)     printf '{"text": "%s%% 󰃠", "tooltip": "Monitor brightness (click: pick level, scroll: ±5, right-click: %s%%)"}\n' "$(level)" "$DEFAULT" ;;
    up)      save $(( $(level) + STEP )) ;;
    down)    save $(( $(level) - STEP )) ;;
    set)     save "${2:-$DEFAULT}" ;;
    restore) push "$(level)" ;;
    dim)     push 1 ;;
    init)    detect_buses; push "$(level)" ;;
    menu)    menu ;;
    *)       echo "usage: $0 get|up|down|set N|restore|dim|init|menu" >&2; exit 1 ;;
esac
