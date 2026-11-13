#!/bin/bash
# connwatch.sh — capture every outbound/inbound connection attempt at boot.
# Installed on the UCK. Logs: timestamp, direction, proto, remote, process/pid.
# Runs for WATCH_SECONDS then self-removes its crontab entry so it does not
# fire forever. Evidence goes to /var/log/connwatch.log (append-only).
set -u
WATCH_SECONDS="${1:-300}"
OUT=/var/log/connwatch.log
STATE=/var/log/connwatch.state

{
  echo "==================== connwatch START $(date -Is) boot=$(uptime -s) ===================="
} >> "$OUT" 2>&1

# --- snapshot what is listening/established right now ---
{
  echo "--- ss -tuna (all sockets at start) ---"
  ss -tunap 2>/dev/null
  echo "--- ip neigh ---"
  ip neigh 2>/dev/null
  echo "--- resolv.conf ---"
  cat /etc/resolv.conf 2>/dev/null
  echo "--- ip6 addrs ---"
  ip -6 addr show 2>/dev/null
  echo "--- default routes ---"
  ip route 2>/dev/null; ip -6 route 2>/dev/null
} >> "$OUT" 2>&1

# --- watch: poll every second for new sockets + conntrack entries ---
END=$(( $(date +%s) + WATCH_SECONDS ))
SEEN=/tmp/connwatch.seen
: > "$SEEN"
while [ "$(date +%s)" -lt "$END" ]; do
  # every socket in any state, with owning process
  ss -tunap 2>/dev/null | grep -vE "^Netid|State.*Local" | while read -r line; do
    key=$(echo "$line" | awk '{print $1, $5, $6, $NF}')
    if ! grep -qF "$key" "$SEEN" 2>/dev/null; then
      echo "$key" >> "$SEEN"
      echo "[$(date -Is)] SOCK $line" >> "$OUT"
    fi
  done
  # conntrack = connections that came and went between polls
  if command -v conntrack >/dev/null 2>&1; then
    conntrack -L 2>/dev/null | while read -r cl; do
      k=$(echo "$cl" | md5sum | awk '{print $1}')
      if ! grep -qF "$k" "$SEEN" 2>/dev/null; then
        echo "$k" >> "$SEEN"
        echo "[$(date -Is)] CT   $cl" >> "$OUT"
      fi
    done
  fi
  sleep 1
done

{
  echo "--- final ss dump ---"
  ss -tunap 2>/dev/null
  echo "==================== connwatch END $(date -Is) ===================="
} >> "$OUT" 2>&1

# self-disable: remove our own crontab line so it does not loop forever
crontab -l 2>/dev/null | grep -v "connwatch.sh" | crontab - 2>/dev/null || true
touch "$STATE"
