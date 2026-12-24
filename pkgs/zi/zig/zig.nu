# zig has no cache protocol jig could speak, only ZIG_GLOBAL_CACHE_DIR. Its manifests record
# paths relative to the lib dir, project root and cache root, so the directory is valid in the
# next sandbox: restored before cmake builds stage3, stored after. Keyed on the source tree and
# patches (store paths, so exact) plus what build-cache.nu keys on: dependencies, flags
use core.nu *
use build-cache.nu

def key []: nothing -> string {
  let a = (attrs)
  build-cache key $"zig-cache/($a.src | path basename)" $a.patches
}

def cpu-seconds []: nothing -> int {
  (files "/proc/[0-9]*/stat" | each {|f|
    let s = (try { open --raw $f } catch { "" })
    if $s =~ '^\d+ \(\.?zig' { $s | str replace -r '^.*\) ' '' | split row ' ' | slice 11..12 | into int | math sum } else { 0 }
  } | math sum) // 100
}

# zig2 compiles stage3 in one process that prints nothing for 40 minutes and more, longer than a
# build farm's limit on silence. A line only when the zig processes used cpu since the last one:
# a compiler that hangs stays silent, and that limit still ends it
export def watch [every: duration = 5min]: nothing -> nothing {
  job spawn {
    mut last = 0
    mut waited = 0min
    loop {
      sleep $every
      $waited += $every
      let now = (cpu-seconds)
      if $now > $last { note zig $"still compiling: ($waited) since configure, ($now)s of cpu in the running zig processes" }
      $last = $now
    }
  } | ignore
}

export def restore []: nothing -> nothing {
  watch
  note zig-cache (if (build-cache restore-dir (key) $env.ZIG_GLOBAL_CACHE_DIR) { "restored" } else { "cold" })
}

export def store []: nothing -> nothing { build-cache store-dir (key) $env.ZIG_GLOBAL_CACHE_DIR }

