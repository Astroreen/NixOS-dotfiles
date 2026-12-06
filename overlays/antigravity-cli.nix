# Google Antigravity CLI (`agy`), bumped ahead of this flake's nixpkgs.
#
# T3 Code >= 0.1.10 drives the Antigravity agent through the CLI's `agy acp`
# subcommand and marks every release below 1.5.0 "broken" (the CLI only serves
# ACP itself from 1.5.0 on). The pinned nixpkgs still carries 1.4.8, so the
# provider cannot use it; bump directly from Google's upstream manifest. Drop
# this overlay once the flake's nixpkgs catches up.
prev:
let
  version = "1.5.25";
  buildId = "4542227695927296";
  wholeVersion = "${version}-${buildId}";

  # Same asset URLs as pkgs/by-name/an/antigravity-cli in nixpkgs;
  # hashes come from the upstream GCS manifest.json.
  sources = {
    x86_64-linux = {
      path = "linux-x64/cli_linux_x64.tar.gz";
      hash = "sha512-sUrra+hrpBEe0yfhjGt7YkuxfTTb+dcrnjq7d698rxEIpF/m9IB2Tx6VretoS8QRJkK8DOTVp2N6bu907fheCg==";
    };
    aarch64-linux = {
      path = "linux-arm/cli_linux_arm64.tar.gz";
      hash = "sha512-3AuXSv/eliOxWe7DTXL9SPDSIFOKf6YMaP94YV5ltzKj4CBp8MRsPH0lSToZ+abab+YN1x013D6x3FcYt0fURg==";
    };
    aarch64-darwin = {
      path = "darwin-arm/cli_mac_arm64.tar.gz";
      hash = "sha512-4AdCa2ej+/8UvZVMEGHLg5syKVYnMaWkloRIvdz0powNbVXl7W3gu/BJZz4xpP07UFIoSLbgwUKZbteTUsLkCg==";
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
