# pnpm pinned to T3 Code's `packageManager` (package.json), ahead of nixpkgs.
#
# Upstream's lockfile is written by pnpm 12.26, which records the
# `undici@^8: catalog:` override as a resolved specifier. nixpkgs' pnpm_12
# (12.9) reads that as an outdated lockfile and `fetchPnpmDeps` fails with
# ERR_PNPM_OUTDATED_LOCKFILE. Reuse nixpkgs' own Rust pnpm recipe with a newer
# tag; nixpkgs' extra patches (CVE-2026-145650, webpki bump) are already in
# this release. Drop this file once nixpkgs' pnpm_12 reaches this version.
#
# To update: srcHash from
#   nix-prefetch-url --unpack https://github.com/pnpm/pnpm/archive/refs/tags/v<version>.tar.gz
# then build and copy the cargoHash mismatch.
{
  callPackage,
  path,
  zstd,
}:
(callPackage (path + "/pkgs/development/tools/pnpm/generic-rust.nix") {
  version = "12.26.0";
  srcHash = "sha256-2tfLwn9otsByuIEozksOVV9f7jcPhIkVveMd6CfkQdc=";
  cargoHash = "sha256-VIwECY9es+86zTHN6nI+E8AakBn+1aB1+U0jbcV2H88=";
}).overrideAttrs
  (old: {
    # pnpm 12.26's zstd-sys uses pkg-config to find the system library.
    buildInputs = old.buildInputs ++ [ zstd ];
  })
