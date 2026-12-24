# Pull request title and text (README.md "Pull requests") for the updates in the working tree
# against a base revision. Risk and the changelog findings stay with the author.

use pipeline.nu
use purl.nu *

# tracked packages whose [pin] version differs from `base`, with `old` = the [pin] there
export def changed [pkgs: table, base: string]: nothing -> table {
  let root = (pipeline root)
  $pkgs | each {|p|
    let r = (^git -C $root show $"($base):($p.file | path relative-to $root)" | complete)
    $p | merge {old: (if $r.exit_code == 0 { $r.stdout | from toml | get -o pin | default {} } else { {} })}
  } | where { $in.old.version? != $in.pin.version? }
}

def drvs [dir: path]: nothing -> list<string> {
  let r = (^nix-instantiate ($dir | path join nix checks.nix) | complete)
  if $r.exit_code != 0 { error make {msg: $"nix-instantiate ($dir)/nix/checks.nix: ($r.stderr | lines | last 3 | str join "\n")"} }
  $r.stdout | lines | uniq
}

# derivations of nix/checks.nix that the working tree changes against `base`
export def rebuilds [base: string]: nothing -> record<changed: int, total: int> {
  let root = (pipeline root)
  let tmp = (mktemp -d -t uptrack-base.XXXXXX)
  let r = (^git -C $root worktree add --detach --quiet $tmp $base | complete)
  if $r.exit_code != 0 { error make {msg: $"git worktree add ($base): ($r.stderr | str trim)"} }
  let old = (try { {ok: (drvs $tmp)} } catch {|e| {err: $e.msg} })
  ^git -C $root worktree remove --force $tmp | complete | ignore
  if $old.err? != null { error make {msg: $old.err} }
  let new = (drvs $root)
  {changed: ($new | where $it not-in $old.ok | length), total: ($new | length)}
}

# the *.patch files that package.nix names, tried on the new source with the builder's flags.
# state: applies, upstream (applies only in reverse), fails, unknown (no source)
export def patches [p: record]: nothing -> table<file: string, state: string> {
  let nix = ($p.dir | path join package.nix)
  let used = (if ($nix | path exists) { open --raw $nix } else { "" })
  let files = (glob $"($p.dir)/*.patch" | sort | where {|f| $used | str contains ($f | path basename) })
  if ($files | is-empty) { return [] }
  let r = (^nix-build (pipeline root) -A $"($p.name).src" --no-out-link | complete)
  let src = (if $r.exit_code == 0 { $r.stdout | str trim })
  $files | each {|f|
    let fits = {|flags| (^patch -p1 -F0 --dry-run -s -f ...$flags -d $src -i $f | complete).exit_code == 0 }
    {file: ($f | path basename), state: (if $src == null { "unknown" } else if (do $fits []) { "applies" } else if (do $fits [-R]) { "upstream" } else { "fails" })}
  }
}

def links [p: record]: nothing -> list<string> {
  let u = (purl parse $p.upstream.purl)
  let v = $p.pin.version
  match $u.type {
    github => {
      let repo = $"https://github.com/($u.namespace)/($u.name)"
      if $p.pin.tag? == null { return [$"($repo)/releases"] }
      [$"($repo)/releases/tag/($p.pin.tag)"] ++ (if $p.old.tag? != null { [$"($repo)/compare/($p.old.tag)...($p.pin.tag)"] } else { [] })
    }
    pypi => [$"https://pypi.org/project/($u.name)/($v)/"]
    cargo => [$"https://crates.io/crates/($u.name)/($v)"]
    npm => [$"https://www.npmjs.com/package/([$u.namespace $u.name] | where $it != '' | str join '/')/v/($v)"]
    hackage => [$"https://hackage.haskell.org/package/($u.name)-($v)/changelog"]
    gnu => [$"https://ftp.gnu.org/gnu/($u.name)/"]
    _ => ([($p.watch.url? | default $u.qualifiers.url?)] | compact)
  }
}

def title [p: record]: nothing -> string {
  if $p.old.version? == null { $"($p.name): new package at ($p.pin.version)" } else { $"($p.name): ($p.old.version) -> ($p.pin.version)" }
}

def patch-lines [name: oneof<string, nothing>, ps: table]: nothing -> list<string> {
  let of = (if $name != null { $"`($name)`: " } else { "" })
  let bad = ($ps | where state != applies | each {|x|
    match $x.state {
      upstream => $"- [ ] ($of)`($x.file)` applies only in reverse: upstream contains it, remove it"
      fails => $"- [ ] ($of)`($x.file)` does not apply to the new source"
      _ => $"- [ ] ($of)`($x.file)` not checked: the source did not build"
    }
  })
  let ok = ($ps | where state == applies | length)
  (if $ok > 0 { [$"- [x] ($of)($ok) local patch\(es) apply to the new source \(`patch --dry-run`)"] } else { [] }) ++ $bad
}

# {title, body}. One package: the update form. More: the batch form, `group` names the batch
export def render [pkgs: table, count: oneof<record, nothing>, group: string]: nothing -> record<title: string, body: string> {
  let one = (($pkgs | length) == 1)
  let rebuilds = (if $count == null { "not counted" } else { $"($count.changed) of ($count.total) \(`nix/checks.nix`)" })
  let date = {|p| if $p.pin.date? != null { $", released ($p.pin.date)" } else { "" } }
  let head = (if $one {
    let p = ($pkgs | first)
    [$"`uptrack apply ($p.name)`: (title $p | str replace $'($p.name): ' '')(do $date $p)."]
  } else {
    [$"($pkgs | length) updates from `uptrack apply`, one commit for each package." "" "| Package | From | To | Released |" "| --- | --- | --- | --- |"] ++ ($pkgs | each {|p|
      $"| `($p.name)` | ($p.old.version? | default '-') | ($p.pin.version) | ($p.pin.date? | default '') |"
    })
  })
  let tested = ($pkgs | each {|p| patch-lines (if not $one { $p.name }) (patches $p) } | flatten)
  let notes = ($pkgs | each {|p|
    let l = (links $p | str join ", ")
    if $one { $"- Upstream: ($l)" } else { $"- `($p.name)`: ($l)" }
  })
  {
    title: (if $one { title ($pkgs | first) } else { $"updates: ($group), ($pkgs | length) packages" })
    body: ($head ++ [
      "" "## Impact" ""
      $"- Rebuilds: ($rebuilds)"
      "- Platforms: no change"
      "- Risk: low | medium | high, with one reason"
      "" "## Tested" ""
    ] ++ $tested ++ [
      "- [ ] built alone on this base: CI does that"
      "- [ ] upstream changelog read"
      "" "## Notes" ""
    ] ++ $notes | str join "\n")
  }
}
