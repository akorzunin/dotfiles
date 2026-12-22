# dotfiles

Collections of my config files.

## Nushell setup (desktop or minimal server)

Install Nushell first (`sudo pacman -S --needed nushell`), then run as your normal
user from the repo root:

```sh
nu --no-config-file update.nu
nu
```

If your normal shell will not start, launch `nu --no-config-file` (for example
as your terminal's command), then run:

```sh
sh ~/Documents/dotfiles/install.sh
```

You can also run that script from Bash/sh. It starts the updater without loading
`config.nu` or `env.nu`; a working interactive Nu session is not required.
Repo module imports resolve beside the real config file, so newly pulled modules
work before setup creates their individual links. This does not hide syntax
errors: use the config-free shell to repair those.

Setup installs missing common dependencies with `sudo pacman -S --needed`, then
links the configs and scripts. No AUR helper, desktop checkout, or desktop
packages are required on a server.

### Adding dependencies

Edit [`dependencies.nuon`](dependencies.nuon) to declare packages:

```nuon
{
  common: [
    {command: python, package: python}
    {command: delta, package: git-delta}
  ]
  desktop: [
    {command: trans, package: translate-shell}
  ]
}
```

Add a row to `common` for tools needed everywhere, or `desktop` for desktop-only
tools. `command` is the executable checked on PATH; `package` is its **pacman
package name** (for example, `delta` comes from `git-delta`). Only missing commands
trigger installation; this does not perform a system upgrade or remove packages.
A failed installation stops setup before linking.

- `nu --no-config-file update.nu` (or `sh install.sh`): install `common`.
- `nu --no-config-file update.nu --desktop`: install both lists.
- `desktop-sync -pu`: pull repositories, then run the freshly pulled updater
  with both lists. `desktop-sync -u` fetches instead of pulling.

The manifest supports only official pacman packages. Desktop hooks can also use
`yay`, as in [remote dictation](#remote-dictation).

### Pi

`update.nu` also installs Pi if missing using its official installer and prepares
pinned extensions plus local npm dependencies. Model defaults and favorites come
from `dot_pi/agent/model-presets.json`; existing Codex authentication is preserved. OmniRoute uses a custom provider in `models.json`,
not an extension. Unchanged dependency installs are skipped; missing or changed
dependencies need network access and Node.js/npm (the installer can offer to
install them).
See [Pi setup](dot_pi/agent/README.md) for migration, gateway setup and updates.

### Optional integrations

- oh-my-posh, zoxide and Carapace are optional. Without them, Nu keeps its default
  prompt/completions and `cd` works normally.
- For installed zoxide/Carapace, setup generates missing init files and preserves
  existing ones. After installing either tool, rerun setup and restart Nu.
- `c` enables installed Carapace. If its cache is deleted, Nu still starts; rerun
  setup and restart Nu to restore completions.
- Other aliases require their tools only when invoked; add those tools to the
  dependency list if you want setup to install them.
- The Hyprconf picker hook runs only with a Wayland session, its checkout and `yay`.
- `desktop-sync -pu`: pull, then apply the newly pulled setup. This desktop helper
  requires the Neovim, Hyprconf and dotfiles repositories; servers can run
  `update.nu` directly.
- `dropbox-sync --setup`: create an rclone remote named `dropbox` with
  **Storage** set to **Dropbox**. The name identifies the connection, not a
  local directory; `~/Dropbox` is the separate local sync folder.
  After initialization, use `--schedule 30s` for autosync and `--check` for status.
  For setup and SSH browser authorization, see `dot_local/bin/dropbox-sync.md`.

## Default apps on Linux desktops

Edit [`dot_config/mimeapps.list`](dot_config/mimeapps.list) to set shared defaults
using `.desktop` IDs. It sets Neovim in Kitty for plain text, Markdown, and common
source formats, and mpv for common video formats. Setup registers the Neovim
launcher; both `nvim` and `kitty` must be installed. To check a file's MIME type and the
current default, run `xdg-mime query filetype ./file.md` and
`xdg-mime query default text/markdown`.

For an intentional override on one machine, create
`${XDG_CONFIG_HOME:-$HOME/.config}/mimeapps.local.list` outside the repo. Only
list the types you want to override, for example:

```ini
[Default Applications]
text/markdown=org.gnome.TextEditor.desktop;
```

Run `~/.local/bin/mime-defaults` from your desktop session to apply the change,
or rerun `update.nu` (also run by `desktop-sync -pu`). Remove the local line and
reapply to go back to the repo default.

Setup merges the repo and local defaults into the first desktop's XDG defaults
file (e.g. `~/.config/niri-mimeapps.list`). Don't edit that generated file.
Desktop-specific defaults outrank `~/.config/mimeapps.list`, so ordinary
`xdg-mime default` and GUI changes still work for **unmanaged** types but won't
replace the managed ones. If the desktop-specific file already exists and isn't
managed by dotfiles, back it up and move any `[Default Applications]` entries
you want to keep into `mimeapps.local.list` before applying.

## Remote dictation

With Hyprconf's `~/.config/niri/gigaam/whispers.toml` in place, `desktop-sync -pu`
(or `-u`) installs missing `whispers-bin` via `yay` and the `dictation` pacman
packages. Press **Mod+Shift+W** to record and again to transcribe on the workstation
and paste. **Mod+W** remains local.

Setup runs only `playbooks/gigaam/client.yaml` in `~/Documents/ansible-playbooks`
to enable the loopback SSH socket. If the playbook, private `hosts` inventory or
`.ansible_pass` is missing, setup warns and skips forwarding. Restore the files
and rerun `desktop-sync -u`. SSH needs a verified workstation host key and
non-interactive key login. Test without recording:

```sh
whispers -c ~/.config/niri/gigaam/whispers.toml cloud check
```

For automatic paste, if `/dev/uinput` is inaccessible, setup uses `sudo` to load
`uinput` at boot and install `/etc/udev/rules.d/91-whispers-<uid>.rules`. This
allows **any process running as your UID** to simulate keystrokes, without
adding you to the `input` group.

## Google Translate

`desktop-sync -pu` installs `translate-shell` with pacman when missing and links
the wrapper. Restart Nushell after pulling to load the `t` alias. Alternatively,
install `translate-shell` yourself and run `nu --no-config-file update.nu`.
`t` calls the Nushell script `~/.local/bin/translate`:

```nu
t                        # Interactive prompt; ↑/↓ for session history
t hello world            # English → Russian
t 'Привет, мир'           # Russian → English
t --to de 'Good morning'  # Override target language
t --from ru --to en 'мир' # Override both languages
"Hello\nworld" | t        # Translate piped text as one request
```

The default target uses a Russian/Latin letter majority (ties → Russian), not
full language detection. Google detects the source; use `--to` for mixed text
or other languages. In the Reedline prompt, `:to`/`:from` open Nushell's fuzzy
language picker; `:to de`/`:from ru` set codes directly, and `:auto` resets them.
Alt+Enter inserts a newline. `:copy` copies the last result using `wl-copy`.
`:help` lists commands; `:q`, Ctrl+D or Ctrl+C quits. Translation errors leave
the prompt open to retry. The last 100 inputs stay in memory only; text is sent to Google via
Translate Shell's unofficial Google backend (no API key, subject to service
changes/rate limits). Full Translate Shell output is preserved, including
pronunciation, definitions and alternatives when available; `:copy` copies this
full result too.

In the separate Hyprconf repo, `niri/config.kdl` binds **Mod+Shift+T** to the same
tool in a focused floating Kitty window. CLI translation needs Nushell,
Translate Shell and `timeout` (coreutils). The desktop shortcut additionally
needs Kitty/Niri; copying needs `wl-clipboard`. The plain `update.nu` linker
does not install translation packages on minimal servers; `desktop-sync -u` does.

## SSH inventory selector

```sh
ssh-sel.nu ~/Documents/ansible-playbooks/hosts --host dyn1
```

Omit `--host` to choose with fzf. Requires Nushell, Python 3 and OpenSSH.
The selector reads the inventory on each run and uses the host's port (default
22), dedicated `ansible_ssh_private_key_file`, and `ansible_ssh_args`,
`ansible_ssh_common_args`, `ansible_ssh_extra_args`. Quoted options such as
`ProxyCommand` and strict `UserKnownHostsFile` pins are passed through to SSH.
`--printcmd` copies the complete shell-quoted command using `wl-copy`;
`--copyid` uses the same connection options with `ssh-copy-id`.
For Vault-backed identities generated by node bootstrap, also install Ansible
(`ansible-inventory` and `ansible-vault`) and use:

