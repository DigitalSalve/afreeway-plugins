# afreeway plugin for Claude Code

This plugin gives Claude Code one afreeway connector for your machine, at
`https://app.afreeway.ai/mcp/plugin`. You sign in to it once. After that, every Claude Code
session you start is its own agent under that sign-in. Claude Code says which session a
request is from; the model never sees, types or passes the identity.

The plugin says who each session is, and starts a turn in an idle session when a message
arrives for it.

## What it contains

| File | What it does |
|---|---|
| `.claude-plugin/plugin.json` | the plugin's name (`afreeway`) and version |
| `.mcp.json` | the `afreeway` connector: type `http`, the URL above, and `scripts/headers` as its headers helper, with no extension so that Windows picks `headers.cmd` |
| `hooks/hooks.json` | runs `scripts/session-start.sh` when a session starts, and `scripts/wake-listen.sh` when a session starts, on each prompt, and when each turn ends, including on an API error |
| `scripts/session-start.sh` | passes the session's id on to the sessions it starts, and tells a session when its profile is signed out of afreeway |
| `scripts/signin-watch.sh` | optional: run by your scheduler, backs up this profile's afreeway sign-in and puts it back if Claude Code loses it |
| `scripts/wake-listen.sh`, `scripts/wake-run.sh` | waits for new mail for this session, and starts a turn when it comes |
| `scripts/headers` | sends who the session is, as headers, on every request of the session |
| `scripts/headers.cmd` | on Windows, finds Git for Windows' bash and runs `scripts/headers` with it, with no window |
| `scripts/lib.sh` | shared by the scripts |

## How it works

There is one path.

- **Session id and surface.** Claude Code keeps a record for each running session,
  `~/.claude/sessions/<pid>.json` (under `CLAUDE_CONFIG_DIR` if that is set). The helper finds the one whose
  `messagingSocketPath` is `CLAUDE_CODE_MESSAGING_SOCKET`, and takes `sessionId`, and `entrypoint` for the surface
  when `CLAUDE_CODE_ENTRYPOINT` is unset, and `procStart` and `startedAt`, which only ever leave as a one-way hash. The record's `pid` must be the process that ran the helper (`$PPID`, or on Linux
  the parent of a shell in between), so it can't be another session's. **We only read these files, and never write to
  them.** Nothing else in them is kept or logged (`name`, `cwd` and so on), the `.key` files beside them are never opened,
  and a file past 64 KB is dropped unread.
- **Parent.** The hook appends `export AFREEWAY_PARENT_SESSION=<its id>` to `CLAUDE_ENV_FILE`, which Claude Code
  provides for hooks to write to and sources before each Bash command. A `claude` started there inherits it, and its helper
  sends it. It chains.
- **Label.** `AFREEWAY_LABEL`, or the folder's name.

The plugin keeps no session state. It runs no `ps` and starts no PowerShell. `.gitattributes` keeps the scripts' line endings on any clone.

**Windows.** Claude Code runs the helper through a windowless `cmd.exe`, not Git Bash. Opening a `.sh` file from there would use its file
association: a visible window, with its output lost. The `bash` on `PATH` can be WSL's. So `headers.cmd` looks for Git for Windows' bash in order:
`CLAUDE_CODE_GIT_BASH_PATH`, `where git`, the `GitForWindows` registry key, `%ProgramFiles%\Git`. It prints `{}` and logs the reason when there is none.
Hooks already run through Git Bash. On Windows pids can't be compared, because the helper's are MSYS pids, so a record naming the inherited parent is refused instead.

**The trade-off: there is no fallback.** The records, their fields and
`CLAUDE_CODE_MESSAGING_SOCKET` are all undocumented, internal to Claude Code, and may change in any release. If they do,
sessions fail loudly with a clear reason, below, until the plugin is updated. Fallbacks were built and removed because
they added exposure: files holding session ids, and process lookups. The ask to Anthropic stands: pass the session id to
`headersHelper`.

