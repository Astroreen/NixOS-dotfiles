# Share current CLI packages and their matching toolchains across NixOS,
# standalone Home Manager and T3 Code's wrapper PATH.
nixpkgs-cli: _final: prev:
let
  cliPkgs = import nixpkgs-cli { inherit (prev.stdenv.hostPlatform) system; };
in
{
  inherit (cliPkgs)
    cliproxyapi
    opencode
    tailscale
    tailscale-nginx-auth
    ;

  # Codex ahead of pinned nixpkgs-cli (0.177.4).
  # Reuses nixpkgs' recipe; only the source pin and cargo vendor hash change.
  # Drop this override once nixpkgs-cli is bumped to >= 0.180.0.
  #
  # To update: buildCommit = the commit the `rust-v<version>` tag points to,
  #   hash: nix-prefetch-url --unpack https://github.com/openai/codex/archive/<commit>.tar.gz
  #   cargoHash: build and copy the mismatch.
  codex = cliPkgs.codex.overrideAttrs (
    finalAttrs: _old: {
      version = "0.180.0";
      buildCommit = "cc8ab2ea5654c15673ca3095fee461c88429a0c3";
      src = prev.fetchFromGitHub {
        owner = "openai";
        repo = "codex";
        rev = finalAttrs.buildCommit;
        hash = "sha256-IrqQhxqJkGYSq58Ve0Tm8qFMx3lUIv/nmCOewzOuFM4=";
      };
      cargoHash = "sha256-Es5DHPT3fowbo0voRp9+vQxUPLGrbb1qZt3cL8Y5PxM=";
    }
  );
}
