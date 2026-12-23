# Helpers for package.nix and nix/*.nix, injected as `lib` (`on` and `when` also on their own).
# Names say what comes out, one name per idea, data argument last. A function joins this file
# when a third call site wants it; until then it is a `let` where it is used. Not for code that
# runs once per package in nix/package.nix: a call costs thunks an inline `if` does not.
let
  inherit (builtins)
    concatStringsSep
    isAttrs
    ;
in
rec {
  # `++ on platform.cross [ buildPkgs.x ]`, `// on cond { … }`: the value when the condition
  # holds, else the empty list or set. Contents stay lazy; not for strings, which have none
  on =
    cond: v:
    if cond then
      v
    else if isAttrs v then
      { }
    else
      [ ];
  # `POLLER = when (platform.os == "windows") "epoll"` in `cmake.defs` / `meson.defs`: the value when
  # the condition holds, else null, a definition that is not passed. Not part of `on`, which looks at
  # the value: `when platform.cross "${buildPkgs.zig}/bin/zig"` in zig itself would not terminate
  when = cond: v: if cond then v else null;
  # `per platform.os { linux = "linux"; macos = "macosx"; default = null; }`: the entry for
  # `key`, else `default`, else an error naming the key
  per = key: table: table.${key} or table.default or (throw "no entry for ${key}");
  # space separated is `toString list`
  join = concatStringsSep;
  lines = join "\n";
}
