# antigravity-cmux-notify

Antigravity hook scripts for sending cmux notifications when Google
Antigravity CLI is running inside a cmux terminal.

## Why the old Gemini setup does not work

Antigravity does not use Gemini CLI's old `settings.json` hook shape. It reads a
`hooks.json` file from a customization directory such as a workspace `.agents/`
directory or `~/.gemini/config/`.

Antigravity hooks also must write valid JSON to stdout. If a notification
command prints anything else to stdout, Antigravity treats the hook as invalid.

## Files

- `.agents/hooks.json` - workspace hook configuration for this project.
- `hooks/antigravity-cmux-notify.sh` - notification hook script.
- `examples/hooks.global.json` - template for a user-level install.

## Install for this workspace

From this repository:

```bash
chmod +x hooks/antigravity-cmux-notify.sh
```

Then restart Antigravity CLI in this workspace. Antigravity should discover
`.agents/hooks.json`.

## Install globally

Copy `examples/hooks.global.json` to:

```bash
~/.gemini/config/hooks.json
```

Replace `/absolute/path/to/antigravity-cmux-notify` with this repository's
absolute path, then make the script executable:

```bash
chmod +x /absolute/path/to/antigravity-cmux-notify/hooks/antigravity-cmux-notify.sh
```

Restart Antigravity CLI after changing hooks.

## What it notifies

- `Stop`: sends an "Antigravity" notification when the execution loop stops.
- `PostToolUse`: sends an error notification only when a completed tool reports
  an error.

The script only fires when it detects a cmux environment or socket. It logs to
`/tmp/antigravity-cmux-notify.log`.

## Configuration

Environment variables:

- `CMUX_NOTIFY_LOG`: log path. Default: `/tmp/antigravity-cmux-notify.log`.
- `CMUX_NOTIFY_DEBOUNCE`: duplicate suppression window in seconds. Default: `3`.
- `CMUX_NOTIFY_TITLE_MAX`: maximum subtitle/body length. Default: `180`.

## Verify

Run a direct hook test from inside a cmux terminal:

```bash
printf '{"terminationReason":"model_stop","fullyIdle":true,"workspacePaths":["/tmp/example"]}' \
  | ./hooks/antigravity-cmux-notify.sh Stop
```

Expected stdout:

```json
{"decision":"allow","reason":""}
```

Then check cmux's notification panel and the log:

```bash
tail -n 20 /tmp/antigravity-cmux-notify.log
```
