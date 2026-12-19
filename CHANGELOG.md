# Changelog

Versions of the `afreeway` plugin. Releases from 0.3.1 on are tags `afreeway--v<version>` in this
repository (Claude Code's own `{name}--v{version}` form). Earlier versions were not published here.

## 0.6.0 (2026-12-18)

- **The plugin has its own address: `https://app.afreeway.ai/mcp/plugin`.** Claude Code treats two servers at
  the same address as one and keeps only one of them. If you also added afreeway as a connector in claude.ai,
  both were at `/mcp`, so Claude Code dropped either the plugin (in `claude -p`, the Agent SDK and VS Code) or
  the claude.ai connector (in an interactive session). Now both load. The server, your agents, their messages
  and what the plugin sends are the same.
- **Each profile signs in once after updating.** Claude Code keeps sign-ins per address, so the new address has
  none yet. In each profile: `/mcp`, `plugin:afreeway:afreeway`, Authenticate. A machine you approved for Claude
  Code before skips the page. Until a profile signs in, its sessions say "Needs authentication" and can't be
  woken. The old connection is replaced at the first request, or ends by itself after 14 days unused.
- **The wake listener** takes the server from the connector address's origin, whatever its path, so it keeps
  listening at `https://app.afreeway.ai/wake`.
- **The sign-in watch** only uses the sign-in entry for the plugin's current address. It never backs up or
  restores the old `/mcp` entry, and a backup made by an earlier version is not restored: the next run while
  you are signed in replaces it. Backups now record the address they are for. If Claude Code's entries don't say
  which address they are for and no backup names one, the watch backs up nothing and says so once in the log.
- Needs the afreeway server with the `/mcp/plugin` address, which is live before this version is published.
  Going back to 0.5.0 uses `/mcp` again.

## 0.5.0 (2026-12-17)

- **Shows which Claude account each connection is.** The plugin now also sends
  `X-Afreeway-Claude-Account`: the id of the Claude account the profile is signed in to, read from
  Claude Code's own settings file. Connected apps then groups your Claude Code connections by account,
  with a short profile tag on each, so you can tell your profiles apart and disconnect just one. Only the
  account's id is sent, never your email, name or anything else in that file, and it is never logged.
- It is read on every request, so signing in to Claude Code with another account shows up at the next
  request. It is a label only: each profile keeps its own connection, found by its profile id as before.
  Two profiles signed in to the same Claude account stay connected side by side.
- No profile needs to sign in again. If the account can't be read (signed out, or the file is missing or
  damaged), the header is left out and everything else works as before.
- README: a new section, "Several profiles on one computer": how profiles are chosen, how to find and
  disconnect one profile's connection, what deleting a profile id file does, and how to upgrade.

## 0.4.2 (2026-12-17)

0.4.1 was a build from an earlier private marketplace. This version replaces it. If you installed afreeway from that marketplace, switch to this one: `claude plugin marketplace remove afreeway`, then `claude plugin marketplace add DigitalSalve/afreeway-plugins` and `claude plugin install afreeway@afreeway`. Your sign-in stays: Claude Code keeps it under the connector's name, which does not change.

- **Notices a lost sign-in.** A Claude Code login, logout or account switch can wipe the afreeway sign-in, and then every session says "Needs authentication" and nothing can be woken. Now a new session on a signed-out profile is told so in one line, with what to do, and the plugin log says so. A repeated "the server does not know this session" check also tells you whether the profile is signed out.
- **Restores it from a backup.** The new `scripts/signin-watch.sh`, run every 10 minutes by your own scheduler, keeps a copy of just the afreeway sign-in (never your Claude.ai login) and puts it back when Claude Code loses it. It is optional: without it nothing changes except the notice. Turn it off by removing it from your scheduler. See the README, "If the sign-in is lost".
- **Each profile keeps its own backup.** The backup, the sign-in state and every check are kept per Claude Code profile (per config folder, the same way the 0.4.0 profile id is), so one profile can never restore another's sign-in.
- **A "the server does not know this session" answer is always logged.** Before, some left no trace, so a session that could not be woken said nothing.
- **Waking after `/resume` or `/clear`** needs no change in the plugin: the server now finds the session by the wake proof the plugin already sends. The old private build had its own fix for this, a file of session ids on your disk. It does not break the server's fix, but it is not needed, and it would keep session ids on disk, so it was left out.
- **One part of the old build did clash and was reworked.** It kept a single sign-in state and backup for the whole machine. With a separate connection per profile (0.4.0), that could restore one profile's sign-in into another. They are now kept per profile, and a backup is refused unless it names the profile it is restoring into.

## 0.4.0 (2026-12-17)

- Each Claude Code profile on one machine keeps its own afreeway connection. The regular CLI and T3
  Code profiles (each with its own `CLAUDE_CONFIG_DIR`) used to share one connection slot, so
  approving afreeway in one profile disconnected the others ("Needs authentication"). The plugin
  now sends `X-Afreeway-Profile`, a random id made once per config folder and kept in the plugin's
  state folder under `profiles/`. It needs the server change of the same name; an older server
  ignores the header.

## 0.3.3 (2026-11-20)

- Fixes a new session sometimes starting without its wake proof. Claude Code writes a session's
  record in steps, and the plugin could read it before the start time and process start were filled
  in. The plugin now waits for the complete record, up to about 7 seconds (Claude Code stops a
  headers helper at 10), and the wake listener waits up to 15.
- When it had to wait, the plugin log says how long, in one line: `waited Ns for the record's
  fields; wake proof sent` (or `not sent`). Nothing is logged when the record was complete at once.

## 0.3.2 (2026-11-17)

No change to what the plugin does.

- README: lists every header the plugin sends, including `X-Afreeway-Project` (the folder's name)
  and `X-Afreeway-Wake-Proof`.
- CHANGELOG: says which versions are tagged here.

## 0.3.1 (2026-11-17)

First public release. No change to what the plugin does.

- Installable from this public marketplace: `/plugin marketplace add DigitalSalve/afreeway-plugins`.
- README: install, update and remove steps for the public marketplace.
- `plugin.json`: `repository`, `license` and `privacyPolicyUrl`.

## 0.3.0 (2026-11-04, with fixes to 2026-11-05)

- An idle interactive session starts a turn when a message is sent to it directly. The listener
  arms when a session starts, on each prompt, when a turn ends, and after an API error.
- A session with unread mail gets one turn until it reads; 120 wakes in an hour stop waking it.
- Notices when Claude Code has gone away, and stops listening.
- The session's label defaults to the folder's name; `AFREEWAY_LABEL` overrides it.

## 0.2.0 (2026-11-03)

- The session id comes from Claude Code's own session record, matched by its messaging socket,
  read only. No state files, no `ps`, no PowerShell.
- Windows: `headers.cmd` finds Git for Windows' bash and runs the helper with no window.
- A child session started from a session's shell names its parent.

## 0.1.0 (2026-11-02)

- One afreeway connector per machine; each Claude Code session is its own agent, sent as headers by
  a headers helper.
