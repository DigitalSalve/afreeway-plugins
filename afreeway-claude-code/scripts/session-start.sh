#!/bin/sh
# afreeway SessionStart hook. Two jobs:
# 1. Passes this session's id on to its children: Claude Code sources CLAUDE_ENV_FILE before each
#    Bash command, so a claude started there inherits AFREEWAY_PARENT_SESSION.
# 2. (0.4.2) Tells the session when this profile is signed out of afreeway. SessionStart stdout is added
#    to the model's context, so the one line printed here (AF_SIGNED_OUT_LINE, lib.sh) is the only thing
#    this hook ever prints, and only then. The status is Claude Code's own answer (af_signin_check).
#    It runs last, so a slow `claude mcp get` can never cost the parent link.
exec 4>&1 >/dev/null 2>&1
umask 077
here=$(dirname -- "$0")
. "$here/lib.sh" || exit 0

input=$(cat 2>/dev/null)

link() {
  # The hook's input first: it is this event's own, where the environment can hold a value
  # a child inherited.
  sid=$(printf '%s' "$input" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([A-Za-z0-9-]*\)".*/\1/p' | head -n 1)
  af_valid_id "$sid" || sid=${CLAUDE_CODE_SESSION_ID:-}
  if ! af_valid_id "$sid"; then
    af_log "session-start: children get no parent link: Claude Code gave no valid session id"
    return 0
  fi
  if [ -z "${CLAUDE_ENV_FILE:-}" ]; then
    af_log "session-start: children get no parent link: CLAUDE_ENV_FILE is not set"
    return 0
  fi

  # Skipped when it is already the last line, as on a resume. The id is checked above, so
  # the line holds nothing a shell would act on.
  line="export AFREEWAY_PARENT_SESSION=$sid"
  if [ "$(tail -n 1 "$CLAUDE_ENV_FILE" 2>/dev/null)" != "$line" ]; then
    printf '\n%s\n' "$line" >>"$CLAUDE_ENV_FILE" || af_log "session-start: children get no parent link: could not write CLAUDE_ENV_FILE"
  fi
}
link

# A headless run has no one to tell and must not wait on a claude invocation.
case ${CLAUDE_CODE_ENTRYPOINT:-} in
  sdk-*) ;;
  *)
    if [ "$(af_signin_check)" = signed-out ]; then
      af_log "session-start: afreeway is signed out on this profile; the session was told what to do"
      printf '%s\n' "$AF_SIGNED_OUT_LINE" >&4
    fi ;;
esac
exit 0
