def ll [a: path = "."] {
  ls --long --all $a | select name type size modified mode user group
}
alias - = cd -
alias l = lazygit
alias ld = lazydocker
alias n = nvim
alias f = fzf
def --env --wrapped y [...args: string] {
  let tmp = (mktemp)
  ^yazi ...$args --cwd-file $tmp
  let dir = (open --raw $tmp)
  rm --force $tmp
  if ($dir | is-not-empty) { cd $dir }
}
def cl [] { clear; reset }
alias py = python
alias t = ^translate
alias h = htop
# List processes by resident memory usage
def memtop [count: int = 10] {
  ps -l
  | sort-by mem -r
  | where name != nu
  | first $count
  | select pid name cpu mem command
  | reverse
}
# Select a process with fzf and terminate it (Esc cancels).
def fkill [] {
  let result = (ps -l
    | select pid name cpu mem command
    | into string mem
    | to tsv
    | ^fzf --header-lines=1 --delimiter '\t' --prompt 'Kill 🔪> '
    | complete)
  if $result.exit_code != 0 or ($result.stdout | str trim | is-empty) {
    return
  }
  let pid = ($result.stdout | split row "\t" | first | into int)
  kill $pid -s 9
  print $'💀 ($pid)'
}
alias fk = fkill

# Close Kitty windows on the focused Niri workspace, not shared Kitty processes.
#
# Use one ID filter at a time. Combine it with --list to preview the windows that would close.
def --wrapped kill-kitty [
  --help (-h)       # Show usage.
  --list (-l)       # List matching windows without closing them.
  ...args: string   # -e/--exclude ID ... or -o/--only ID ...
] {
  if $help { return (help kill-kitty) }

  # Nushell list-valued flags require brackets; parse the space-separated IDs here.
  let mode = ($args | get -o 0)
  let ids = if $mode == null {
    []
  } else {
    let values = ($args | skip 1)
    if ($mode not-in ['-e' '--exclude' '-o' '--only']) or ($values | is-empty) or (
      $values | any {|id| $id !~ '^[0-9]+$' }
    ) {
      error make {msg: 'Use kill-kitty [--list] [--exclude ID ... | --only ID ...] with one filter and numeric window IDs.'}
    }
    $values | each {|id| $id | into int }
  }

  let workspace = (^niri msg --json workspaces | from json | where is_focused | get -o 0.id)
  if $workspace == null {
    error make {msg: "No focused Niri workspace"}
  }

  let windows = (^niri msg --json windows | from json | where {|window|
    $window.workspace_id == $workspace and (
      $window.app_id == 'kitty' or ($window.pid != null and (
        ($"/proc/($window.pid)/exe" | path expand | path basename) == 'kitty'
      ))
    )
  })
  let targets = match $mode {
    '-e' | '--exclude' => { $windows | where {|window| $window.id not-in $ids } }
    '-o' | '--only' => { $windows | where {|window| $window.id in $ids } }
    _ => $windows
  }
  if $list { return ($targets | select id app_id title) }

  # Close the focused window last: it may be running this command.
  for window in ($targets | sort-by is_focused) {
    ^niri msg action close-window --id $window.id
  }
}

alias o = xdg-open
def batt [] {
  upower -i /org/freedesktop/UPower/devices/battery_BAT0
  | grep -E "state|to full|percentage"
}
alias battery = batt
alias b = batt
alias lsgpu = lspci -d ::03xx

