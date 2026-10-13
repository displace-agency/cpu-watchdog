# CPU Watchdog

Lightweight macOS monitor that catches runaway processes before your machine overheats.

Shell script + launchd. No dependencies.

## What it does

- Runs every **30 seconds** via macOS launchd
- Flags any process using **>200% CPU**
- Sends a **native macOS notification** after **2 consecutive minutes** above threshold
- Re-alerts every 2 minutes while the process stays hot
- Safelists `kernel_task`, `WindowServer`, and `claude`

## Install

```bash
# The LaunchAgent runs the script in place from this repo (no copy)
chmod +x cpu-watchdog.sh

# Update the plist with your username
sed -i '' "s|/Users/v0687|$HOME|g" com.user.cpu-watchdog.plist

# Install the launchd agent
cp com.user.cpu-watchdog.plist ~/Library/LaunchAgents/

# Start it
launchctl load ~/Library/LaunchAgents/com.user.cpu-watchdog.plist
```

## Verify

```bash
# Check it's running
launchctl list | grep cpu-watchdog

# View logs
tail -f /tmp/cpu-watchdog.log

# Test with a fake CPU spike (3 cores saturated)
yes > /dev/null & yes > /dev/null & yes > /dev/null &
# Wait ~2.5 minutes for notification
# Then: killall yes
```

## Manage

```bash
# Stop
launchctl unload ~/Library/LaunchAgents/com.user.cpu-watchdog.plist

# Start
launchctl load ~/Library/LaunchAgents/com.user.cpu-watchdog.plist

# Check logs
tail -f /tmp/cpu-watchdog.log
```

## Why

Running multiple Claude Code sessions building websites simultaneously pushed Terminal to 722% CPU and the Mac to 101C for over an hour. This catches that before damage occurs.

## Files

| File | Purpose |
|------|---------|
| `cpu-watchdog.sh` | Monitor script |
| `com.user.cpu-watchdog.plist` | launchd auto-start config |
| `~/Library/Application Support/cpu-watchdog/state` | Runtime state (created automatically) |

## Configuration

Edit `cpu-watchdog.sh` to change:
- `THRESHOLD=200` — CPU% trigger (200% = 2 full cores)
- `ALERT_AFTER_SECS=120` — Seconds before alerting (default: 2 min)
- `SAFELIST` — Processes to ignore (pipe-separated regex)

## License

MIT
