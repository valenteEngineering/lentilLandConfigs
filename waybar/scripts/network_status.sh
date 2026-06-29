#!/bin/bash
# Live network readout for waybar — auto-detects the active interface (WiFi on the handheld).
# Writes JSON to /tmp/waybar_net_data.json once per second.

TMPFILE="/tmp/waybar_net_data.json"
PREV_FILE="/tmp/waybar_net_prev"

# Pick the interface backing the default route; fall back to first non-loopback up iface.
detect_iface() {
    local i
    i=$(ip route show default 2>/dev/null | awk '/default/ {print $5; exit}')
    if [ -z "$i" ]; then
        i=$(ls /sys/class/net/ | grep -vE '^(lo|virbr|docker|veth)' | head -n1)
    fi
    echo "$i"
}

human_speed() {
    local bytes_per_sec_float=$1
    local bits_per_sec
    bits_per_sec=$(awk "BEGIN {val=$bytes_per_sec_float * 8; printf \"%.0f\", (val < 0 ? 0 : val)}")
    if   (( bits_per_sec >= 1000000000 )); then awk "BEGIN {printf \"%.2fGbps\", $bits_per_sec/1000000000}"
    elif (( bits_per_sec >= 1000000 ));    then awk "BEGIN {printf \"%.2fMbps\", $bits_per_sec/1000000}"
    elif (( bits_per_sec >= 1000 ));       then awk "BEGIN {printf \"%.2fKbps\", $bits_per_sec/1000}"
    else echo "${bits_per_sec}bps"; fi
}

while true; do
    INTERFACE=$(detect_iface)

    if [ -z "$INTERFACE" ] || [ ! -d "/sys/class/net/$INTERFACE" ]; then
        echo '{"text": "no network"}' > "$TMPFILE"
        sleep 2
        continue
    fi

    IP=$(ip -4 addr show dev "$INTERFACE" 2>/dev/null | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -n1)
    PING=$(ping -c 1 -W 1 8.8.8.8 2>/dev/null | grep 'time=' | awk -F'time=' '{print $2}' | cut -d' ' -f1)

    RX1=$(cat /sys/class/net/$INTERFACE/statistics/rx_bytes 2>/dev/null)
    TX1=$(cat /sys/class/net/$INTERFACE/statistics/tx_bytes 2>/dev/null)
    TIME1=$(date +%s)

    if [ -f "$PREV_FILE" ]; then
        read -r RX0 TX0 TIME0 < "$PREV_FILE"
    else
        RX0=$RX1; TX0=$TX1; TIME0=$((TIME1 - 1))
    fi
    echo "$RX1 $TX1 $TIME1" > "$PREV_FILE"

    DIFF_TIME=$((TIME1 - TIME0))
    if (( DIFF_TIME > 0 )); then
        RX_RATE=$(awk "BEGIN {printf \"%.4f\", ($RX1 - $RX0)/$DIFF_TIME}")
        TX_RATE=$(awk "BEGIN {printf \"%.4f\", ($TX1 - $TX0)/$DIFF_TIME}")
    else
        RX_RATE=0; TX_RATE=0
    fi

    RX_HUMAN=$(human_speed "$RX_RATE")
    TX_HUMAN=$(human_speed "$TX_RATE")

    echo "{\"text\": \"${IP:-down} | ${PING:-?}ms | ↓${RX_HUMAN} ↑${TX_HUMAN}\"}" > "$TMPFILE"
    sleep 1
done