$env.EDITOR = "nvim"
$env.PAGER = "/usr/bin/less"
$env.LESS = "-R --mouse --wheel-lines=3"
$env.SYSTEMD_PAGER = $env.PAGER
$env.SYSTEMD_LESS = $env.LESS
$env.PATH = ($env.PATH | prepend ($nu.home-dir | path join '.local/bin'))
$env.PATH = ($env.PATH | append '~/.npm-global/bin')
$env.PATH = ($env.PATH | append '~/go/bin')
$env.PATH = ($env.PATH | append '~/.local/share/pnpm')
$env.PATH = ($env.PATH | prepend ($nu.home-dir | path join '.pi/agent/bin'))
if not (which oh-my-posh | is-empty) {
  oh-my-posh init nu --config ~/.config/oh-my-posh/base.yaml
}
# Keep ordinary cd available on servers without zoxide.
def --env z [dir: directory = "~"] { cd $dir }
source (if ("~/.zoxide.nu" | path exists) { "~/.zoxide.nu" } else { null })
alias cd = z
alias dt = zsh -c date
alias nn = nvim ~/.config/niri/config.kdl
alias nc = config nu

# Resolve the config symlink before importing siblings: git pulls can add modules
# before update.nu has created their individual ~/.config/nushell links.
const config_dir = (path self | path expand | path dirname)
use ($config_dir | path join sing-box.nu) *
use ($config_dir | path join push-check.nu)
use ($config_dir | path join wt.nu)
use ($config_dir | path join dropbox-sync-completions.nu) *

# Render diagnostic metadata only at display time, preserving records in $ans.last.
$env.config.hooks.display_output = {|| sb-display }

