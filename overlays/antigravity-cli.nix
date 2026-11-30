# Google Antigravity CLI (`agy`), bumped ahead of this flake's nixpkgs.
#
# T3 Code >= 0.1.10 drives the Antigravity agent through the CLI's `agy acp`
# subcommand and marks every release below 1.5.0 "broken" (the CLI only serves
# ACP itself from 1.5.0 on). The pinned nixpkgs still carries 1.4.8, so the
# provider cannot use it; bump directly from Google's upstream manifest. Drop
# this overlay once the flake's nixpkgs catches up.
prev:
let
  version = "1.5.21";
  buildId = "5042421164277760";
  wholeVersion = "${version}-${buildId}";

  # Same asset URLs as pkgs/by-name/an/antigravity-cli in nixpkgs;
  # hashes come from the upstream GCS manifest.json.
  sources = {
    x86_64-linux = {
      path = "linux-x64/cli_linux_x64.tar.gz";
      hash = "sha512-pR6DiOoreRy+My+H9P7m1y0jr0Vo+Rg/0blBC+i0KLed4uQWSMb09Q485dCQFhYJURreR8lGfDc6uEUp3jvc7w==";
    };
    aarch64-linux = {
      path = "linux-arm/cli_linux_arm64.tar.gz";
      hash = "sha512-bmishpmzrMSXbRa1W69XryMuPtgIMlbZOX0J/baGY3zLZ9rhObbc2Ma/nKU7732zzhXqw7rKaoskfDHNZgD6Ow==";
    };
    aarch64-darwin = {
      path = "darwin-arm/cli_mac_arm64.tar.gz";
      hash = "sha512-nJ5xQakJsns87sGG76sBhsPksY+TCdmvWTAmtGNg9Ud94CzZ/X59uXHzXtpuDdvGXRhI9iTNscl0FM0RaiAi7w==";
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
      hash = source.hash;
    };

    # `wholeVersion` feeds upstream's updateScript, which this overlay replaces.
    passthru = (old.passthru or { }) // {
      inherit wholeVersion;
      updateScript = null;
    };
  });
}