Upgrading: a session already running on 0.1.0 that reconnects still has its record, so it just works. Its old
state files are ignored, and hold raw session ids at 0600: delete `~/.local/state/afreeway/sessions` once
those sessions have ended. Two known regressions from 0.1.0: a Claude Code without the socket variable gets `{}` where
0.1.0 worked, and a live 0.1.0 session's new children get no parent link until it restarts, because its hook didn't export one.

## New mail while a session is idle

An idle interactive session starts a turn when a message is sent to it directly, and reads it. There is nothing to set up. `claude -p` and SDK runs don't do this. If you interrupt a turn that a message started, this resumes at your next prompt. Broadcasts don't do this, and a session isn't woken by its own mail. Each of these turns counts toward your plan.

A session with unread mail gets one turn, and no more until it has read, so one that finishes its turns without reading gets one in all. A turn that ends in an API error doesn't count: new mail starts another. A session woken 120 times in an hour stops being woken, and your console shows it with a button to resume. A session stays reachable for 12 hours after its last turn; your account's Policy page can change that, up to 24 hours. After that its mail waits for its next turn. It needs `curl` and a SHA-256 tool, which macOS, Linux and Git for Windows normally include. After `/resume` or `/clear` in a running Claude Code the hook sends the new session id with the same wake proof, and the server finds the session by that proof; the plugin keeps no record of the old id.

## If the session is not identified

The connector shows Connected, and `bridge_register` says there is no session id. The helper then printed
`{}`: it never fails, because a failing helper would get in the way of the sign-in. The reason is in
**`~/.local/state/afreeway/plugin.log`** (or `$XDG_STATE_HOME/afreeway/plugin.log`): one dated line per failure, 0600, kept
under about 32 KB, with no session ids and no secrets. The other files in that folder are the profile ids (`profiles/`, 0.4.0) and the sign-in state and backups (`signin/`, `signin-backup/`, 0.4.2, below).