# Config discovery works without a running service; outbound selection uses its API.
def sb [
  action: string@sb-actions = "list",
  outbound?: string@sb-arguments,
  --mode: string@sb-test-modes = "quick" # quick, udp, bandwidth, stability, full
  --attempts: int = 20 # Number of fresh connections in stability tests.
  --bytes: int = 5000000 # Bytes per download/upload sample.
  --threads: int = 0 # Auto: 4 workers, or 1 for bandwidth/full.
  --json # Use standard Nushell display instead of the diagnostic report.
] {
  let api = "http://127.0.0.1:9091"
  match $action {
    "on" | "enable" => { ^sudo systemctl enable --now sing-box.service }
    "off" | "disable" => { ^sudo systemctl disable --now sing-box.service }
    "restart" => { ^sudo systemctl restart sing-box.service }
    "status" => { ^systemctl status sing-box.service --no-pager }
    "logs" => { ^journalctl -u sing-box.service -e --no-pager }
    "list" | "configs" => { sb-configs }
    "current" => { sb-current }
    "active" => { sb-active ($outbound | default "proxy") }
    "setup" => { sb-setup $outbound }
    "pull" => { sb-pull }
    "apply" => {
      if ($outbound | is-empty) { sb-apply } else { sb-apply $outbound }
    }
    "test" => { sb-test ($outbound | default "proxy") --mode $mode --attempts $attempts --bytes $bytes --threads $threads --json=$json }
    "test-all" => { sb-test-all --mode $mode --attempts $attempts --bytes $bytes --threads $threads --json=$json }
    "outbounds" => {
      let response = (^curl --fail-with-body --silent --show-error --noproxy "*" ...(sb-api-headers) $"($api)/proxies" | complete)
      if $response.exit_code != 0 {
        print ($response.stderr | str trim)
        error make {msg: "Could not connect to the sing-box API; is sing-box running?"}
      }
      $response.stdout | from json | get proxies
    }
    "change" | "use" | "select" => {
      if ($outbound | is-empty) {
        error make {msg: "Usage: sb use <outbound-tag>"}
      }
      let config_matches = (sb-configs | where {|file|
        $file.name == $outbound or $file.name == $"($outbound).json"
      })
      if not ($config_matches | is-empty) {
        print $"Tip: to load this config file, run sb apply ($outbound). Selection uses case-sensitive outbound tags, not filenames."
      }
      let payload = ({name: $outbound} | to json --raw)
      let response = (^curl --fail-with-body --silent --show-error --noproxy "*" --max-time 5 ...(sb-api-headers) --request PUT --header "Content-Type: application/json" --data $payload $"($api)/proxies/proxy" | complete)
      if $response.exit_code != 0 {
        print ($response.stderr | str trim)
        if $response.exit_code == 7 {
          error make {msg: "Cannot reach the local sing-box API. Run sb apply <config> to load a config and start the service, or sb on to start the installed config."}
        }
        print ($response.stdout | str trim)
        error make {msg: $"Could not select outbound '($outbound)'. Use an exact tag from sb outbounds; to load a file use sb apply <config>."}
      }
      print $"Selected ($outbound)"
    }
    _ => {
      error make {msg: "Usage: sb [list|current|active [outbound-tag]|setup [url]|pull|apply [name-or-path]|on|off|restart|status|logs|test [outbound-tag]|test-all|outbounds|use <outbound-tag>]"}
    }
  }
}
$env.ANI_CLI_HIST_DIR = $env.HOME + "/Dropbox/ani-cli"
$env.BAT_STYLE = "plain"
$env.BAT_THEME = "ansi"
def lsblk [] {
    ^lsblk -o NAME,FSTYPE,TYPE,SIZE,MOUNTPOINTS,UUID
    | bat -l conf
}
def pf [] {
  let reply = (input --default "y" "Do you want to continue? (Y/n): ")
  if $reply in ["yes" "Y" "y"] {
      sudo systemctl poweroff
  } else {
      print "Aborted."
  }
}
alias sus = systemctl suspend
alias rb = reboot
alias ts = sudo timeshift-gtk
# create system backup
alias tsb = sudo timeshift --create --comments "Before system update" --tags O
alias record-selection = zsh -c 'wf-recorder -g "$(slurp)" -f a.mp4'
alias gp = git pull
alias gpr = git pull --rebase
alias gf = git fetch
alias gl = git log --oneline --graph --all --decorate --color
alias upd = sudo pacman -Syyu
alias task = go-task
let ru_en_mapping = {
    'й': 'q' 'ц': 'w' 'у': 'e' 'к': 'r' 'е': 't' 'н': 'y' 'г': 'u' 'ш': 'i'
    'щ': 'o' 'з': 'p' 'х': '[' 'ъ': ']' 'ф': 'a' 'ы': 's' 'в': 'd' 'а': 'f'
    'п': 'g' 'р': 'h' 'о': 'j' 'л': 'k' 'д': 'l' 'ж': ';' 'э': "'" 'я': 'z'
    'ч': 'x' 'с': 'c' 'м': 'v' 'и': 'b' 'т': 'n' 'ь': 'm' 'б': ',' 'ю': '.'
    'ё': '`'
    'Й': 'Q' 'Ц': 'W' 'У': 'E' 'К': 'R' 'Е': 'T' 'Н': 'Y' 'Г': 'U'
    'Ш': 'I' 'Щ': 'O' 'З': 'P' 'Х': '{' 'Ъ': '}' 'Ф': 'A' 'Ы': 'S' 'В': 'D'
    'А': 'F' 'П': 'G' 'Р': 'H' 'О': 'J' 'Л': 'K' 'Д': 'L' 'Ж': ':' 'Э': '"'
    'Я': 'Z' 'Ч': 'X' 'С': 'C' 'М': 'V' 'И': 'B' 'Т': 'N' 'Ь': 'M' 'Б': '<'
    'Ю': '>' 'Ё': '~'
}
$env.config = (
    $env.config
    | upsert hooks.pre_execution [ {||
        $env.repl_commandline = (commandline)
        if ($env.repl_commandline =~ '^\P{ascii}') {
          let wm = if ('NIRI_SOCKET' in $env) {
            'niri'
          } else if ('HYPRLAND_INSTANCE_SIGNATURE' in $env) {
            'hyprland'
          } else {
            'unknown'
          }
          if $wm == 'unknown' {
            print "Error: unsupported or undetected window manager"
            return
          }
          print $"Swapping layout for ($wm): " -n
          if $wm == 'niri' {
            niri msg action switch-layout 0
          } else {
            hyprctl switchxkblayout all 0
          }
          let fixed_cmd = ($env.repl_commandline
            | split chars
            | each {|c|
              $ru_en_mapping
              | get -o $c
              | default $c
            } | str join
          )
          exec nu -e $"$env.config.show_banner = false; ($fixed_cmd)"
        }
    } ]
)

