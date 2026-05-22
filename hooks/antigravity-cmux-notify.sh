#!/usr/bin/env bash

set -u

EVENT="${1:-Stop}"
LOG="${CMUX_NOTIFY_LOG:-/tmp/antigravity-cmux-notify.log}"
DEBOUNCE_DIR="/tmp/antigravity-cmux-notify-debounce.$(id -u)"
DEBOUNCE_SECONDS="${CMUX_NOTIFY_DEBOUNCE:-3}"
TITLE_MAX="${CMUX_NOTIFY_TITLE_MAX:-180}"

mkdir -p "$DEBOUNCE_DIR" 2>/dev/null || true

PAYLOAD=""
if [ ! -t 0 ]; then
  PAYLOAD="$(cat 2>/dev/null || true)"
fi

json_response() {
  case "$EVENT" in
    Stop|stop)
      printf '{"decision":"allow","reason":""}\n'
      ;;
    PostInvocation|post-invocation)
      printf '{"injectSteps":[],"terminationBehavior":""}\n'
      ;;
    PreInvocation|pre-invocation)
      printf '{"injectSteps":[]}\n'
      ;;
    PostToolUse|post-tool-use)
      printf '{}\n'
      ;;
    PreToolUse|pre-tool-use)
      printf '{"decision":"allow"}\n'
      ;;
    *)
      printf '{}\n'
      ;;
  esac
}

log_line() {
  printf '[%s] %s\n' "$(date -Iseconds 2>/dev/null || date)" "$*" >> "$LOG" 2>/dev/null || true
}

in_cmux() {
  [ -n "${CMUX_WORKSPACE_ID:-}" ] || [ -n "${CMUX_SURFACE_ID:-}" ] || [ -n "${CMUX_SOCKET_PATH:-}" ]
}

clean_text() {
  tr '\r\n\t' '   ' | tr -d '\033\007' | sed 's/  */ /g; s/^ //; s/ $//'
}

truncate_text() {
  awk -v max="$TITLE_MAX" '{ if (length($0) > max) print substr($0, 1, max); else print $0; }'
}

event_summary="$(
  EVENT="$EVENT" PAYLOAD="$PAYLOAD" python3 - <<'PY' 2>/dev/null || true
import json
import os

event = os.environ.get("EVENT", "")
raw = os.environ.get("PAYLOAD", "")
try:
    data = json.loads(raw) if raw else {}
except Exception:
    data = {}

workspace_paths = data.get("workspacePaths") or []
workspace = ""
if workspace_paths:
    workspace = os.path.basename(workspace_paths[0].rstrip("/")) or workspace_paths[0]

event_key = event.lower().replace("-", "")

if event_key == "stop":
    reason = data.get("terminationReason") or "stopped"
    error = (data.get("error") or "").strip()
    idle = data.get("fullyIdle")
    if error:
        print(f"Stopped with error: {error[:120]}")
    elif idle is False:
        print(f"Paused: {reason}")
    else:
        print(f"Done: {reason}")
elif event_key == "posttooluse":
    error = (data.get("error") or "").strip()
    if error:
        print(f"Tool error: {error[:120]}")
elif event_key == "postinvocation":
    invocation = data.get("invocationNum")
    if invocation is not None:
        print(f"Invocation {invocation} complete")
elif workspace:
    print(f"{event} in {workspace}")
else:
    print(event)
PY
)"

title="Antigravity"
subtitle=""
body=""

case "$EVENT" in
  Stop|stop)
    subtitle="Session stopped"
    body="${event_summary:-Done}"
    ;;
  PostToolUse|post-tool-use)
    if [ -z "$event_summary" ]; then
      log_line "event=$EVENT skipped=no-error surface=${CMUX_SURFACE_ID:-unknown}"
      json_response
      exit 0
    fi
    subtitle="Tool error"
    body="$event_summary"
    ;;
  PostInvocation|post-invocation)
    subtitle="Invocation complete"
    body="${event_summary:-Invocation complete}"
    ;;
  *)
    subtitle="$EVENT"
    body="${event_summary:-$EVENT}"
    ;;
esac

body="$(printf '%s' "$body" | clean_text | truncate_text)"
subtitle="$(printf '%s' "$subtitle" | clean_text | truncate_text)"

log_line "event=$EVENT surface=${CMUX_SURFACE_ID:-unknown} workspace=${CMUX_WORKSPACE_ID:-unknown} body=$body"

if in_cmux && command -v cmux >/dev/null 2>&1; then
  key="$(
    printf '%s\n%s\n%s' "$EVENT" "$subtitle" "$body" \
      | (sha1sum 2>/dev/null || shasum 2>/dev/null) \
      | awk '{print $1}'
  )"
  stamp_file="${DEBOUNCE_DIR}/${key:-unknown}"
  now="$(date +%s)"
  fire=1
  if [ -f "$stamp_file" ]; then
    last="$(cat "$stamp_file" 2>/dev/null || echo 0)"
    case "$last" in ''|*[!0-9]*) last=0 ;; esac
    if [ $((now - last)) -lt "$DEBOUNCE_SECONDS" ]; then
      fire=0
      log_line "event=$EVENT debounced key=${key:-unknown}"
    fi
  fi
  printf '%s' "$now" > "$stamp_file" 2>/dev/null || true

  if [ "$fire" = "1" ]; then
    if cmux notify --title "$title" --subtitle "$subtitle" --body "$body" >/dev/null 2>>"$LOG"; then
      log_line "event=$EVENT fired=cmux-notify"
    else
      log_line "event=$EVENT failed=cmux-notify"
    fi
  fi
else
  log_line "event=$EVENT skipped=not-in-cmux-or-cmux-missing"
fi

find "$DEBOUNCE_DIR" -maxdepth 1 -type f -mmin +60 -delete 2>/dev/null || true

json_response
