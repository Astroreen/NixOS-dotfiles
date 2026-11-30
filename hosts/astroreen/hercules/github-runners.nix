# Light self-hosted GitHub Actions runner for Astroreen/Caspian-Logistics-ERP:
# runs only the seconds-long text/script checks (PR description & risk label,
# Pointers, Looks like, and Review norms reply). Heavy CI, e2e and AI reviews
# run on Ubicloud Managed Runners.
#
# Registration (once, and again after a change to url/labels/name/workDir,
# since a registration token is only valid for an hour):
#   gh api -X POST repos/Astroreen/Caspian-Logistics-ERP/actions/runners/registration-token \
#     --jq .token | sudo install -D -m 600 /dev/stdin /var/lib/secrets/github-runner-caspian
#   sudo systemctl restart github-runner-caspian-light-1
# A renamed or removed runner stays on GitHub as offline: delete it with
#   gh api -X DELETE repos/Astroreen/Caspian-Logistics-ERP/actions/runners/<id>
#
# Runs under a dedicated unprivileged static system user (`caspian-light`) with
# an on-disk CacheDirectory workDir (never /run tmpfs, which filled to 100% from
# accumulated .git/objects/pack files, and never DynamicUser, whose
# CacheDirectory symlinks to /var/cache/private/... — breaking
# actions/checkout@v6 includeIf.gitdir auth — and mounts noexec, blocking
# checked-out scripts/ci/*.sh). A daily restart timer lets ExecStartPre wipe
# workDir back to zero.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  user = "caspian-light";
  workDir = "/var/cache/github-runner/caspian-light-1";
in
{
  users.users.${user} = {
    isSystemUser = true;
    group = user;
  };
  users.groups.${user} = { };

  services.github-runners.caspian-light-1 = {
    enable = true;
    url = "https://github.com/Astroreen/Caspian-Logistics-ERP";
    tokenFile = "/var/lib/secrets/github-runner-caspian";
    name = "${config.networking.hostName}-caspian-light-1";
    inherit user;
    group = user;
    # Default labels (self-hosted, Linux, X64) are added automatically.
    extraLabels = [
      "hercules"
      "light"
    ];
    # Non-ephemeral (same as the previous runners): works with a 1-hour
    # registration token in tokenFile (ephemeral = true requires a PAT or
    # GitHub App). The repository is private so collaborators share the trust
    # boundary.
    replace = true;

    # Keep checkouts on NVMe (/var/cache/github-runner/caspian-light-1) instead
    # of the default RuntimeDirectory (/run tmpfs, 7.8G), where actions/checkout
    # pack files accumulated and filled /run to 100%.
    inherit workDir;

    # Tools used by pr-body.yml, pointers.yml, looks-like.yml and
    # review-norms.yml (reply) beyond the module's default bash/coreutils/git.
    extraPackages = with pkgs; [
      diffutils
      findutils
      gawk
      gh
      gnugrep
      gnused
      jq
      nodejs
      perl
    ];

    serviceOverrides = {
      Slice = "caspian-ci.slice";
      # Let systemd create and own the on-disk workDir as a real directory (not
      # a DynamicUser symlink); clear the module's BindPaths so first boot does
      # not fail before CacheDirectory creates the directory.
      CacheDirectory = "github-runner/caspian-light-1";
      CacheDirectoryMode = "0700";
      BindPaths = lib.mkForce [ ];
      InaccessiblePaths = [ "-/run/docker.sock" ];
      # Block LAN, Tailnet, Docker and link-local ranges; 127.0.0.1 stays
      # reachable for Pi-hole DNS and public IPs stay reachable for GitHub.
      IPAddressDeny = [
        "10.0.0.0/8"
        "100.64.0.0/10"
        "169.254.0.0/16"
        "172.16.0.0/12"
        "192.168.0.0/16"
        "fc00::/7"
        "fe80::/10"
      ];
    };
  };

  # Non-ephemeral runners keep fetching into the same .git directory without
  # running gc. Restarting nightly (KillSignal=SIGINT drains any active job)
  # triggers ExecStartPre to wipe workDir clean.
  systemd.services.github-runner-caspian-light-1-clean = {
    description = "Nightly restart of caspian-light-1 runner to wipe workDir";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.systemd}/bin/systemctl try-restart github-runner-caspian-light-1.service";
    };
  };

  systemd.timers.github-runner-caspian-light-1-clean = {
    description = "Nightly cleanup for caspian-light-1 GitHub Actions runner";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "04:00";
      RandomizedDelaySec = "15m";
      Persistent = true;
    };
  };

  # Memory and CPUs are capped by the parent caspian.slice (./configuration.nix).
  # Lower CPU/IO weight so builder agents win when the host is busy.
  systemd.slices.caspian-ci.sliceConfig = {
    CPUWeight = 50;
    IOWeight = 50;
  };
}