def desktop-sync [
  --pull (-p)    # Pull repositories instead of fetching
  --update (-u)  # Install missing dependencies and apply dotfiles links
] {
  def check_repo [repo_path: path, name: string, pull: bool] {
    print -n $"(ansi green)($name) config:(ansi reset)"
    let sync_result = (if $pull {
      git -C $repo_path pull --rebase --autostash | complete
    } else {
      git -C $repo_path fetch | complete
    })
    if $sync_result.stderr != '' { print --stderr -n $sync_result.stderr }
    if $sync_result.exit_code != 0 {
      error make {msg: $"Failed to sync ($name)"}
    }
    print -n $" (git -C $repo_path rev-parse --abbrev-ref HEAD) "
    print -n $"(git -C $repo_path status --porcelain=v2 -b |
      find branch.ab | parse '{a} {branch} {ab}' | get ab | to text
    )"
    git -C $repo_path status -s
    print ""
  }
  check_repo ~/.config/nvim/ "Neovim" $pull
  check_repo ~/Documents/hyprconf/ "Hyprland" $pull
  check_repo ~/Documents/dotfiles/ "Dotfiles" $pull
  if $update {
    # Load setup and its dependency list from disk so -pu uses the freshly pulled version.
    cd ~/Documents/dotfiles/
    try {
      do --capture-errors { ^nu --no-config-file update.nu --desktop }
    } catch {
      error make {msg: "Dotfiles update failed"}
    }
  }
}

def ff-compress [file: path, out?: string, --crf (-c): int = 23] {
  print $"Compressing ($file) to ($out | default $'($file).out.mp4')"
  ffpb -i $file -vcodec libx264 -crf $crf ($out | default $"($file).out.mp4")
}

def fl [] {
  do --ignore-errors {
    nautilus . e> /dev/null
  }
}

# Alt+. inserts the previous command's last whitespace-delimited word.
# No history cycling or quote parsing; use a shell-aware tokenizer if needed.
$env.config.keybindings = ($env.config.keybindings | append {
  name: insert_last_argument
  modifier: alt
  keycode: char_.
  mode: [emacs vi_insert]
  event: {
    send: executehostcommand
    cmd: 'history | last 1 | each {|entry| commandline edit --insert ($entry.command | str trim | split row --regex "\\s+" | last) } | ignore'
  }
})

# F2 converts one pasted Bash command, not a script or shell expressions.
def bash-to-nu [] {
  let parts = (commandline | str trim | split row --regex '[ \t]+\\[ \t]*\r?\n')
  if ($parts | length) < 2 or ($parts | any {|part| $part =~ '\n|\\$' }) {
    return
  }

  let body = ($parts | str join (char newline))
  commandline edit --replace $"\(($body)\)"
}

$env.config.keybindings = ($env.config.keybindings | append {
  name: bash_to_nu
  modifier: none
  keycode: f2
  mode: [emacs vi_insert]
  event: { send: executehostcommand, cmd: 'bash-to-nu' }
})

# History search
def hs [
  --execute (-e)  # Execute the command instead of copying it
] {
  let command = history
      | get command
      | reverse
      | to text
      | fzf
      | str trim --right
  if ($command | is-empty) {
    return
  }
  $command | wl-copy
  if $execute {
    print $"Executing: ($command)"
    nu -c $command
  } else {
    print $"Copying: ($command)"
  }
}
alias mpv = mpv --ao=pulse

def vesktop-release-audio [] {
  pactl --format=json list sink-inputs
  | from json
  | where {|stream| (($stream.properties | get -o "application.name") == "Chromium") and (($stream.properties | get -o "application.process.binary") == "electron") }
  | get index
  | each {|id| ^pactl kill-sink-input $id }
  | ignore
}
alias vra = vesktop-release-audio

