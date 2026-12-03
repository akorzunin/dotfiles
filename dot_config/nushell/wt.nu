# Git worktree slots live beside the original checkout: project.wt, project.wt2, ...
def --wrapped git-ok [...args: string] {
  let r = (^git ...$args | complete)
  if $r.exit_code != 0 { error make {msg: ($r.stderr | str trim)} }
  $r.stdout | str trim --right
}

def context [] {
  let records = (git-ok worktree list --porcelain -z | split row (char nul))
  let paths = ($records | where {|r| $r starts-with 'worktree ' } | each {|r| $r | str substring 9.. })
  {main: $paths.0, paths: $paths, here: (git-ok rev-parse --show-toplevel)}
}

def slot-path [main: string, slot: int] {
  if $slot < 1 { error make {msg: 'Slot numbers start at 1'} }
  if $slot == 1 { $main + '.wt' } else { $main + '.wt' + ($slot | into string) }
}

def selected [c: record, slot: any] {
  if $slot != null { return (slot-path $c.main $slot) }
  if $c.here == $c.main { return (slot-path $c.main 1) }
  let suffix = ($c.here | str replace --no-expand ($c.main + '.wt') '')
  if ($c.here | str starts-with ($c.main + '.wt')) and ($suffix =~ '^($|[2-9]|[1-9][0-9]+)$') { return $c.here }
  error make {msg: 'Not in a numbered worktree; specify a slot'}
}

def branch-name [main: string, path: string] {
  let base = ('wt/' + ($path | str substring (($main | str length) + 1)..))
  mut name = $base
  mut n = 1
  while ((^git -C $main show-ref --verify --quiet $'refs/heads/($name)' | complete).exit_code == 0) {
    $n += 1
    $name = $'($base)-($n)'
  }
  $name
}

def ensure-tree [c: record, path: string] {
  if $path in $c.paths {
    if not ($path | path exists) { error make {msg: $'Registered worktree is missing: ($path)'} }
    if (git-ok -C $path rev-parse --abbrev-ref HEAD) == 'HEAD' {
      git-ok -C $path switch -c (branch-name $c.main $path) | ignore
    }
  } else {
    if (($path | path type) != null) { error make {msg: $'Path already occupied: ($path)'} }
    git-ok -C $c.main worktree add -b (branch-name $c.main $path) $path HEAD | ignore
  }
}

# Enter slot 1 (or the given slot), creating it if needed.
export def --env main [slot: int = 1] {
  let c = (context)
  let path = (slot-path $c.main $slot)
  ensure-tree $c $path
  cd $path
}

# Create and enter the first free slot. --replace resets a registered slot to the original HEAD.
export def --env new [--replace: int] {
  let c = (context)
  mut n = 1
  if $replace == null {
    while ((slot-path $c.main $n) in $c.paths or (((slot-path $c.main $n) | path type) != null)) { $n += 1 }
  } else { $n = $replace }
  let path = (slot-path $c.main $n)
  if $path in $c.paths {
    if (input $'Remove ($path), discarding uncommitted and ignored files? Type YES: ') != 'YES' { return }
    cd $c.main
    git-ok worktree remove --force $path | ignore
  }
  ensure-tree (context) $path
  cd $path
}

def integrate [slot: any, --rebase] {
  let c = (context)
  let path = (selected $c $slot)
  if $path not-in $c.paths { error make {msg: $'No registered worktree at ($path)'} }
  let branch = (git-ok -C $path symbolic-ref --short HEAD)
  let base = (git-ok -C $c.main symbolic-ref HEAD)
  if (git-ok -C $c.main status --porcelain) != '' { error make {msg: 'Original checkout is not clean; commit or stash first'} }
  let changes = (git-ok -C $path status --short)
  if $changes != '' {
    print $changes
    let msg = (input 'Uncommitted changes. Enter a message to stage ALL and commit (blank cancels): ' | str trim)
    if $msg == '' { return }
    git-ok -C $path add -A | ignore
    git-ok -C $path commit -m $msg | print
  }
  if $rebase {
    ^git -C $path rebase --no-update-refs $base
    if $env.LAST_EXIT_CODE != 0 { error make {msg: $'Rebase stopped in ($path); check git status there. After resolving and continuing, rerun wt rebase.'} }
    git-ok -C $c.main merge --ff-only -- $branch | print
    return
  }
  ^git -C $c.main merge -- $branch
  if $env.LAST_EXIT_CODE != 0 { error make {msg: $'Merge failed; check git status in ($c.main)'} }
}

# Merge the current slot (default from original: 1) into the original checkout.
export def merge [slot?: int] { integrate $slot }

# Replay slot commits on the original branch, then fast-forward the original checkout.
export def rebase [slot?: int] { integrate $slot --rebase }

# Remove a clean worktree; keep its branch. Do not silently delete ignored local files.
export def --env rm [slot?: int] {
  let c = (context)
  let path = (selected $c $slot)
  if $path not-in $c.paths { error make {msg: $'No registered worktree at ($path)'} }
  if (git-ok -C $path status --porcelain --ignored --untracked-files=normal) != '' { error make {msg: 'Worktree contains changes or local files; clean it first'} }
  if $c.here == $path { cd $c.main }
  git-ok -C $c.main worktree remove $path | ignore
}
