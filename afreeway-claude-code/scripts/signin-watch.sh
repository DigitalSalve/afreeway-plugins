#!/bin/sh
# afreeway sign-in watch (0.4.2). Run it every 10 minutes from your scheduler (launchd, cron, Task
# Scheduler: see the README, "If the sign-in is lost"); it is also safe to run by hand.
#
# Claude Code keeps this connector's OAuth sign-in in its own credentials store, and a login, logout or
# account switch can rewrite that store and drop it. This script keeps Claude Code's store as the live
# copy and its OAuth in charge. Each run, for ONE profile (the Claude Code config folder named by
# CLAUDE_CONFIG_DIR, else ~/.claude):
#   1. reads that profile's store and, when the afreeway entry holds a token, copies only that entry
#      (never the Claude.ai login) to this profile's backup, when it changed;
#   2. when the entry is blank or gone and this profile has a backup, writes the backup entry back into
#      the same store (the server keeps the previous refresh token valid for one rotation, so a copy up
#      to a run old restores);
#   3. asks Claude Code for the connector's status, and records signed-in / signed-out in the profile's
#      state file, each change in plugin.log, and a desktop notification on a loss or a restore.
#
# One profile never touches another's: the backup is <state dir>/signin-backup/<profile key>.json (0600 in
# a 0700 folder), keyed like the profile id (lib.sh af_profile_key), it records its own key, and a restore
# is refused unless that key is this profile's. To watch several profiles, run it once for each with that
# profile's CLAUDE_CONFIG_DIR.
#
# Where the store is: macOS, the login keychain item "Claude Code-credentials", with "-<8 hex>" added for a
# profile with its own CLAUDE_CONFIG_DIR (override: AFREEWAY_KEYCHAIN_SERVICE); elsewhere
# $CLAUDE_CONFIG_DIR/.credentials.json, else ~/.claude/.credentials.json. A profile whose store is not found
# is left alone: the default profile's store is never used as a stand-in.
# Needs python3 (JSON only ever on stdin and stdout, so no token is in an argument, a log or a state file).
# AF_STORE_FILE=<path> makes it work on that file instead of the real store (tests).
# To turn it off: remove it from your scheduler. Nothing else in the plugin depends on it.
umask 077
here=$(dirname -- "$0")
. "$here/lib.sh" || exit 0
PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

notify() {
  command -v osascript >/dev/null 2>&1 && osascript -e "display notification \"$2\" with title \"$1\"" >/dev/null 2>&1
  command -v notify-send >/dev/null 2>&1 && notify-send "$1" "$2" >/dev/null 2>&1
  return 0
}

command -v python3 >/dev/null 2>&1 || { af_log "signin-watch: python3 is not on PATH; nothing done"; exit 0; }
dir=$(af_state_dir)
[ -n "$dir" ] || exit 0
key=$(af_profile_key) || { af_log "signin-watch: could not work out this profile's key; nothing done"; exit 0; }
bdir=$dir/signin-backup
(umask 077 && mkdir -p -- "$bdir") 2>/dev/null && [ -d "$bdir" ] && [ ! -L "$bdir" ] || { af_log "signin-watch: the backup folder can't be used; nothing done"; exit 0; }
chmod 700 "$bdir" 2>/dev/null
backup=$bdir/$key.json
state=$(af_signin_state_file) || exit 0
(umask 077 && mkdir -p -- "${state%/*}") 2>/dev/null
prefix=${AF_SERVER_KEY_PREFIX:-$AF_SERVER}

# --- the store -----------------------------------------------------------------------------------------
svc=''
creds=''
if [ -n "${AF_STORE_FILE:-}" ]; then
  creds=$AF_STORE_FILE
elif [ "$(uname -s)" = Darwin ]; then
  svc=${AFREEWAY_KEYCHAIN_SERVICE:-}
  if [ -z "$svc" ]; then
    svc="Claude Code-credentials"
    if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
      sfx=$(printf '%s' "$CLAUDE_CONFIG_DIR" | af_sha256 | cut -c1-8)
      svc=$svc-$sfx
    fi
  fi
else
  cfg=$(af_config_dir) || exit 0
  creds=$cfg/.credentials.json
fi

# The store's JSON on stdout; nothing when there is none.
store_read() {
  if [ -n "$creds" ]; then [ -f "$creds" ] && cat "$creds" 2>/dev/null; return 0; fi
  security find-generic-password -s "$svc" -w 2>/dev/null
}
# stdin = the whole store JSON to write. On macOS the item is updated in place, keeping its account,
# through `security -i` with the value as hex on stdin, so no token is in an argument.
store_write() {
  if [ -n "$creds" ]; then
    sw_tmp=$creds.tmp.$$
    cat >"$sw_tmp" 2>/dev/null && chmod 600 "$sw_tmp" && mv -f -- "$sw_tmp" "$creds" || { rm -f -- "$sw_tmp"; return 1; }
    return 0
  fi
  sw_acct=$(security find-generic-password -s "$svc" 2>/dev/null | sed -n 's/^ *"acct"<blob>="\(.*\)"$/\1/p' | head -n 1)
  : "${sw_acct:=${USER:-$(id -un)}}"
  sw_hex=$(od -An -tx1 | tr -d ' \n')
  [ -n "$sw_hex" ] || return 1
  printf 'add-generic-password -U -a "%s" -s "%s" -X %s\n' "$sw_acct" "$svc" "$sw_hex" | security -i >/dev/null 2>&1
}

