# Shared by the plugin's scripts. POSIX sh: macOS, Linux, Git Bash (MSYS).
# Sourced, never run.
#
# One path. The session id comes from Claude Code's own record, read only:
# <config dir>/sessions/<pid>.json, the one whose messagingSocketPath is
# CLAUDE_CODE_MESSAGING_SOCKET. The parent comes from AFREEWAY_PARENT_SESSION, which
# the session that started this one exported through CLAUDE_ENV_FILE. Both are
# undocumented or internal to Claude Code: with no fallback, if they change, sessions
# fail with a reason in the log until the plugin is updated. See the README.

af_valid_id() {
  case $1 in
    '' | *[!A-Za-z0-9-]*) return 1 ;;
  esac
  [ "${#1}" -le 80 ]
}

# The inherited AFREEWAY_PARENT_SESSION when it is a valid session id, else nothing.
af_inherited() {
  if af_valid_id "${AFREEWAY_PARENT_SESSION:-}"; then
    printf '%s' "$AFREEWAY_PARENT_SESSION"
  fi
}

# The plugin's state folder: AFREEWAY_STATE_DIR, else $XDG_STATE_HOME/afreeway, else
# ~/.local/state/afreeway. Prints nothing when there is none. Shared by every profile.
af_state_dir() {
  sd=${AFREEWAY_STATE_DIR:-}
  if [ -z "$sd" ]; then
    sd_base=${XDG_STATE_HOME:-}
    case $sd_base in
      /*) ;;
      *) sd_base=${HOME:+$HOME/.local/state} ;;
    esac
    sd=${sd_base:+$sd_base/afreeway}
  fi
  printf '%s' "$sd"
}

# Appends one line to plugin.log: 0600, cut short past 32 KB. It says why something
# failed, and never holds a session id. Writes to stderr if there is nowhere to put it.
af_log() {
  dir=$(af_state_dir)
  if [ -z "$dir" ] || ! (umask 077 && mkdir -p -- "$dir") 2>/dev/null || [ -L "$dir/plugin.log" ]; then
    printf 'afreeway plugin: %s\n' "$1" >&2
    return 0
  fi
  log=$dir/plugin.log
  if [ -f "$log" ] && [ "$(wc -c <"$log" 2>/dev/null || echo 0)" -gt 32768 ]; then
    tail -n 100 "$log" >"$log.tmp" 2>/dev/null && mv -f -- "$log.tmp" "$log"
  fi
  printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null)" "$1" >>"$log" 2>/dev/null
  chmod 600 "$log" 2>/dev/null
  return 0
}

# Prints one line, id|pid|entrypoint|startedAt|folder|procStart, for each of Claude Code's session
# records whose messagingSocketPath is the value in AF_SOCK. folder is the last part of cwd, never the
# path. procStart is last, so a | in it stays in it. A strict JSON scan, so a partial or
# mid-write file matches nothing; only top-level fields count, so text in another field
# can't pass for one. A file past 64 KB is dropped unread: the scan would outlast Claude
# Code's 10-second limit on it. Nothing but these six fields is kept or printed.
# shellcheck disable=SC2016 # awk's own variables
AF_RECORD_AWK='
function skip() { while (i <= n && index(" \t\r\n", substr(t, i, 1)) > 0) i++ }
function str(   c, s, h) {
  if (substr(t, i, 1) != "\"") return 0
  s = ++i
  while (i <= n) {
    c = substr(t, i, 1)
    if (c == "\"") { raw = substr(t, s, i - s); i++; kind = "s"; return 1 }
    if (c < " ") return 0
    if (c == "\\") {
      c = substr(t, i + 1, 1)
      if (c == "u") {
        h = substr(t, i + 2, 4)
        if (h !~ /^[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]$/) return 0
        i += 6
      } else {
        if (index("\"\\/bfnrt", c) == 0 || c == "") return 0
        i += 2
      }
    } else i++
  }
  return 0
}
function value(depth,   c, rest) {
  if (depth > 32) return 0
  skip()
  c = substr(t, i, 1)
  if (c == "{") return object(depth + 1)
  if (c == "[") return array(depth + 1)
  if (c == "\"") return str()
  rest = substr(t, i, 40)
  if (match(rest, /^(true|false|null|-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][-+]?[0-9]+)?)/) != 1) return 0
  raw = substr(rest, 1, RLENGTH)
  kind = (raw ~ /^[0-9]+$/) ? "n" : "l"
  i += RLENGTH
  return 1
}
function array(depth) {
  i++
  skip()
  if (substr(t, i, 1) == "]") { i++; kind = "o"; return 1 }
  while (1) {
    if (!value(depth)) return 0
    skip()
    if (substr(t, i, 1) == "]") { i++; kind = "o"; return 1 }
    if (substr(t, i, 1) != ",") return 0
    i++
  }
}
function object(depth,   key) {
  i++
  skip()
  if (substr(t, i, 1) == "}") { i++; kind = "o"; return 1 }
  while (1) {
    skip()
    if (!str()) return 0
    key = raw
    skip()
    if (substr(t, i, 1) != ":") return 0
    i++
    if (!value(depth)) return 0
    if (depth == 1 && (key == "messagingSocketPath" || key == "sessionId" || key == "pid" || key == "entrypoint" || key == "procStart" || key == "startedAt" || key == "cwd")) {
      if (key in val) return 0
      val[key] = (kind == "s" || kind == "n") ? raw : ""
      typ[key] = kind
    }
    skip()
    if (substr(t, i, 1) == "}") { i++; kind = "o"; return 1 }
    if (substr(t, i, 1) != ",") return 0
    i++
  }
}
function unescape(s,   out, j, c, h) {
  out = ""
  j = 1
  while (j <= length(s)) {
    c = substr(s, j, 1)
    if (c != "\\") { out = out c; j++; continue }
    c = substr(s, j + 1, 1)
    if (c == "u") {
      h = substr(s, j + 2, 4)
      if (h ~ /^00[0-7]/) out = out sprintf("%c", hexval(substr(h, 3, 1)) * 16 + hexval(substr(h, 4, 1)))
      else out = out "\\u" h
      j += 6
      continue
    }
    if (c == "n") c = "\n"
    else if (c == "t") c = "\t"
    else if (c == "r") c = "\r"
    else if (c == "b") c = "\b"
    else if (c == "f") c = "\f"
    out = out c
    j += 2
  }
  return out
}
function hexval(c) { return index("0123456789abcdef", tolower(c)) - 1 }
function done(   base, entry, pid, started, proc, folder) {
  if (name == "" || big) return
  base = name
  sub(/.*\//, "", base)
  if (base !~ /^[0-9]+\.json$/) return
  n = length(t)
  i = 1
  split("", val)
  split("", typ)
  skip()
  if (substr(t, i, 1) != "{" || !object(1)) return
  skip()
  if (i <= n) return
  if (typ["messagingSocketPath"] != "s" || typ["sessionId"] != "s") return
  if (unescape(val["messagingSocketPath"]) != ENVIRON["AF_SOCK"]) return
  if (val["sessionId"] !~ /^[A-Za-z0-9-]+$/ || length(val["sessionId"]) > 80) return
  entry = (typ["entrypoint"] == "s" && val["entrypoint"] ~ /^[A-Za-z0-9_-]+$/) ? val["entrypoint"] : ""
  pid = (typ["pid"] == "n") ? val["pid"] : ""
  started = (typ["startedAt"] == "s" || typ["startedAt"] == "n") ? val["startedAt"] : ""
  if (started ~ /[^0-9A-Za-z.:+-]/) started = ""
  proc = (typ["procStart"] == "s" || typ["procStart"] == "n") ? val["procStart"] : ""
  folder = (typ["cwd"] == "s") ? unescape(val["cwd"]) : ""
  gsub(/\\/, "/", folder)
  sub(/\/+$/, "", folder)
  sub(/.*\//, "", folder)
  gsub(/[^ -~]|\|/, "", folder)
  print val["sessionId"] "|" pid "|" entry "|" started "|" folder "|" proc
}
FNR == 1 { done(); name = FILENAME; t = ""; big = 0 }
big { next }
length(t) + length($0) > 65536 { big = 1; t = ""; next }
{ t = t $0 "\n" }
END { done() }
'

# This profile's Claude Code config folder: CLAUDE_CONFIG_DIR, else ~/.claude. Fails when there is none.
af_config_dir() {
  if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
    cd_cfg=$CLAUDE_CONFIG_DIR
    case $cd_cfg in
      /* | [A-Za-z]:*) ;;
      *) cd_cfg=./$cd_cfg ;;
    esac
  elif [ -n "${HOME:-}" ]; then
    cd_cfg=$HOME/.claude
  else
    return 1
  fi
  printf '%s' "$cd_cfg"
}

# This profile's key: a SHA-256 of its config folder's full path (symlinks resolved). The one
# scheme everything per profile is keyed by: the profile id below and, from 0.4.2, the sign-in
# state and backup, so one profile can never restore another's sign-in. Never sent anywhere.
af_profile_key() {
  pk_cfg=$(af_config_dir) || return 1
  pk_abs=$(cd -- "$pk_cfg" 2>/dev/null && pwd -P) || pk_abs=$pk_cfg
  printf '%s' "$pk_abs" | af_sha256
}

# This profile's id, for X-Afreeway-Profile: 32 random lowercase hex characters, made
# once per Claude Code config folder, so the CLI and each T3 Code profile (its own
# CLAUDE_CONFIG_DIR) on one machine keep their own afreeway connection. Kept in the state folder
# under a hash of the config folder's full path; nothing in the config folder is written, and
# nothing about the path, the account or a token is sent. Fails, printing nothing, when it can
# be neither read nor made.
af_profile_id() {
  pf_dir=$(af_state_dir)
  [ -n "$pf_dir" ] || return 1
  pf_key=$(af_profile_key) || return 1
  pf_file=$pf_dir/profiles/$pf_key
  if [ ! -f "$pf_file" ]; then
    (umask 077 && mkdir -p -- "$pf_dir/profiles") 2>/dev/null || return 1
    pf_new=$(od -An -N16 -tx1 /dev/urandom 2>/dev/null | tr -d ' \n\r')
    af_valid_profile "$pf_new" || return 1
    pf_tmp=$pf_file.$$
    if ! (umask 077 && printf '%s\n' "$pf_new" >"$pf_tmp") 2>/dev/null; then
      rm -f -- "$pf_tmp"
      return 1
    fi
    # ln refuses an existing name: of two sessions making it at once, the first one's id stays.
    # Where hard links fail (some Windows file systems), mv, unless another session got there first.
    if ! ln -- "$pf_tmp" "$pf_file" 2>/dev/null && [ ! -f "$pf_file" ]; then
      mv -f -- "$pf_tmp" "$pf_file" 2>/dev/null
    fi
    rm -f -- "$pf_tmp"
  fi
  [ -L "$pf_file" ] && return 1
  [ -f "$pf_file" ] || return 1
  pf_id=''
  IFS= read -r pf_id 2>/dev/null <"$pf_file"
  pf_id=$(printf '%s' "$pf_id" | tr -d '\r')
  af_valid_profile "$pf_id" || return 1
  printf '%s' "$pf_id"
}

af_valid_profile() {
  case $1 in
    '' | *[!0-9a-f]*) return 1 ;;
  esac
  [ "${#1}" -eq 32 ]
}

# 0.5.0: which Claude account this profile is signed in to, for X-Afreeway-Claude-Account: the
# oauthAccount.accountUuid field of Claude Code's own settings file, <config folder>/.claude.json when
# CLAUDE_CONFIG_DIR is set, else ~/.claude.json. Read only, on every call, so a sign-in to another account
# shows at the next call. It is a label on the connection that afreeway shows its owner, never what the
# connection is found by (that is the profile id). Only that one field is read: never the email or any
# other field. Claude Code writes the file indented by two spaces, and it can be large, so the scan picks
# out the top-level "oauthAccount" object by its indent first (a JSON string can't span lines, so a line
# that starts with two spaces and that key is a top-level key) and parses only that object strictly, in a
# file whose first line is { and last is } (one cut short mid-write is not read). A
# file written another way is parsed whole only while it is 64 KB or less. Exactly one accountUuid that
# is a UUID, else nothing.
# shellcheck disable=SC2016 # awk's own variables
AF_ACCOUNT_AWK='
function skip() { while (i <= n && index(" \t\r\n", substr(t, i, 1)) > 0) i++ }
function str(   c, s, h) {
  if (substr(t, i, 1) != "\"") return 0
  s = ++i
  while (i <= n) {
    c = substr(t, i, 1)
    if (c == "\"") { raw = substr(t, s, i - s); i++; kind = "s"; return 1 }
    if (c < " ") return 0
    if (c == "\\") {
      c = substr(t, i + 1, 1)
      if (c == "u") {
        h = substr(t, i + 2, 4)
        if (h !~ /^[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]$/) return 0
        i += 6
      } else {
        if (index("\"\\/bfnrt", c) == 0 || c == "") return 0
        i += 2
      }
    } else i++
  }
  return 0
}
function value(depth, acct,   c, rest) {
  if (depth > 32) return 0
  skip()
  c = substr(t, i, 1)
  if (c == "{") return object(depth + 1, acct)
  if (c == "[") return array(depth + 1)
  if (c == "\"") return str()
  rest = substr(t, i, 40)
  if (match(rest, /^(true|false|null|-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][-+]?[0-9]+)?)/) != 1) return 0
  kind = "l"
  i += RLENGTH
  return 1
}
function array(depth) {
  i++
  skip()
  if (substr(t, i, 1) == "]") { i++; kind = "o"; return 1 }
  while (1) {
    if (!value(depth, 0)) return 0
    skip()
    if (substr(t, i, 1) == "]") { i++; kind = "o"; return 1 }
    if (substr(t, i, 1) != ",") return 0
    i++
  }
}
# acct: this object is the oauthAccount object. In a whole file, the top-level object (depth 1) has it.
function object(depth, acct,   key) {
  i++
  skip()
  if (substr(t, i, 1) == "}") { i++; kind = "o"; return 1 }
  while (1) {
    skip()
    if (!str()) return 0
    key = raw
    skip()
    if (substr(t, i, 1) != ":") return 0
    i++
    if (!value(depth, whole && depth == 1 && key == "oauthAccount")) return 0
    if (acct && key == "accountUuid") { seen++; found = (kind == "s") ? raw : "" }
    skip()
    if (substr(t, i, 1) == "}") { i++; kind = "o"; return 1 }
    if (substr(t, i, 1) != ",") return 0
    i++
  }
}
NR == 1 { first = $0 }
/[^ \t\r]/ { last = $0 }
small && length(t) + length($0) > 65536 { small = 0; t = "" }
small { t = t $0 "\n" }
inb && /^  \},?[ \t\r]*$/ { b = b "}\n"; inb = 0; next }
inb { b = b $0 "\n"; next }
/^  "oauthAccount"[ \t]*:[ \t]*\{[ \t\r]*$/ { blocks++; inb = 1; b = "{\n"; next }
BEGIN { small = 1 }
END {
  seen = 0
  found = ""
  # a file cut short or not one object (a write in progress, or not this format) is not read
  if (blocks == 1 && !inb && first ~ /^\{[ \t\r]*$/ && last ~ /^\}[ \t\r]*$/) { t = b; whole = 0; acct0 = 1 }
  else if (blocks == 0 && small) { whole = 1; acct0 = 0 }
  else exit
  n = length(t)
  i = 1
  skip()
  if (substr(t, i, 1) != "{" || !object(1, acct0)) exit
  skip()
  if (i <= n || seen != 1) exit
  found = tolower(found)
  if (found !~ /^[0-9a-f]+-[0-9a-f]+-[0-9a-f]+-[0-9a-f]+-[0-9a-f]+$/) exit
  print found
}
'

af_valid_account() {
  case $1 in
    *[!0-9a-f-]*) return 1 ;;
    [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f]-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) return 0 ;;
  esac
  return 1
}

# This profile's Claude account id (see AF_ACCOUNT_AWK), lower case. Fails, printing nothing, when the
# file is missing or unreadable, or holds no single valid one. Never logs the value.
af_claude_account() {
  if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
    ca_file=$(af_config_dir)/.claude.json || return 1
  elif [ -n "${HOME:-}" ]; then
    ca_file=$HOME/.claude.json
  else
    return 1
  fi
  [ -f "$ca_file" ] && [ -r "$ca_file" ] || return 1
  ca_id=$(LC_ALL=C awk "$AF_ACCOUNT_AWK" "$ca_file" 2>/dev/null) || return 1
  af_valid_account "$ca_id" || return 1
  printf '%s' "$ca_id"
}

# Runs that over the records in CLAUDE_CONFIG_DIR, else ~/.claude, for the value in $1.
# Only <pid>.json; the .key files beside them are never opened. We never write there.
af_record_lines() {
  cfg=$(af_config_dir) || return 0
  sock=$1
  set -- "$cfg"/sessions/[0-9]*.json
  [ -f "$1" ] || return 0
  AF_SOCK=$sock LC_ALL=C awk "$AF_RECORD_AWK" "$@" 2>/dev/null
}

# SHA-256 of stdin as 64 lowercase hex characters, with whichever tool is here. Fails, printing
# nothing, when none works. The input never goes in a tool's arguments.
af_sha256() {
  af_in=$(cat; printf x)
  af_in=${af_in%x}
  for af_tool in 'shasum -a 256' sha256sum 'openssl dgst -sha256'; do
    command -v "${af_tool%% *}" >/dev/null 2>&1 || continue
    # shellcheck disable=SC2086 # the tool and its flags
    af_h=$(printf '%s' "$af_in" | $af_tool 2>/dev/null) || continue
    case $af_tool in
      openssl*) af_h=${af_h##*= } ;;
      *) af_h=${af_h%% *} ;;
    esac
    case $af_h in
      '' | *[!0-9a-f]*) continue ;;
    esac
    if [ "${#af_h}" -eq 64 ]; then
      printf '%s' "$af_h"
      return 0
    fi
  done
  return 1
}

# The proof a listener is this session's, from fields of its record: $1 procStart, $2 startedAt,
# $3 messagingSocketPath. The one place this string is built: the helper sends the result on signed-in
# calls and the wake hook presents it, so they can't drift. Never log the result or its inputs.
# Fails, printing nothing, when a field is missing or nothing can hash.
af_wake_proof() {
  [ -n "$1" ] && [ -n "$2" ] && [ -n "$3" ] || return 1
  printf 'afreeway-wake-proof-v1\n%s\n%s\n%s' "$1" "$2" "$3" | af_sha256
}

# True on Git Bash and the like, where $PPID is an MSYS pid and the record's is a Windows
# one (pidDomain win32:...), so they can't be compared.
af_is_windows() {
  case $(uname -s 2>/dev/null) in
    MINGW* | MSYS* | CYGWIN*) return 0 ;;
  esac
  return 1
}

# The parent of $PPID when $PPID is a shell, from /proc: a dash that runs the helper
# without exec stands between it and Claude Code. Only a shell, or a child claude run
# directly by its parent would pass for it. Prints nothing where there is no /proc.
# AF_PROC is for the tests.
af_shell_parent() {
  stat=${AF_PROC:-/proc}/$PPID/stat
  [ -r "$stat" ] || return 0
  line=''
  IFS= read -r line <"$stat"
  comm=${line#*\(}
  comm=${comm%\)*}
  case $comm in
    sh | dash | bash | ash | zsh | ksh | mksh | busybox) ;;
    *) return 0 ;;
  esac
  # shellcheck disable=SC2086 # the fields after the name: state, then ppid
  set -- ${line##*\) }
  case ${2:-} in
    '' | *[!0-9]*) return 0 ;;
  esac
  printf '%s' "$2"
}

# The label: AFREEWAY_LABEL when it is 1-40 printable ASCII characters, else the working
# directory's name (cut to 40).
af_session_label() {
  if [ -n "${AFREEWAY_LABEL:-}" ]; then
    clean=$(af_clean_label "$AFREEWAY_LABEL")
    if [ "$clean" = "$AFREEWAY_LABEL" ]; then
      printf '%s' "$clean"
      return 0
    fi
  fi
  # The session's folder, from its record ($1). This script's own folder is the plugin's.
  af_clean_label "${1:-$(basename -- "$PWD")}"
}

# Printable ASCII only, at most 40 characters; empty when nothing is left.
af_clean_label() {
  printf '%s' "$1" | LC_ALL=C tr -cd ' -~' | cut -c1-40
}

# The surface this Claude Code runs in, for X-Afreeway-Surface: CLAUDE_CODE_ENTRYPOINT (cli,
# claude-desktop, sdk-ts, ...) or, when that is unset, $1, the entrypoint from Claude Code's
# record, as one lowercase token of a-z 0-9 -, at most 32 characters, starting with a letter,
# plus "+remote" when CLAUDE_CODE_REMOTE is "true" (a cloud session). Prints nothing and fails
# when neither leaves a valid token. Display only; the server never trusts it.
af_surface() {
  s=$(printf '%s' "${CLAUDE_CODE_ENTRYPOINT:-${1:-}}" | LC_ALL=C tr 'A-Z' 'a-z' | LC_ALL=C tr -cd 'a-z0-9-' | cut -c1-32)
  case $s in
    [a-z]*) ;;
    *) return 1 ;;
  esac
  [ "${CLAUDE_CODE_REMOTE:-}" = true ] && s=$s+remote
  printf '%s' "$s"
}

af_json_escape() {
  printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

# --- sign-in state (0.4.2) -----------------------------------------------------------------------------
# The plugin's connector, as Claude Code names it.
AF_SERVER=plugin:afreeway:afreeway

# The connector's URL in the plugin's .mcp.json ($1), or nothing. Since 0.6.0 it is https://app.afreeway.ai/mcp/plugin:
# its own path, because Claude Code keeps only one of two servers at the same URL, and a claude.ai connector to
# afreeway uses /mcp.
af_connector_url() {
  sed -n 's|.*"url"[[:space:]]*:[[:space:]]*"\(https*://[^"]*\)".*|\1|p' "$1" 2>/dev/null | head -n 1
}

# The origin (scheme, host and port) of a connector URL under /mcp ($1: /mcp, /mcp/plugin, /mcp/..., /mcp?...), or nothing.
af_connector_origin() {
  printf '%s\n' "$1" | sed -n 's|^\(https*://[^/?#]*\)/mcp\([/?].*\)\{0,1\}$|\1|p' | head -n 1
}

# The file that records whether this profile is signed in: <state dir>/signin/<profile key>.state.
# One per profile (config folder), so a signed-out profile never reads as another's. Fails when
# there is no state folder or key.
af_signin_state_file() {
  ss_dir=$(af_state_dir)
  [ -n "$ss_dir" ] || return 1
  ss_key=$(af_profile_key) || return 1
  printf '%s' "$ss_dir/signin/$ss_key.state"
}

# Asks Claude Code whether this profile is signed in to the afreeway connector. Prints signed-in,
# signed-out or unknown, and records the first two in this profile's state file (shared with
# signin-watch.sh). It is Claude Code's own answer: this never reads its credentials store, so it
# never sees a token. The helper answers {} to this probe (AFREEWAY_STATUS_PROBE) and logs nothing.
af_signin_check() {
  if ! command -v claude >/dev/null 2>&1; then printf 'unknown'; return 0; fi
  sc_out=$(cd "${HOME:-/}" && AFREEWAY_STATUS_PROBE=1 claude mcp get "$AF_SERVER" 2>&1)
  case $sc_out in
    *"Needs authentication"*) sc_cur=signed-out ;;
    *Connected*) sc_cur=signed-in ;;
    *) sc_cur=unknown ;;
  esac
  if [ "$sc_cur" != unknown ] && sc_file=$(af_signin_state_file); then
    (umask 077 && mkdir -p -- "${sc_file%/*}" && printf '%s\n' "$sc_cur" >"$sc_file") 2>/dev/null
  fi
  printf '%s' "$sc_cur"
}

# The one line a session is told when this profile is signed out. Fixed text, no ids.
AF_SIGNED_OUT_LINE="afreeway: this profile is signed out of AgentFreeway, so this session is not on the freeway and cannot be woken. Say 'authenticate afreeway' here, or run /mcp, pick afreeway, Authenticate; approve in the browser. Open sessions then need /mcp, reconnect."
