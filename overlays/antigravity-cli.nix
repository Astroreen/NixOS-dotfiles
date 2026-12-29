# Google Antigravity CLI (`agy`), bumped ahead of this flake's nixpkgs.
#
# T3 Code >= 0.1.10 drives the Antigravity agent through the CLI's `agy acp`
# subcommand and marks every release below 1.5.0 "broken" (the CLI only serves
# ACP itself from 1.5.0 on). The pinned nixpkgs still carries 1.4.8, so the
# provider cannot use it; bump directly from Google's upstream manifest. Drop
# this overlay once the flake's nixpkgs catches up.
prev:
let
  version = "1.6.5";
  buildId = "6320729260687360";
  wholeVersion = "${version}-${buildId}";

  # Same asset URLs as pkgs/by-name/an/antigravity-cli in nixpkgs;
  # hashes come from the upstream GCS manifest.json.
  sources = {
    x86_64-linux = {
      path = "linux-x64/cli_linux_x64.tar.gz";
      hash = "sha512-O5dJ+4PhsQsiqhaESUZ9QXshah2sWV1XRFP4bH+AIsRgBDgfnVv4iYtE3Vu8bLrMmrw8SzONvK+wL0li82ux+A==";
    };
    aarch64-linux = {
      path = "linux-arm/cli_linux_arm64.tar.gz";
      hash = "sha512-6RMyYv8CskdInspoPZEjNAM4dcyG5ZMA/Koje4RpbXtm3jRaaavewB+hWn/Uh2q71NhzR/BqgSj/iR6JxmSYTg==";
    };
    aarch64-darwin = {
      path = "darwin-arm/cli_mac_arm64.tar.gz";
      hash = "sha512-+Nbqj+mkvJxA2sDYjdZ41FZ6JwGLclQoJ9K2/QC+R3E2gPPbdYPbGruhNXdxRZkfbrlU72YXXB9xXvTnZNWqfA==";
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
