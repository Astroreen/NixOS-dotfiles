# Shared upstream source pin for t3code-unwrapped and its Rust helpers
# (resource-monitor, hyprland-snap-shot).
#
# Always use a nightly (`v<x.y.z>-nightly.<date>.<n>`), never a stable `v<x.y.z>`
# tag and never `android-beta-*` / `*-preview.*`, even if the stable is newer.
#
# Updating to a newer nightly:
#   1. Latest nightly: curl -s 'https://api.github.com/repos/pingdotgg/t3code/releases?per_page=30' \
#        | jq -r '.[].tag_name' | grep -- '-nightly\.' | head -1
#   2. Set `version` below (without the leading "v").
#   3. src hash: nix-prefetch-url --unpack \
#        https://github.com/pingdotgg/t3code/archive/refs/tags/v<version>.tar.gz
#      then: nix hash to-sri --type sha256 <base32>
#   4. pnpmDeps hash (unwrapped.nix) and cargoHashes (resource-monitor.nix,
#      hyprland-snap-shot.nix): build and update any mismatched hashes.
#   5. devenv shell -- home switch "$(hostname -s)"
{
  fetchFromGitHub,
}:
rec {
  version = "0.1.15-nightly.20261206.5825";

  src = fetchFromGitHub {
    owner = "pingdotgg";
    repo = "t3code";
    tag = "v${version}";
    hash = "sha256-U/F00poUFkY9sRHPX/51Ec91NI6SbcA5F3kVNKM+6O0=";
  };
}
