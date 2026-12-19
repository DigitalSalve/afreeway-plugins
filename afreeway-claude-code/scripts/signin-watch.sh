#!/bin/sh
# afreeway sign-in watch (0.4.2; 0.6.0: only the current URL's entry). Run it every 10 minutes from your scheduler (launchd, cron, Task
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
# Which entry: Claude Code keeps one sign-in per endpoint, keyed "plugin:afreeway:afreeway|<suffix>", so after the
# 0.6.0 update (the connector moved from /mcp to /mcp/plugin) the store can hold the old URL's entry beside the new
# one under the same name. The watch only ever uses the entry for the URL in this plugin's .mcp.json: the one whose
# recorded URL (serverUrl) is that URL, compared as Claude Code compares endpoints (scheme and host case, the default
# port and a trailing slash ignored). If no afreeway entry records a URL, only the key that this profile's own backup
# for this URL names; with no such backup the watch can't tell which entry is this URL's, so it backs up and restores
# nothing, does not read the profile as signed in, and logs that once. The backup records its URL, and a backup for any
# other URL, or without one (0.5.0's, made for /mcp), is never restored; the next signed-in run replaces it. Another
# URL's entry is never backed up, restored, changed or removed.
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
url=$(af_connector_url "$here/../.mcp.json")
[ -n "$url" ] || { af_log "signin-watch: no connector URL in the plugin's .mcp.json; nothing done"; exit 0; }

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
# Shared by the three programs below: which of the store's afreeway entries are this URL's (pick), newest first.
PICK='
import sys, json
from urllib.parse import urlsplit
def norm(u):
    # an endpoint as Claude Code compares them: scheme and host case, the default port and a trailing slash ignored
    if not isinstance(u, str) or not u.strip(): return None
    try:
        s = urlsplit(u.strip()); host = s.hostname or ""; port = s.port
    except ValueError: return None
    sc = s.scheme.lower()
    if not sc or not host: return None
    if ":" in host: host = "[" + host + "]"
    if (sc, port) in (("https", 443), ("http", 80)): port = None
    ui = s.netloc.rpartition("@")[0]
    path = s.path[:-1] if s.path.endswith("/") else s.path
    return sc + "://" + (ui + "@" if ui else "") + host.lower() + (":%d" % port if port else "") + path + ("?" + s.query if s.query else "")
def ent(m, k):
    return m[k] if isinstance(m.get(k), dict) else {}
def has_token(e):
    return bool(e.get("accessToken") or e.get("refreshToken"))
def tied_key(bpath, url):
    # the key that the own backup of this profile names for this URL, or None (no backup, one from 0.5.0, or one for another URL)
    try: b = json.load(open(bpath))
    except Exception: return None
    if not isinstance(b, dict) or not isinstance(b.get("key"), str): return None
    return b["key"] if norm(b.get("url")) is not None and norm(b.get("url")) == norm(url) else None
def ambiguous(m, p, url, bpath):
    # afreeway entries exist, none records a URL, and no backup ties a key to this URL: nothing says which entry belongs to this URL
    ks = [k for k in m if k == p or k.startswith(p + "|")]
    return bool(ks) and not any(isinstance(ent(m, k).get("serverUrl"), str) for k in ks) and tied_key(bpath, url) is None
def pick(m, p, url, bpath):
    # the entries for this URL, newest first: by the URL they record; if none records one, only the key the backup ties
    ks = [k for k in m if k == p or k.startswith(p + "|")]
    want = norm(url)
    if want is None: return []
    if any(isinstance(ent(m, k).get("serverUrl"), str) for k in ks):
        ks = [k for k in ks if norm(ent(m, k).get("serverUrl")) == want]
    else:
        tied = tied_key(bpath, url)
        ks = [k for k in ks if k == tied]
    def t(k):
        v = ent(m, k).get("expiresAt")
        return v if isinstance(v, (int, float)) and not isinstance(v, bool) else 0
    return sorted(ks, key=t, reverse=True)
def mine(m, p, url, bpath):
    # (the entry to use, this URL entries): the newest with a token, else the newest
    ks = pick(m, p, url, bpath)
    live = [k for k in ks if has_token(ent(m, k))]
    return (live or ks or [None])[0], ks