# Open recent project
def po [
  --editor (-e): string = "code"
  --projectsdir (-p): path = "~/Documents"
] {
  let projects_dir = ($projectsdir | path expand)
  let selected_project = (
      ls $projects_dir
      | each {|e|
        let git_date = do --ignore-errors {
          git -C $e.name log -1 --format=%cI e> /dev/null | into datetime
        }
        return {
          ...$e,
          last_git_commit_date: ($git_date | default $e.modified),
        }
      }
      | sort-by last_git_commit_date -r
      | update name {$in | split column '/' | get ($in | columns | last) | last }
      | update last_git_commit_date {$in | date humanize }
      | each { |row| $"($row.name)\t($row.last_git_commit_date)" }
      | to text
      | fzf --delimiter '\t' --with-nth 1
      | str trim
  )
  if ($selected_project | is-empty) {
    return
  }
  let project_name = ($selected_project | split row "\t" | get 0)
  let projects_path = ($projects_dir | path join $project_name | path expand)
  if ($editor in ["code", "zeditor"]) {
    ^$editor $projects_path
    return
  }
  if ($editor == "kitty") {
    ^kitty --detach $projects_path
    return
  }
  # for terminal editors
  nu -e ($editor + " " + $projects_path + "; exit 0")
  return
}
alias pre-commit = uvx prek
alias pin = uvx prek install
alias pu = uvx prek uninstall
alias pa = uvx prek run --all-files
alias pd = pnpm dev
alias pt = pnpm tsc
alias logs = journalctl -xb --reverse
$env.config.history = {
    file_format: sqlite
    max_size: 1000000
    sync_on_enter: true
    isolation: true
}
def nt [msg: string = 'Done!'] {
    notify-send $msg
    let sound = ($env.PI_NOTIFY_SOUND? | default ($nu.home-dir | path join '.unipi/config/notify/complete.wav'))
    if not ($sound | path exists) { return }
    let players = if $nu.os-info.name == 'macos' { ['afplay'] } else { ['pw-play', 'paplay', 'aplay'] }
    for player in $players {
        if (which $player | is-empty) { continue }
        let result = (^$player $sound | complete)
        if $result.exit_code == 0 { return }
    }
}
def nt-hist [] {
    dunstctl history | from json | get data | select message.data | get 'message.data' | first | each {|e| $e | str replace -a -r '<.+?>' ""} | reverse
}
def _type [q: string, --all(-a)] {
    if $all {
      which -a $q | to yaml | bat -l yaml
      return
    }
    which $q | to yaml | bat -l yaml
}

# Enable optional completions lazily with `c`.
def --env enable-carapace [] {
  if (which carapace | is-empty) {
    print "Carapace is not installed; keeping Nushell completions."
    return
  }
  let cache = $"($nu.cache-dir)/carapace.nu"
  if not ($cache | path exists) {
    print "Run nu --no-config-file update.nu from the dotfiles repo, then restart Nu and run c."
    return
  }
  $env.CARAPACE_BRIDGES = 'zsh,fish,bash,inshellisense'
  # source is parsed before execution; a missing cache must not block startup.
  source (if ($"($nu.cache-dir)/carapace.nu" | path exists) { $"($nu.cache-dir)/carapace.nu" } else { null })
}
alias c = enable-carapace

