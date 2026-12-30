#!/bin/bash
# Instant terminal: a dedicated Ghostty instance (class $CLASS) keeps one
# pre-started window parked on special:termpool. This script moves it to the
# current workspace, then parks a fresh one for next time.
# Fallback (pool empty / instance down): normal `ghostty +new-window`.
CLASS=com.mitchellh.ghostty.pool
POOL=special:termpool

pool_windows() {
  hyprctl clients -j | jq -r --arg c "$CLASS" --arg p "$POOL" \
    '.[] | select(.class == $c and .workspace.name == $p) | .address'
}

addr=$(pool_windows | head -1)
if [ -n "$addr" ]; then
  ws=$(hyprctl activeworkspace -j | jq -r .id)
  hyprctl --batch "dispatch movetoworkspace $ws,address:$addr ; dispatch focuswindow address:$addr" >/dev/null
else
  ghostty +new-window >/dev/null 2>&1 &
fi

# Refill: keep exactly one parked window ready.
sleep 0.3
[ -z "$(pool_windows)" ] && exec ghostty +new-window --class="$CLASS" >/dev/null 2>&1