```sh
ssh-sel.nu ~/Documents/ansible-playbooks/hosts --host ge2 \
  --vault-password-file ~/Documents/ansible-playbooks/.ansible_pass
```

Without that flag, it looks for `.ansible_pass` beside the supplied inventory,
then uses standard Ansible Vault configuration. The selected host's
`ansible_private_key: !vault |` is decrypted in memory and loaded into an isolated
SSH agent, with only a temporary **public** IdentityFile on disk. The agent and
public file are removed after SSH exits, including on SSH errors. Keys have a
one-hour maximum agent lifetime as a fallback if cleanup is interrupted.
`--printcmd` copies a selector invocation so it can recreate this temporary
identity; it never prints a private key or a stale temporary key path.
Another trusted machine needs the inventory, Vault credentials, and these tools,
not a manually installed private key. Keep Vault credentials separate from the
synced inventory: together they grant access to the stored accounts.

Host selection/connection options still use the flat YAML inventory, not full
Ansible group-variable/template resolution; Vault key lookup uses Ansible for
only the selected host. Server replacement must still refresh the inventory and
trusted pins; the Cherry deployment in ansible-playbooks updates its managed
`dyn1` block.

## Yazi

All shared Yazi settings live in `dot_config/yazi`; Hyprconf owns only the desktop
portal configuration that launches it. Setup also replaces old Hyprconf Yazi
symlinks (confirm when prompted).