# run gui app from terminal and then close it
def --wrapped gui [...cmd: string] {
  if ($cmd | is-empty) {
    error make { msg: "Usage: gui <command> [args...]" }
  }
  ^sh -c 'nohup setsid "$@" >/dev/null 2>&1 &' sh ...$cmd
  sleep 100ms
  if ("KITTY_WINDOW_ID" in $env) {
    ^kitty @ close-window --self
  } else {
    exit
  }
}
def with-proxy [cmd: closure, proxy: string = "http://localhost:12334"] {
  with-env {
    http_proxy: $proxy
    https_proxy: $proxy
    no_proxy: ($env.no_proxy? | default "localhost,127.0.0.1,::1")
  } $cmd
}
def --wrapped hpi [...args: string] {
  with-proxy { pi-mode --default ...$args }
}
def --wrapped hpie [...args: string] {
  with-proxy { pi-mode --explore ...$args }
}
def --wrapped hpis [...args: string] {
  with-proxy { pi-mode --subagent ...$args }
}
def --wrapped hpid [...args: string] {
  (hpi --system-prompt "" --no-context-files
    --session-dir ($nu.home-dir | path join Dropbox diary)
    -e ($nu.home-dir | path join .pi/agent/extensions/diary/markdown.ts)
    -e ($nu.home-dir | path join .pi/agent/extensions/explore/prompt.ts)
    ...$args)
}
alias hpil = hpi '/codex-limit'
def --wrapped hdiscord [...args: string] {
  gui env -u http_proxy -u https_proxy -u all_proxy -u HTTP_PROXY -u HTTPS_PROXY -u ALL_PROXY vesktop --no-proxy-server ...$args
}
def --wrapped htg [...args: string] {
  with-proxy { QT_QPA_PLATFORMTHEME=xdgdesktopportal gui Telegram ...$args }
}
def --wrapped hspotify [...args: string] {
  with-proxy { DISPLAY="" gui spotify-launcher ...$args }
}
def --env mkdir [...args: string] {
  ^mkdir ...$args
  let dirs = ($args | where {|a| not ($a | str starts-with "-") })
  if $env.LAST_EXIT_CODE == 0 and not ($dirs | is-empty) {
    load-env { _: (($dirs | last) | path expand) }
  }
}
def --env mkcd [...dirs: path] {
  mkdir ...$dirs
  cd ($dirs | last)
}
def fdv [] {
   let file = (fd --type f | lines | input list --fuzzy "Open file")
   if ($file != null) {
       nvim $file
   }
}
def rgv [query: string = ""] {
   # Keep path:line:text for fzf's preview and the Neovim jump.
   let search = 'sleep 0.1; [ -n {q} ] && rg --json --smart-case -- {q} . | delta --paging=never --grep-output-type=classic --grep-separator-symbol=: || true'
   let result = (with-env { SHELL: /bin/sh } {
       let args = [
           --ansi --disabled --no-sort --layout=reverse-list --query $query --prompt 'Search> '
           --bind $'start:reload:($search)'
           --bind $'change:reload:($search)'
           --delimiter ':'
           --preview 'bat --color=always --theme="Catppuccin Mocha" --style=numbers --highlight-line {2} -- {1}'
           --preview-window 'right,60%,+{2}/2'
       ]
       "" | ^fzf ...$args | complete
   })
   if $result.exit_code != 0 or ($result.stdout | str trim | is-empty) {
       return
   }

   # Colon/newline filenames are unsupported; use structured records if needed.
   let match = ($result.stdout | str trim --right | split row ':')
   nvim $"+($match | get 1)" -- ($match | first)
}
# MSI hardware brightness is ineffective on these lights; scale cyan to 15% instead.
alias or = openrgb --noautoconnect --device "MSI MAG B650M" --mode Static --brightness 10 --color 002626
$env.config.max_last_result_size = 100mb
$env.config.abbreviations = ($env.config.abbreviations | upsert '_' '$ans.last')
# upd mirrios w/ reflector
def ref [] {
   let action = ["Get mirror list" "Write mirrorlist"]
       | input list "Choose an action:"

   let flags = ["--latest" "20" "--protocol" "https" "--sort" "rate"]

   match $action {
       "Get mirror list" => {
           ^reflector ...$flags
       }
       "Write mirrorlist" => {
           ^sudo cp /etc/pacman.d/mirrorlist /etc/pacman.d/mirrorlist.bak
           if $env.LAST_EXIT_CODE != 0 {
               error make {msg: "Backup failed; mirror list unchanged"}
           }

           ^sudo reflector ...$flags --save /etc/pacman.d/mirrorlist
       }
       _ => {}
   }
}
alias paste-image = ^wl-paste --type image/png