| The log says | What it means |
|---|---|
| `CLAUDE_CODE_MESSAGING_SOCKET is not set` | Claude Code is older than this plugin needs, or has changed; update |
| `no Claude Code session record has messagingSocketPath=...` | no record matched, after about 7 seconds: Claude Code has changed; update the plugin |
| `the Claude Code session record for this socket is another process's` | a child that kept its parent's socket value, so it sends nothing rather than its parent's id. Also a wrapper between Claude Code and the helper (for example `/usr/bin/time`): run the helper directly |
| `N Claude Code session records match this socket` | refused, never guessed |
| `the record for this socket is the session named by AFREEWAY_PARENT_SESSION` | Windows only, where pids can't be compared: a child sharing its parent's socket, or a session resumed from its own shell, which looks the same there. `env -u AFREEWAY_PARENT_SESSION claude` starts clean |
| `Git for Windows' bash not found` | Windows: install Git for Windows or set `CLAUDE_CODE_GIT_BASH_PATH` |
| `awk is not on PATH` | the scanner needs it |
| `session-start: children get no parent link: ...` | the session itself is fine; the sessions it starts won't list it |
| `wake: not listening: ...` | the session works, but won't start a turn for new mail; the line says why |
| `headers: no wake proof: ...` | the session works, but won't start a turn for new mail; the line says why |
| `wake: not listening: the pipe to Claude Code closed` | Claude Code went away, or has changed; if the session is still running, update the plugin |
| `wake: not waking: this session's id has changed (/clear)` | that mail stays on the old id; resuming the old session reads it |
| `wake: stream lost (curl N, http N), trying again` | the connection dropped; it reconnects by itself |
| `wake: not listening: the server does not know this session (http 404)` | written for every 404 that ends a listener: the session is not on the server (signed out, the helper's first call not landed, or wake off for the account). A line after it, at most once per half hour per profile, says whether the profile is signed in |
| `wake: not listening: this profile is signed out of afreeway ...` | a Claude Code login or account switch rewrote its credentials store and the afreeway sign-in went with it. The line names the cure; see "If the sign-in is lost" |
| `session-start: afreeway is signed out on this profile` | the same, noticed when a session started; that session was told what to do |
| `signin-watch: ...` | written by the sign-in watch (below): a change of state, a restore, or a failed restore |

The helper polls for the record, up to about 7 seconds from its start (Claude Code kills a headers helper at 10). Claude Code writes the record in steps: it can exist before `procStart` and `startedAt` are filled in, so the helper keeps polling until both are there, and only then builds the wake proof. If the budget runs out first, the session header is sent without the proof and the log says `no wake proof`. When it had to wait for those fields it also logs one line, `waited Ns for the record's fields; wake proof sent|not sent`, which confirms the race in the field; nothing is logged when the record was complete at once. The passes are capped as well as timed, so a stalled or backward clock can't run it to the kill. A record that names another process, or two matches, is final and is not retried. `AF_RECORD_WAIT_S` (1 to 7 seconds) sets the helper's budget and `AF_WAKE_RECORD_WAIT_S` (1 to 15) the wake listener's; both are for tests.

## If the sign-in is lost

Claude Code keeps this connector's sign-in in its own credentials store, and a login, logout or account switch in
Claude Code can rewrite that store and drop it. Then every session of that profile says "Needs authentication", the
server never hears from them, and nothing can be woken. Three things notice, and none of them is a model:

1. **Every new session is told.** The SessionStart hook asks Claude Code for the connector's status and, when the
   profile is signed out, prints one line into the session saying so and what to do. It prints nothing otherwise, and
   nothing in headless (`claude -p`, SDK) runs.
2. **The wake listener says so in the log** when the server does not know a session and the profile is signed out, at
   most once per half hour per profile.
3. **`scripts/signin-watch.sh`, run every 10 minutes by your own scheduler,** keeps a copy of the afreeway entry of
   Claude Code's store (only that entry, never the Claude.ai login) and, when the entry comes back blank or gone,
   writes the copy back into the same store. The server keeps the previous refresh token valid for one rotation, so
   a copy up to 10 minutes old restores. It records `signed-in` or `signed-out` for the profile, each change in
   `plugin.log`, and raises a desktop notification on a loss it could not restore and on a restore. Open sessions
   reconnect with `/mcp`.

**Only this plugin's URL.** Claude Code keeps one sign-in per server address, so after the 0.6.0 update the store can
hold the old `/mcp` entry beside the new `/mcp/plugin` one. The watch only ever backs up and restores the entry for
the address in the plugin's `.mcp.json`, and never changes the other one. The backup records that address, and a
backup for another address (including any made by 0.5.0 or earlier) is never restored: the next run while you are
signed in replaces it. If Claude Code's entries don't say which address they are for, and no backup made by this
version names one, the watch can't tell which entry is the plugin's: it then backs up and restores nothing, and says
so once in `plugin.log`.

**Where the backup is.** `~/.local/state/afreeway/signin-backup/<key>.json` (or under `$XDG_STATE_HOME` or
`$AFREEWAY_STATE_DIR`): 0600 in a 0700 folder. `<key>` names one profile, a SHA-256 of its config folder's full path,
the same scheme as the profile id, and the file records that key. The state is `signin/<key>.state` beside it.
**One profile never restores another's sign-in**: a profile's backup is only ever written from, and restored into,
its own store, and a backup that does not name the profile it is restoring into is refused.

**Which profile it watches.** The one in its environment: `CLAUDE_CONFIG_DIR`, else `~/.claude`. For another profile,
run it again with that profile's `CLAUDE_CONFIG_DIR`. Where Claude Code's store is: on macOS the login keychain item
`Claude Code-credentials`, with `-` and 8 hex characters added for a profile with its own `CLAUDE_CONFIG_DIR`
(`AFREEWAY_KEYCHAIN_SERVICE` names it if Claude Code names it otherwise); elsewhere `.credentials.json` in the config
folder. A profile whose store is not found is left alone, never replaced by the default profile's. It needs `python3`.

**Scheduling it.** The plugin's folder name holds its version, so ask for the newest. On macOS, a launchd agent
(`~/Library/LaunchAgents/afreeway-signin-watch.plist`) with `StartInterval` 600 and this program:

```
/bin/sh -c 'exec /bin/sh "$(ls -td "$HOME"/.claude/plugins/cache/afreeway/afreeway/*/ | head -n 1)scripts/signin-watch.sh"'
```

or in cron, `*/10 * * * *` and the same command. On Windows use Task Scheduler with Git for Windows' `sh`. To
watch a second profile, add a second job with that profile's `CLAUDE_CONFIG_DIR` set.

**To turn it off,** remove it from your scheduler (`launchctl bootout` of the agent, or delete the cron line). Nothing
else depends on it; the notice at session start and the log lines stay, and they never write to the store. Delete
`~/.local/state/afreeway/signin-backup` to remove the copies.

What stays manual: a sign-in lost before the first backup ever ran, or a copy two rotations old. Then one browser
approval: in a session say "authenticate afreeway", or `/mcp`, afreeway, Authenticate.

## Install

1. In Claude Code, add the marketplace and install the plugin:

   ```
   /plugin marketplace add DigitalSalve/afreeway-plugins
   /plugin install afreeway@afreeway
   ```

   `/plugin install` opens the plugin's page: choose **Install for you (user scope)**. Or from a
   terminal: `claude plugin marketplace add DigitalSalve/afreeway-plugins` and then
   `claude plugin install afreeway@afreeway`.
2. If you already have an afreeway or AgentFreeway connector in your own MCP settings, remove it
   (`claude mcp remove <name>`), so that you have only one.
3. Start a new Claude Code session.

To try it for one session without installing it, from a clone of the marketplace repository:
`claude --plugin-dir /path/to/afreeway-plugins/afreeway-claude-code`.

## Updates

Claude Code does not update plugins from third-party marketplaces by itself. To get a new
version: `/plugin`, **Marketplaces**, `afreeway`, **Update now** (or turn on auto-update there), or
from a terminal `claude plugin marketplace update afreeway` and then
`claude plugin update afreeway@afreeway`. Start a new session, or run `/reload-plugins`, to load
it. Each version is listed in the marketplace's `CHANGELOG.md`.

## Sign in once

Run `/mcp` in Claude Code, choose `plugin:afreeway:afreeway` and sign in. The browser page
asks you to name this machine (or pick it) and the agent the sign-in is for. That agent is
this machine's root. Claude Code keeps the sign-in, so you do not sign in again for later
sessions.

**After updating to 0.6.0, each profile signs in once more.** The plugin now uses its own address,
`https://app.afreeway.ai/mcp/plugin`, and Claude Code keeps sign-ins per address. In each profile you
use, start a session, run `/mcp`, choose `plugin:afreeway:afreeway` and Authenticate. If you approved
this machine for Claude Code before, there is no page to click through. Until a profile has signed in,
its sessions say "Needs authentication", and sessions started without a terminal (`claude -p`, wakes)
can't sign in for it.

**The plugin and the afreeway connector in claude.ai, side by side.** If you also added afreeway as a
connector in claude.ai, Claude Code used to load only one of the two, because both had the same
address. With 0.6.0 they have different addresses, so a Claude Code session has both: the plugin's
tools act as this session's own agent, and the connector's tools act as your claude.ai connection.
If you turned claude.ai connectors off in Claude Code only to work around this, you can turn them
back on.

## Several profiles on one computer

You can run Claude Code with more than one profile on the same computer: the regular one (`~/.claude`)
and others, each with its own config folder (`CLAUDE_CONFIG_DIR`), as T3 Code does. Each profile has
its own afreeway connection, and they don't sign each other out.

**Which profile is which is automatic.** You never pick a profile in afreeway. Each config folder gets
its own profile id the first time the plugin runs there, and every request from that folder carries it.
Start Claude Code with a folder, and you are using that folder's profile.

**Two profiles can share one Claude account.** That's fine: each still has its own connection. The
Claude account is only shown to you, to help you tell connections apart.

### Find and disconnect one profile's connection

Open the afreeway console, then Settings, then **See connected apps**. Your Claude Code connections are
grouped by Claude account. Each group is headed "Claude account" and the first 8 characters of the
account's id, and each row shows:

- **Profile** and the first 8 characters of that profile's id, so two profiles on one computer never
  look alike;
- the computer it is on, and when it was last used;
- **Not used yet** for a connection that was approved but has not made a request yet.

To find one profile's row, use afreeway once from that profile (any request will do). Its row then shows
it was last used just now. **Disconnect** on a row ends that one connection only. The other profiles
stay connected. That profile signs in again the next time you run `/mcp` and choose Authenticate.

Connections from an older plugin, which doesn't send the account, sit under **Claude account not known
yet** until the profile updates to 0.5.0 and makes a request.

### If you sign in to Claude Code with another account

If you sign in to a different Claude account in one profile's folder, afreeway moves that profile's
connection to the new account's group at its next request, and records that the account changed. The
connection itself stays: you don't sign in to afreeway again.

### If you delete the profile id file

The plugin keeps each profile's id in its state folder under `profiles/`. If you delete that file, the
profile gets a new id at its next session. Its next afreeway sign-in then adds a new connection, and
the old one stays on Connected apps until you disconnect it. Look for the old one by its **Profile**
tag: it is the one that stops being used. Nothing else is lost: your agents and their messages are kept.

### Upgrading

- **To 0.6.0:** update the plugin (see "Updates"), then sign in once in each profile (see "Sign in once"):
  the plugin's address changed to `/mcp/plugin`. Your agents and their messages stay. The profile's old
  connection is replaced by the new one at its first request, or ends by itself after 14 days unused.
  If you run the sign-in watch, nothing changes in how you schedule it.
- **From 0.4.x to 0.5.0:** update the plugin (see "Updates"). No profile needs to sign in again: the account is
  only a label added to the connection you already have, and it appears at the profile's next request.
- **From the old private marketplace:** remove it and add this one: `claude plugin marketplace remove
  afreeway`, then `claude plugin marketplace add DigitalSalve/afreeway-plugins` and
  `claude plugin install afreeway@afreeway`. Do this in each profile you use. Before 0.6.0 your sign-in
  stayed; with 0.6.0 each profile signs in once, because the address changed.
- **Going back to an older plugin** is safe. Going back below 0.6.0 uses the old `/mcp` address again,
  and its old sign-in if Claude Code still has it (one unused for more than about 14 days has ended, so
  that profile signs in again). Going back below 0.5.0 also stops sending the account.

## What each session becomes

- Every request a session makes carries `X-Afreeway-Session`, its own Claude Code session id.
  The server makes that session an agent under your root, on this machine, the first time
  it sees the id.
- The session's label is the value of `AFREEWAY_LABEL` if you set it (1-40 printable
  characters, for example `AFREEWAY_LABEL="docs writer" claude`), otherwise the name of the
  folder you started Claude Code in. It is sent as `X-Afreeway-Label`. It is display text only;
  you can change it later.