'
# "present <key>" when this URL's afreeway entry has a token, "blank <key>" when it exists without one, "missing",
# "ambiguous" when afreeway entries exist but nothing ties one to this URL, or "unreadable". $1 = this profile's backup path (only read, for the key it names for this URL).
entry_status() {
  python3 -I -c "$PICK"'
try: d = json.loads(sys.stdin.read() or "{}")
except Exception: print("unreadable"); sys.exit()
m = d.get("mcpOAuth") if isinstance(d, dict) else None
if not isinstance(m, dict): m = {}
if ambiguous(m, sys.argv[1], sys.argv[2], sys.argv[3]): print("ambiguous"); sys.exit()
k, _ = mine(m, sys.argv[1], sys.argv[2], sys.argv[3])
if k is None: print("missing"); sys.exit()
print(("present " if has_token(ent(m, k)) else "blank ") + k)' "$prefix" "$url" "$1"
}
# stdin = store JSON; $1 = profile key; $2 = backup path; stdout = the backup JSON, with the profile key and the URL in it.
extract_entry() {
  python3 -I -c "$PICK"'
d = json.loads(sys.stdin.read()); m = d.get("mcpOAuth") or {}
k, _ = mine(m, sys.argv[1], sys.argv[2], sys.argv[4])
print(json.dumps({"profile": sys.argv[3], "url": norm(sys.argv[2]), "key": k, "entry": m[k]}, sort_keys=True))' "$prefix" "$url" "$1" "$2"
}
# stdin = store JSON; $1 = backup path; $2 = this profile's key; stdout = the merged store JSON. Exit 1 without output
# when the backup is another profile's or is not what it should be; exit 3 when it is for another URL, or names none
# (0.5.0): such a backup is never restored. Only this URL's entries change: the backup's, and this URL's blank ones.
merge_backup() {
  python3 -I -c "$PICK"'
b = json.load(open(sys.argv[1]))
if b.get("profile") != sys.argv[4] or not isinstance(b.get("entry"), dict) or not b.get("key"): sys.exit(1)
if norm(b.get("url")) is None or norm(b.get("url")) != norm(sys.argv[3]): sys.exit(3)
d = json.loads(sys.stdin.read() or "{}")
m = d.setdefault("mcpOAuth", {})
_, ks = mine(m, sys.argv[2], sys.argv[3], sys.argv[1])
for k in ks:
    if not has_token(ent(m, k)) and any(isinstance(ent(m, j).get("serverUrl"), str) for j in ks): del m[k]
m[b["key"]] = b["entry"]
print(json.dumps(d))' "$1" "$prefix" "$url" "$2"
}

# --- 1 and 2: back up, or restore ------------------------------------------------------------------------
store=$(store_read)
action=none
st=no-store
if [ -n "$store" ]; then
  st=$(printf '%s' "$store" | entry_status "$backup")
  case $st in
    present*)
      new=$(printf '%s' "$store" | extract_entry "$key" "$backup")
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
        mrc=$?
        if [ "$mrc" = 3 ]; then
          : # the backup is for another URL (or 0.5.0's, for /mcp): never restored; the next signed-in run replaces it
        elif [ "$mrc" = 0 ] && [ -n "$merged" ] && printf '%s' "$merged" | store_write; then
          action=restored
          af_log "signin-watch: afreeway entry restored into Claude Code's store from this profile's backup (the store had: ${st%% *})"
          notify "AgentFreeway sign-in restored" "The afreeway sign-in was put back from the backup. Open sessions: run /mcp and reconnect afreeway."
        else
          action=restore-failed
          af_log "signin-watch: restore FAILED: the backup is not this profile's or Claude Code's store could not be written"
        fi
      fi ;;
    unreadable) af_log "signin-watch: Claude Code's credentials store is not JSON this script understands; nothing done" ;;
    ambiguous)
      # once, until it changes: the marker is this profile's, beside its state file
      if [ ! -e "$state.ambiguous" ]; then
        af_log "signin-watch: can't tell which afreeway sign-in entry is this plugin's URL (the entries record no URL and no backup names one); nothing backed up or restored"
        : >"$state.ambiguous" 2>/dev/null
      fi ;;
  esac
  [ "$st" = ambiguous ] || rm -f -- "$state.ambiguous" 2>/dev/null
fi

# --- 3: status -------------------------------------------------------------------------------------------
if [ -n "${AF_STORE_FILE:-}" ]; then
  case $(store_read | entry_status "$backup") in present*) cur=signed-in ;; ambiguous) cur=unknown ;; *) cur=signed-out ;; esac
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
