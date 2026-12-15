# Google Antigravity CLI (`agy`), bumped ahead of this flake's nixpkgs.
#
# T3 Code >= 0.1.10 drives the Antigravity agent through the CLI's `agy acp`
# subcommand and marks every release below 1.5.0 "broken" (the CLI only serves
# ACP itself from 1.5.0 on). The pinned nixpkgs still carries 1.4.8, so the
# provider cannot use it; bump directly from Google's upstream manifest. Drop
# this overlay once the flake's nixpkgs catches up.
prev:
let
  version = "1.5.31";
  buildId = "6688508300099584";
  wholeVersion = "${version}-${buildId}";

  # Same asset URLs as pkgs/by-name/an/antigravity-cli in nixpkgs;
  # hashes come from the upstream GCS manifest.json.
  sources = {
    x86_64-linux = {
      path = "linux-x64/cli_linux_x64.tar.gz";
      hash = "sha512-uaxVGNEXqDoueFqdjoL5I6O5D8K6v0EvzpDTdNgmJ6G0DjtUiWQg5wsssuy92SuoPxSxQAylQ9N32hreNDe7mw==";
    };
    aarch64-linux = {
      path = "linux-arm/cli_linux_arm64.tar.gz";
      hash = "sha512-HZNW8BEE9DrYUQCa0K/Sjt+Qn+jj0hdGlxSEGkTjj3iGF0aPpGmQuVpT0+Vrf+NgK3bch4E2QhXd1tSYzRUnuQ==";
    };
    aarch64-darwin = {
      path = "darwin-arm/cli_mac_arm64.tar.gz";
      hash = "sha512-ICAHXNmJFbZOnb6yNErXdOaxEZtWhHO0kulMeUPyUk2A0vmzH2hbHBqE5V2JyGSNnvjcayUiG9Pjlot7Afznaw==";
    };
  };

  system = prev.stdenvNoCC.hostPlatform.system;
  source = sources.${system} or (throw "antigravity-cli ${version} is not packaged for ${system}");
in
{
  antigravity-cli = prev.antigravity-cli.overrideAttrs (old: {
    inherit version;

    src = prev.fetchurl {
      url = "https://storage.googleapis.com/antigravity-public/antigravity-cli/${wholeVersion}/${source.path}";
      inherit (source) hash;
    };

    # `wholeVersion` feeds upstream's updateScript, which this overlay replaces.
    passthru = (old.passthru or { }) // {
      inherit wholeVersion;
      updateScript = null;
    };
  });
}