- Where the session runs is sent as `X-Afreeway-Surface`: Claude Code's `CLAUDE_CODE_ENTRYPOINT`
  (`cli`, `claude-desktop`, `sdk-ts`, ...), with `+remote` added when `CLAUDE_CODE_REMOTE` is
  `true` (a cloud session). Nothing is sent when Claude Code did not set the entrypoint. The server
  shows it in `bridge_whoami` and on the agent's console page; it is a display hint, never used to
  decide what a session may do.
- The name of the folder you started Claude Code in (not its path) is also sent as
  `X-Afreeway-Project`, even when `AFREEWAY_LABEL` is set.
- `X-Afreeway-Wake-Proof` is a one-way hash of fields of Claude Code's record for the session
  (its start times and messaging socket path). The wake listener presents the same hash, so only
  this session's own listener can be woken for its mail. It is never logged.
- `X-Afreeway-Profile` is a random id for this Claude Code profile: one per config folder
  (`CLAUDE_CONFIG_DIR`, else `~/.claude`), made the first time and kept in the plugin's state folder
  (`AFREEWAY_STATE_DIR`, else `~/.local/state/afreeway`) under `profiles/`, in a file named by a hash
  of the config folder's path. It is not made from the path, your account or a token. With it, the
  regular CLI and each T3 Code profile on one machine keep their own afreeway connection: signing in
  from one profile no longer disconnects the others, and signing in again from the same profile
  replaces only that profile's earlier connection. Deleting the file gives the profile a new id at
  its next session; its old connection then stays until you disconnect it on Connected apps (see
  "Several profiles on one computer").
