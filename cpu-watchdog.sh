#!/bin/bash
# CPU Watchdog — Runaway Process Monitor
# Checks for processes using >200% CPU and alerts after 2 consecutive minutes.

STATE_FILE="$HOME/Library/Application Support/cpu-watchdog/state"
mkdir -p "$(dirname "$STATE_FILE")"
THRESHOLD=200
ALERT_AFTER_SECS=120  # 2 minutes
LOG="/tmp/cpu-watchdog.log"

# Safelist — never alert on these
SAFELIST="kernel_task|WindowServer|claude"

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >> "$LOG"
}

# run record (CONTRACT 2): one per run; n = processes acted on (tracked, alerted or cleared = new log lines)
_RUN_T0=$(date +%s)
_RUN_LINES0=$(wc -l < "$LOG" 2>/dev/null | tr -d ' ')
_run_record() {
  local rc=$? n
  n=$(( $(wc -l < "$LOG" 2>/dev/null | tr -d ' ') - ${_RUN_LINES0:-0} ))
  [ "$n" -lt 0 ] && n=0
  "$HOME/websites/automations/bin/jarvis-run-log" cpu-watchdog --result "$([ "$rc" -eq 0 ] && echo ok || echo problem)" --out "$n processes acted on this run" --n "$n" --unit "processes acted on" --start "$_RUN_T0" --cost-basis local >/dev/null 2>&1 || true
  exit $rc
}
trap _run_record EXIT

# Create state file if missing
touch "$STATE_FILE"

NOW=$(date +%s)
FOUND_PIDS=""

# Find processes above threshold (skip header, skip safelisted)
ps aux | awk -v thresh="$THRESHOLD" 'NR>1 && $3+0 > thresh {print $2, $3, $11}' | while read -r PID CPU CMD; do
  # Extract process name from command path
  PROC_NAME=$(basename "$CMD" 2>/dev/null || echo "$CMD")

  # Skip safelisted processes
  if echo "$PROC_NAME" | grep -qE "$SAFELIST"; then
    continue
  fi

  FOUND_PIDS="$FOUND_PIDS $PID"

  # Check if already tracked
  EXISTING=$(grep "^$PID " "$STATE_FILE" 2>/dev/null)

  if [ -z "$EXISTING" ]; then
    # New offender — record with current timestamp
    echo "$PID $NOW $PROC_NAME $CPU" >> "$STATE_FILE"
    log "TRACKING: $PROC_NAME (PID $PID) at ${CPU}% CPU"
  else
    # Already tracked — check duration
    FIRST_SEEN=$(echo "$EXISTING" | awk '{print $2}')
    ELAPSED=$((NOW - FIRST_SEEN))

    if [ "$ELAPSED" -ge "$ALERT_AFTER_SECS" ]; then
      MINUTES=$((ELAPSED / 60))
      log "ALERT: $PROC_NAME (PID $PID) at ${CPU}% CPU for ${MINUTES}+ min"
      "$HOME/.local/bin/notify" -title "CPU Watchdog" -subtitle "Runaway process detected" -message "$PROC_NAME (PID $PID) at ${CPU}% CPU for ${MINUTES}+ min" -group cpu-watchdog
      # Update timestamp so next alert is ~2 min later
      sed -i '' "/^$PID /d" "$STATE_FILE"
      echo "$PID $NOW $PROC_NAME $CPU" >> "$STATE_FILE"
    else
      # Update CPU reading but keep original timestamp
      sed -i '' "s/^$PID .*/$PID $FIRST_SEEN $PROC_NAME $CPU/" "$STATE_FILE"
    fi
  fi
done

# Clean up processes that dropped below threshold
if [ -s "$STATE_FILE" ]; then
  TEMP_STATE=$(mktemp)
  while read -r LINE; do
    TRACKED_PID=$(echo "$LINE" | awk '{print $1}')
    TRACKED_NAME=$(echo "$LINE" | awk '{print $3}')
    # Check if this PID is still above threshold
    CURRENT_CPU=$(ps -p "$TRACKED_PID" -o %cpu= 2>/dev/null | tr -d ' ')
    if [ -n "$CURRENT_CPU" ] && [ "$(echo "$CURRENT_CPU > $THRESHOLD" | bc 2>/dev/null)" = "1" ]; then
      echo "$LINE" >> "$TEMP_STATE"
    else
      log "CLEARED: $TRACKED_NAME (PID $TRACKED_PID) dropped below threshold"
    fi
  done < "$STATE_FILE"
  mv "$TEMP_STATE" "$STATE_FILE"
fi
