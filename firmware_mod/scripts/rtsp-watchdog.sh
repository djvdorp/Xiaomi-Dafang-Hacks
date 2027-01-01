#!/bin/sh
# Run from cron. Restarts the RTSP server when the H.264 encoder has stalled:
# clients can still connect and log in then, but get no video.
# If two restarts in a row do not help, reboots, at most once a day.

# Encoder interrupts expected in 10s. Healthy at 25 fps: ~260. Stalled: ~10.
MIN=${RTSP_WATCHDOG_MIN:-50}
LOG=/system/sdcard/log/rtsp-watchdog.log
FAILS=/tmp/rtsp-watchdog.fails
RTSP=/system/sdcard/controlscripts/rtsp

vpu() { awk '$NF == "vpu0" {print $2}' /proc/interrupts; }

# Only judge the encoder while someone is watching. This also leaves a server
# that was stopped on purpose alone.
netstat -tn 2>/dev/null | grep -q ':8554 .*ESTABLISHED' || exit 0

a=$(vpu); sleep 10; b=$(vpu)
[ -n "$a" ] && [ -n "$b" ] || exit 0
n=$((b - a))
# Negative: the 32-bit counter wrapped. Judge it on the next run.
[ "$n" -lt 0 ] && exit 0
if [ "$n" -ge "$MIN" ]; then
  rm -f "$FAILS"
  exit 0
fi

fails=$(($(cat "$FAILS" 2>/dev/null || echo 0) + 1))
echo "$fails" > "$FAILS"
up=$(cut -d. -f1 /proc/uptime)

if [ "$fails" -ge 3 ] && [ "$up" -gt 86400 ]; then
  echo "$(date) stalled ($n/10s), check $fails: rebooting" >> "$LOG"
  /sbin/reboot
else
  echo "$(date) stalled ($n/10s), check $fails: restarting rtsp" >> "$LOG"
  $RTSP stop
  $RTSP start
fi
