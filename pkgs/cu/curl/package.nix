{
  package,
  pkgs,
  buildPkgs,
  platform,
  when,
}:
let
  windows = platform.os == "windows";
in
package {
  name = "curl";
  uses = [ "cmake" ];
  cmake.tool = buildPkgs.cmake-bootstrap; # cmake links this
  cmake.defs = {
    CURL_USE_OPENSSL = true;
    CURL_USE_LIBPSL = false;
    CURL_USE_LIBSSH2 = false;
    BUILD_LIBCURL_DOCS = false;
    BUILD_MISC_DOCS = false;
    ENABLE_CURL_MANUAL = false;
    # on windows the system certificate store; a bundle path, even absent, fails every handshake
    CURL_CA_NATIVE = when windows true;
    CURL_CA_BUNDLE = if windows then "none" else "/etc/ssl/certs/ca-certificates.crt";
    CURL_CA_PATH = if windows then "none" else "/etc/ssl/certs";
    CURL_CA_SEARCH_SAFE = true;
  };
  tests.run = false; # needs perl + python impacket + minutes
  phases.after."cmake.install" = [
    {
      # `curl-config --cc` would echo the build compiler's store path
      name = "curl-config";
      run = ''
        let f = $"($c.out)/bin/curl-config"
        let text = (open --raw $f | str replace -r "echo '[^']*/bin/cc'" "echo 'cc'")
        $text | save -f $f
      '';
    }
  ];
  dependencies = [
    pkgs.openssl
    pkgs.zlib
    pkgs.zstd
  ];
  buildDependencies = [ buildPkgs.perl ];
}
