# Run from the dotfiles repository root: nu --no-config-file update.nu
def main [
  --desktop  # Also install desktop dependencies from dependencies.nuon
] {
let dependencies = (open dependencies.nuon)
let dictation = $desktop and ($env.HOME | path join .config/niri/gigaam/whispers.toml | path exists)
let selected = if $dictation {
  $dependencies.common | append $dependencies.desktop | append $dependencies.dictation
} else if $desktop {
  $dependencies.common | append $dependencies.desktop
} else {
  $dependencies.common
}
let missing = ($selected | where {|dep| which $dep.command | is-empty } | get package | uniq)
if not ($missing | is-empty) {
  try {
    do --capture-errors { ^sudo pacman -S --needed ...$missing }
  } catch {
    error make {msg: $"Dependency installation failed: ($missing | str join ', ')"}
  }
}

# Generate init only for installed integrations; config.nu tolerates absent files.
let zoxide = ($env.HOME | path join .zoxide.nu)
if not (which zoxide | is-empty) and not ($zoxide | path exists) {
  let generated = (^zoxide init nushell | complete)
  if $generated.exit_code != 0 { error make {msg: "zoxide initialization failed"} }
  $generated.stdout | save --force $zoxide
}
let carapace = ($nu.cache-dir | path join carapace.nu)
if not (which carapace | is-empty) and not ($carapace | path exists) {
  mkdir $nu.cache-dir
  let generated = (^carapace _carapace nushell | complete)
  if $generated.exit_code != 0 { error make {msg: "carapace initialization failed"} }
  $generated.stdout | save --force $carapace
}
# Carapace 1.7.1 still emits positional input; Nu now binds named completion fields.
# Patch only the known generated closure, preserving the rest of an existing cache.
if ($carapace | path exists) {
  let init = (open --raw $carapace)
  let migrated = ($init | str replace 'let carapace_completer = {|spans|' 'let carapace_completer = {|place|
  let spans = $place.command
')
  if $migrated != $init {
    $migrated | save --force $carapace
  }
}

use dot_config/nushell/sing-box.nu *

# Keep individual config links: linking all of .config would replace unrelated files.
let configs = [
  .config/sing-box/config-all-proxy.json
  .config/yazi/yazi.toml
  .config/yazi/theme.toml
  .config/yazi/init.lua
  .config/yazi/keymap.toml
  .config/yazi/package.toml
  .config/yazi/plugins/picker-escape.yazi/main.lua
  .config/nushell/config.nu
  .config/nushell/sing-box.nu
  .config/nushell/push-check.nu
  .config/nushell/dropbox-sync-completions.nu
  .config/lazygit/config.yml
  .config/oh-my-posh/base.yaml
  .config/opencode/opencode.jsonc
  .pi/agent
  .unipi/config/notify
]
let scripts = (glob dot_local/bin/* | each {|file| $".local/bin/($file | path basename)"})
for relative in ($configs | append $scripts) {
  let source = ($relative | str replace '.' 'dot_' | path expand)
  let target = ($env.HOME | path join $relative)
  # Already-correct links need no confirmation; conflicts use sync.py's existing prompt.
  if ($target | path type) == 'symlink' {
    if ($target | path expand) == $source {
      continue
    }
  }
  ^python ./dot_local/bin/sync.py link $relative
  if $env.LAST_EXIT_CODE != 0 {
    error make {msg: $"Failed to link ($relative)"}
  }
}

if $dictation {
  ^sh ./etc/whispers/install.sh
  if $env.LAST_EXIT_CODE != 0 {
    error make {msg: "Whispers desktop setup failed"}
  }
}

# A desktop-specific MIME policy has no meaning on a headless server.
if ($env.XDG_CURRENT_DESKTOP? | default '' | is-not-empty) {
  ^python ./dot_local/bin/mime-defaults
  if $env.LAST_EXIT_CODE != 0 {
    error make {msg: "Failed to apply desktop MIME defaults"}
  }
}

# Install Pi if missing and reconcile its curated extension setup.
^python ./dot_pi/agent/setup.py
if $env.LAST_EXIT_CODE != 0 {
  error make {msg: "Pi setup failed; fix the reported error and rerun update.nu"}
}

# Install the pinned Git plugin once; leave Yazi optional on minimal servers.
let yazi_config = ($env.HOME | path join .config/yazi)
if not (which ya | is-empty) and not ($yazi_config | path join plugins/git.yazi/main.lua | path exists) {
  with-env {YAZI_CONFIG_HOME: $yazi_config} { ^ya pkg install }
  if $env.LAST_EXIT_CODE != 0 {
    error make {msg: "Yazi plugin installation failed; check Git/network access and rerun setup"}
  }
}

if not (which sing-box | is-empty) {
  if not ("/etc/sing-box/config.json" | path exists) {
    let available = (sb-configs)
    if ($available | length) == 1 {
      install-sing-box-config ($available | first | get path)
    } else {
      print "Run sb list, then sb apply <name-or-path> to choose a sing-box config."
    }
  } else {
    print "Keeping the installed sing-box config; use sb apply <name-or-path> to update it."
  }
}

# Hyprconf owns desktop picker setup; headless servers need neither it nor yay.
let picker = ($env.HOME | path join Documents/hyprconf/_postinstall/yazi_file_picker.sh)
if ("WAYLAND_DISPLAY" in $env) and ($picker | path exists) and not (which yay | is-empty) {
  ^sh $picker
  if $env.LAST_EXIT_CODE != 0 {
    error make {msg: "Hyprconf Yazi file picker setup failed"}
  }
}
}
