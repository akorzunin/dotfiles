# Pi setup and model presets

## Install and reproduce

Run from the dotfiles repository root:

```sh
nu --no-config-file update.nu
```

Setup always prepares Pi. It keeps an existing installation; if Pi is absent,
[`setup.py`](setup.py) downloads and runs the official `https://pi.dev/install.sh`
installer. Downloading before execution ensures a failed download cannot be
hidden by a successful `sh` exit. The official installer manages its own release
lockfile and optional Node.js installation; installing missing Node/npm may
require an interactive terminal. Fresh installs use the current Pi release, not
a repository-pinned core version. Upgrade the core explicitly with `pi update`.

The updater installs local extension dependencies with `npm ci --omit=dev
--legacy-peer-deps`, installs global manifest pins together with exact versions,
and warms pinned `-e` caches without sending a model request. Unchanged dependency
installs are skipped using fingerprints of package.json and package-lock.json;
remove node_modules to force a reinstall. Malformed npm lockfiles containing
nonexistent outside-root paths are regenerated with `.before-dotfiles` backups.
Setup does not update unrelated packages; use `pi update --extensions` explicitly
for those. Network access is needed for missing or changed dependencies.
Pi's managed Node/npm path is included even before restarting your shell.

Setup merges the defaults and `Ctrl+P` model list from
[`model-presets.json`](model-presets.json) into the ignored `settings.json`.
To change them across machines, edit the preset file and rerun `update.nu`;
local edits to those keys are replaced on sync. Existing `auth.json`,
`models.json` and unrelated settings/packages are preserved. The first migration saves
`settings.json.before-dotfiles`. It removes legacy global UniPi/notify packages
that duplicate tools, old pi-subagents/pi-intercom packages with invalid host
runtime dependencies, and global OmniRoute loading. Their files may remain
cached but are no longer registered. Local bash-scoring dependencies are now
installed, fixing its missing `@openrouter/sdk` error.

Your credentials and gateway configuration remain machine-local; setup does not
copy them between machines. Setup links the whole agent directory into the
checkout, so keep its ignored runtime files private.

## Startup and extension updates

[`extensions.json`](extensions.json) is the shared exact-version manifest for
setup and [`pi-mode`](../../dot_local/bin/pi-mode). `always` packages are also
registered for plain `pi`; `subagent` packages are only loaded when requested. `hpi`/`hpie`/`hpis` disable discovery and load their curated list, avoiding
unrelated global extensions and notification skills.

[`local-file-links.ts`](extensions/local-file-links.ts) turns relative file links
in assistant replies into absolute `file://` links for the terminal, using the
session's working directory. It leaves the saved transcript unchanged.

Temporary `-e npm:...` sources with version ranges trigger registry checks on
every launch. Exact versions load their cached copy without those checks, so
these modes do not need `--offline`. Normal model and web requests remain enabled.
To upgrade an extension, change its version in `extensions.json` and rerun
`update.nu`. `pi update --extensions` alone does not update temporary `-e` sources.

## OmniRoute or direct Codex

OmniRoute's OpenAI-compatible endpoint works directly with Pi; no extension is
installed or required. Merge the provider from [`models.json.example`](models.json.example)
into your machine-local `~/.pi/agent/models.json`, set its `baseUrl` and model IDs
to match your gateway, and export `OMNIROUTE_API_KEY`. Do not overwrite existing
providers or commit credentials. Then run:

```nu
hpi --provider omniroute --model auto/coding
```

The gateway must be running and reachable separately. This direct connection does
not provide the extension's `/omni` commands; model IDs are maintained in models.json.
Arbitrary user-supplied `-e` extensions are still passed through unchanged.

For direct Codex subscription access, omit the extension:

```nu
pi auth login openai-codex
hpi --provider openai-codex --model <your-codex-model-id>
```

No OmniRoute endpoint or key is required for this path.

## Modes

`hpid` keeps diary sessions in `~/Dropbox/diary`, separate from `hpi -r`.
It sends no Pi system-prompt text or project instructions to the model. Active
tools still supply their normal descriptions and parameter schemas, including
`ask_user_question` in interactive sessions.
Use `hpid -r` to resume one (Tab shows diary sessions from all working directories).
Each `.jsonl` is Pi's resumable session. The matching `.md` is a readable copy
with YAML metadata and the active branch's user and assistant text, without
reasoning or tool traffic. The `model` field records the latest assistant reply's
model ID, or the selected model before the first reply. Resuming an older diary session creates its `.md` too.

Append your own Markdown under `## Notes`. The diary extension refreshes the
transcript when you open the chat, finish a reply, switch branches, or close Pi.
It preserves everything below the `<!-- notes below -->` marker
and never adds those notes to chat context. Keep the marker intact and edit after
closing the chat to avoid racing a refresh or Dropbox sync. Edits above the marker
will be replaced. Keep the `.jsonl` to retain resume support.

`hpie` (`pi-mode --explore`) is for general questions and web research. It keeps
web access, ask-user-question, notifications, and usage limits, but removes the
system prompt, built-in coding tools, MCP, skills, prompt templates, and project
context files. Sessions are ephemeral (`--no-session`): they cannot be resumed.
This does not disable provider-side retention or extension caches.
`--no-extensions` also disables the explore prompt override.

`pi-mode` uses automatic completion notifications with sound, without a
model-callable notification tool or notification skills. See
[`extensions/notify-auto/README.md`](extensions/notify-auto/README.md) for setup
and settings commands.