When `ya` is installed, setup installs the pinned official Git plugin if missing
(requires Git and network access on first install). After installing Yazi later,
rerun setup. Restart Yazi to load changes.

File sizes remain visible, with Git markers inside repositories:
`M` modified/unstaged, `S` staged, `A` added, `D` deleted, `U` updated/conflicted,
`?` untracked, `!` ignored. Clean files and non-repository files have no marker;
directories reflect changes inside them.

The same config supports the portal picker: Esc cancels and double-click submits
a file only in chooser mode (`--chooser-file`); normal Yazi behavior is preserved.

## Forgotten Git pushes

Run `push-check` in Nushell to check only immediate repositories/worktrees in
`~/Documents`, and only their current branch. No recursive scanning.

```nu
push-check                     # Offline: cached remote refs
push-check --fetch             # Fetch all remotes for a fresh comparison
push-check ~/Documents/project # Check just this repository
```

Compact plain-text output avoids Nushell table truncation; repo names are bold
cyan in terminals (or when Nushell's `use_ansi_coloring` is `true`):

```text
ansible-playbooks  main  ↑2
aurora  main  ↑1 ↓3 ±1
```

- `↑N` / `↓N`: commits ahead / behind the tracked upstream. Both means diverged;
  reconcile before pushing.
- `±N`: uncommitted status entries, including untracked files.
- `?upstream` / `!upstream`: no upstream / missing upstream ref.
- `no commits yet`, `↔local`: no initial commit, local-only upstream. E.g. `a master no commits yet ±14` is repo `a`, branch
  `master`, with no committed history and 14 uncommitted entries.
- `!fetch` / `!git`: fetch / Git error; details go to stderr.

Clean, synced repos and detached HEADs (even with uncommitted changes) are
omitted; `✓ N repos` means nothing to report.
This compares upstreams, not custom push refspecs; server permissions/protected
branches can still reject a push. Nothing is committed, pulled, or pushed, and
network access happens only with `--fetch`. Symlinked directories and bare repos
are skipped.

After setup, restart Nu to load the command. In the separate Hyprconf repo,
`niri/config.kdl` binds **Mod+Shift+G** to open Kitty with `push-check`, leaving an
interactive shell open without the welcome banner for reviewing results or
manually pushing. Run
`push-check --fetch` there if you want refreshed remote state.

## sing-box

Install `sing-box` and `curl` separately if needed; setup does not install VPN tools.
Put private VPN configs in `~/.local/share/*.json`, `~/.config/sing-box/*.json`.
Use `sb list` to discover them and `sb apply <name-or-path>` to activate one.
For a complete config served over HTTPS, `sb setup [url]` accepts its URL or prompts
when omitted, downloads it and enables hourly automatic updates; `sb pull` refreshes manually. `sb current` explicitly
shows whether the config came from a file or URL; `sb active [outbound-tag]` shows
the selected outbound and protocol via the local API. See
[sing-box usage and safety details](dot_config/sing-box/README.md).
The shared desktop template's local proxy uses port `12334`.

## zapret: direct Discord / YouTube

The ISP-tested configuration, pinned-source installer, sing-box coexistence
rules, Vesktop WebRTC setting, verification notes, and rollback are saved in
[`etc/zapret`](etc/zapret/README.md). Installation is explicit and is not run by
`update.nu`; the setup preserves proxy routing for other sites.