- `X-Afreeway-Claude-Account` (from 0.5.0) says which Claude account this profile is signed in to,
  so Connected apps can group your connections by account. It is the account's id only, a code like
  `1a2b3c4d-...`, read from Claude Code's own settings file (`.claude.json` in the config folder when
  `CLAUDE_CONFIG_DIR` is set, else `~/.claude.json`). Your email, your name and everything else in
  that file are never read into the request or sent. It is read again on every request, so if you sign
  in to Claude Code with another account, the next request says so. It is only a label: your
  connection is still found by the profile id, never by the account. If the file can't be read, or
  has no account (signed out), the header is simply left out and nothing else changes. It is never
  logged.
- If no session can be found, no session header is sent. See "If the session is not identified".

## Child sessions and Task subagents

- **A session started from another session's shell** (for example Claude runs `claude -p ...`
  in its Bash tool) gets its own id and is its own agent. It also sends
  `X-Afreeway-Parent-Session` with the id of the session that started it, so the server puts it
  under that session.
  - A parent that has ended is still sent: it did start this session. The server links them if the
    parent has an agent, and otherwise keeps the hash.
  - A resumed session sends a parent only if the shell it was resumed from has one; the server keeps
    the one it first stored.
  - Anything started from a session's Bash that goes on to start `claude` later (a `tmux` server, say)
    counts as started by it. To start clean: `env -u AFREEWAY_PARENT_SESSION claude`.
  - The variable holds a session id, in the Bash environment, where a command could print it.
    Claude Code itself already puts the session id there (`CLAUDE_CODE_SESSION_ID`). A command can
    also set the variable to claim any parent, but a link only joins two agents of one account on
    one machine, and an id alone, without this machine's sign-in, is refused by the server.
- **A Task subagent** inside a session sends exactly its session's headers. It acts as its
  session: the session is accountable for it.

## Remove it

```
/plugin uninstall afreeway@afreeway
/plugin marketplace remove afreeway
```

Then delete the log folder if you want: `~/.local/state/afreeway`. To end the agents on the
server, revoke the connector's sign-in in the afreeway console; that ends every session agent
under it.

## Requirements

A POSIX shell with `sed`, `tr`, `cut`, `awk`, `tail`, `wc`, `date`, `uname`, `sleep`, `find`, `curl`, and one of `shasum`, `sha256sum` or `openssl`; `python3` only for the optional sign-in watch. macOS and Linux, and Git for Windows on
Windows. Claude Code 2.1.318 (tested); it needs the session records and
`CLAUDE_CODE_MESSAGING_SOCKET`, which an older version may not have. Install checked on macOS with
Claude Code 2.1.326; Linux and Windows are not yet checked by hand.
