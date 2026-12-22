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
  # Drop this override once nixpkgs-cli is bumped to >= 0.179.0.
  #
  # To update: buildCommit = the commit the `rust-v<version>` tag points to,
  #   hash: nix-prefetch-url --unpack https://github.com/openai/codex/archive/<commit>.tar.gz
  #   cargoHash: build and copy the mismatch.
  codex = cliPkgs.codex.overrideAttrs (
    finalAttrs: _old: {
      version = "0.179.0";
      buildCommit = "def35dcf1e9d26e96d542cbe87d9db15d088cb6b";
      src = prev.fetchFromGitHub {
        owner = "openai";
        repo = "codex";
        rev = finalAttrs.buildCommit;
        hash = "sha256-TXyJ7yfTp+hUZq0/7djwULjuhhJlfwqnyLkERGzMG1s=";
      };
      cargoHash = "sha256-eiAMnE6RaK460fMjfj/slbeb/56I/XfQ2gDLvv2NGE0=";
    }
  );
}