# --- JSON (python3; the JSON only on stdin and stdout) --------------------------------------------------
# "present <key>" when the afreeway entry has a token, "blank <key>" when it exists without one, "missing",
# or "unreadable".
entry_status() {
  python3 -I -c '
import sys, json
p = sys.argv[1]
try: d = json.loads(sys.stdin.read() or "{}")
except Exception: print("unreadable"); sys.exit()
m = d.get("mcpOAuth") or {}
hit = [k for k in m if k == p or k.startswith(p + "|")]
if not hit: print("missing"); sys.exit()
k = hit[0]; v = m[k] or {}
print(("present " if (v.get("accessToken") or v.get("refreshToken")) else "blank ") + k)' "$prefix"
}
# stdin = store JSON; $1 = profile key; stdout = the backup JSON, with the profile key in it.
extract_entry() {
  python3 -I -c '
import sys, json
p = sys.argv[1]; d = json.loads(sys.stdin.read()); m = d.get("mcpOAuth") or {}
k = [k for k in m if k == p or k.startswith(p + "|")][0]
print(json.dumps({"profile": sys.argv[2], "key": k, "entry": m[k]}, sort_keys=True))' "$prefix" "$1"
}
# stdin = store JSON; $1 = backup path; $2 = this profile's key; stdout = the merged store JSON. Fails
# without output when the backup is another profile's or is not what it should be.
merge_backup() {
  python3 -I -c '
import sys, json
b = json.load(open(sys.argv[1]))
if b.get("profile") != sys.argv[3] or not isinstance(b.get("entry"), dict) or not b.get("key"): sys.exit(1)
d = json.loads(sys.stdin.read() or "{}")
m = d.setdefault("mcpOAuth", {})
p = sys.argv[2]
for k in [k for k in list(m) if k == p or k.startswith(p + "|")]:
    if not ((m[k] or {}).get("accessToken") or (m[k] or {}).get("refreshToken")): del m[k]
m[b["key"]] = b["entry"]
print(json.dumps(d))' "$1" "$prefix" "$2"
}

# --- 1 and 2: back up, or restore ------------------------------------------------------------------------
store=$(store_read)
action=none
st=no-store
if [ -n "$store" ]; then
  st=$(printf '%s' "$store" | entry_status)
  case $st in
    present*)
      new=$(printf '%s' "$store" | extract_entry "$key")
      if [ -n "$new" ] && [ "$new" != "$(cat "$backup" 2>/dev/null)" ]; then
        tmp=$backup.tmp.$$
        if (umask 077 && printf '%s\n' "$new" >"$tmp") 2>/dev/null && mv -f -- "$tmp" "$backup" 2>/dev/null; then
          chmod 600 "$backup" 2>/dev/null
          action=backed-up
        else
          rm -f -- "$tmp"
          af_log "signin-watch: could not write the backup"
        fi
      fi ;;
    blank* | missing)
      if [ -s "$backup" ] && [ ! -L "$backup" ]; then
        merged=$(printf '%s' "$store" | merge_backup "$backup" "$key")
        if [ -n "$merged" ] && printf '%s' "$merged" | store_write; then
          action=restored
          af_log "signin-watch: afreeway entry restored into Claude Code's store from this profile's backup (the store had: ${st%% *})"
          notify "AgentFreeway sign-in restored" "The afreeway sign-in was put back from the backup. Open sessions: run /mcp and reconnect afreeway."
        else
          action=restore-failed
          af_log "signin-watch: restore FAILED: the backup is not this profile's or Claude Code's store could not be written"
        fi
      fi ;;
    unreadable) af_log "signin-watch: Claude Code's credentials store is not JSON this script understands; nothing done" ;;
  esac
fi

# --- 3: status -------------------------------------------------------------------------------------------
if [ -n "${AF_STORE_FILE:-}" ]; then
  case $(store_read | entry_status) in present*) cur=signed-in ;; *) cur=signed-out ;; esac
else
  cur=$(af_signin_check)
fi
if [ "$cur" != unknown ]; then
  prev=$(cat "$state" 2>/dev/null || echo none)
  if [ "$cur" != "$prev" ]; then
    printf '%s\n' "$cur" >"$state" 2>/dev/null
    af_log "signin-watch: afreeway is $cur on this profile (was $prev)"
    if [ "$cur" = signed-out ] && [ "$action" != restored ]; then
      notify "AgentFreeway sign-in lost" "No backup could restore it. In a session say 'authenticate afreeway', or run /mcp, afreeway, Authenticate."
    elif [ "$cur" = signed-in ] && [ "$prev" != none ] && [ "$action" != restored ]; then
      notify "AgentFreeway sign-in restored" "afreeway is signed in again. Open sessions: run /mcp and reconnect afreeway."
    fi
  fi
fi
exit 0
