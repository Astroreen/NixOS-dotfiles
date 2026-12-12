# Share current CLI packages and their matching toolchains across NixOS,
# standalone Home Manager and T3 Code's wrapper PATH.
nixpkgs-cli: _final: prev:
let
  cliPkgs = import nixpkgs-cli { inherit (prev.stdenv.hostPlatform) system; };
in
{
  inherit (cliPkgs)
    cliproxyapi
    tailscale
    tailscale-nginx-auth
    ;

  # Codex ahead of nixpkgs master (0.175.0): 0.177.x adds the Astra 6.3 model.
  # Reuses nixpkgs' recipe; only the source pin and cargo vendor hash change.
  # The recipe's librusty_v8 / opusic-sys pins still match (v8 152.2.0,
  # opusic-sys 0.7.5). Drop this override once nixpkgs-cli reaches it.
  #
  # To update: buildCommit = the commit the `rust-v<version>` tag points to,
  #   hash: nix-prefetch-url --unpack https://github.com/openai/codex/archive/<commit>.tar.gz
  #   cargoHash: build and copy the mismatch.
  codex = cliPkgs.codex.overrideAttrs (
    finalAttrs: _old: {
      version = "0.177.3";
      buildCommit = "58a34cdec07973026e933ce8ee6d436df11d22b9";
      src = prev.fetchFromGitHub {
        owner = "openai";
        repo = "codex";
        rev = finalAttrs.buildCommit;
        hash = "sha256-+F6+o65JDjYEDPFZ0GNbDdnQuarpK1mVULhpjVS+3P0=";
      };
      cargoHash = "sha256-VhI0Y14sF+WoMW8TF6tJe1/Km1qcJ0P582tU1Z3zsqs=";
    }
  );
}
