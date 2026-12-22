{ config, ... }:
{
  imports = [
    ./hardware-configuration.nix # Replaced by `bootstrap hercules <target>` on first install
    ../common/server # Server layer: disko, GRUB, hardening, agent, containers, backup

    ./nvidia.nix # RTX 4080 SUPER for GPU services
    ./github-runners.nix # Light GitHub Actions runner for Caspian ERP text/script checks
    ../profiles/server/cliproxyapi.nix # CLIProxyAPI subscription proxy (:8317, tailnet-only)
    ../profiles/server/boat-proxy.nix # Boat.dev API key-injecting proxy (:8318, tailnet-only)
    ../profiles/server/services # Vaultwarden, Pi-hole, n8n, Actual, Nextcloud AIO (Docker)
  ];

  # 4TB USB disk with the bulk of the Nextcloud files (External storage),
  # moved over from pc. nofail: the host still boots while it is unplugged.
  fileSystems."/mnt/nextcloud_storage" = {
    device = "/dev/disk/by-uuid/be83c981-ab7e-40fb-b0fc-836eaaf07324";
    fsType = "ext4";
    options = [
      "nofail"
      "x-systemd.device-timeout=10s"
    ];
  };

  # Bare-metal home server (Gigabyte Z790 AORUS ELITE X, i7-14700KF).
  # NixOS takes the whole NVMe; the SATA Samsung 860 EVO
  # (ata-Samsung_SSD_860_EVO_1TB_S3Z9NB0M620230V) is not managed by disko.
  disko.devices.disk.main.device = "/dev/disk/by-id/nvme-Samsung_SSD_980_PRO_1TB_S5GXNU0WC13675Z";

  networking.hostName = "hercules";

  # The builder agents (user.slice) and light CI runner (caspian.slice) are
  # capped below; the rest of the overflow goes to zram (zstd, ~3-4x). The zram
  # device size is a cap on uncompressed data, not reserved memory.
  zramSwap.memoryPercent = 100;
  boot.kernel.sysctl."vm.swappiness" = 150; # Swap to zram is cheap: prefer it to dropping page cache

  systemd = {
    services = {
      # nofail mounts are not ordered before local-fs.target, so without this
      # Docker (and the Nextcloud container's bind mount) can come up before the
      # USB disk and see the empty mount point. `wants`, not `requires`: Docker
      # still starts when the disk is missing. A disk plugged in later is not
      # mounted automatically: `systemctl start mnt-nextcloud_storage.mount`,
      # then restart nextcloud-aio-nextcloud. The empty mount point itself is
      # `chattr +i`, so nothing can be written there while the disk is absent.
      docker = {
        wants = [ "mnt-nextcloud_storage.mount" ];
        after = [ "mnt-nextcloud_storage.mount" ];
      };

      # Reload systemd-oomd whenever /etc/systemd/oomd.conf changes (upstream
      # oomd.nix does not wire reloadTriggers).
      systemd-oomd.reloadTriggers = [ config.environment.etc."systemd/oomd.conf".source ];
    };

    # When the builder agents or CI peak, the services (sshd, Pi-hole
    # DNS for the LAN and exit-node clients, tailscaled, Docker services: ~2.5-4G
    # at rest) are reclaimed last (system MemoryLow below).
    #
    # Hard ceiling of the workload on 32 GB RAM (+ 31.2 GiB zstd zram at ~3-4x),
    # so the host never saturates RAM/zram and Pi-hole/SSH stay responsive (load
    # 270 on 28 threads took the LAN down, 2026-10-31). The builder agents (T3,
    # user.slice) and light CI runner (caspian.slice) share CPUs 0-22 (23 of 28
    # threads, ~82%); E-cores 23-27 stay for system.slice. Explicit MemorySwapMax
    # keeps compressed zram (~4-6G RAM at 16-20G swap) from filling 100% globally.
    #
    # user.slice (22G/24G, 20G swap) sits above app-t3code.slice (18G/20G, 16G
    # swap) so agents hit their own ceiling before user.slice ever throttles SSH
    # sessions or the t3code.service daemon (~2G non-agent headroom: 20G + 2G <=
    # 22G MemoryHigh).
    slices = {
      system.sliceConfig.MemoryLow = "3G";
      user.sliceConfig = {
        AllowedCPUs = "0-22";
        MemoryHigh = "22G";
        MemoryMax = "24G";
        MemorySwapMax = "20G";
      };
      caspian.sliceConfig = {
        AllowedCPUs = "0-22";
        MemoryHigh = "2G";
        MemoryMax = "3G";
        MemorySwapMax = "2G";
      };
    };

    # T3 Code puts every agent scope under app-t3code.slice/app-t3code-agents.slice,
    # while t3code.service itself stays in app.slice. On startup T3 Code writes
    # runtime `systemctl --user set-property` limits onto app-t3code-agents.slice
    # from total host RAM (~25G/27G, ignoring user.slice), which outrank static
    # unit files on that slice. Capping the parent app-t3code.slice (where T3 Code
    # only sets CPUWeight/IOWeight/TasksMax) keeps agents strictly below user.slice
    # across restarts and reboots.
    #
    # ManagedOOMMemoryPressure=kill (plus ManagedOOMSwap=kill) breaks MemoryHigh +
    # MemorySwapMax thrashing livelocks by terminating only the single heaviest
    # reclaiming descendant agent scope instead of stalling at ~98% PSI forever.
    user.slices.app-t3code = {
      description = "T3 Code agents slice (memory-capped below user.slice)";
      sliceConfig = {
        MemoryHigh = "18G";
        MemoryMax = "20G";
        MemorySwapMax = "16G";
        ManagedOOMMemoryPressure = "kill";
        ManagedOOMSwap = "kill";
      };
    };

    # Enable oomd monitoring ONLY via opt-in on app-t3code.slice above: never set
    # enableUserSlices/enableSystemSlice/enableRootSlice here, or systemd-oomd
    # could pick SSH sessions, t3code.service, or system.slice services.
    # 75% full-stall PSI for 45s rides out brief Gradle/Playwright spikes (~25-60%
    # PSI under normal 8-agent load) while reliably breaking sustained livelocks.
    oomd = {
      enable = true;
      enableRootSlice = false;
      enableSystemSlice = false;
      enableUserSlices = false;
      settings.OOM = {
        SwapUsedLimit = "90%";
        DefaultMemoryPressureLimit = "75%";
        DefaultMemoryPressureDurationSec = "45s";
      };
    };
  };

  # Services are reached through the tunnel and the tailnet; from the LAN only
  # Pi-hole's DNS is open (see custom.services.lan).
  custom.services.lan.interfaces = [ "enp4s0" ];

  # Tailscale exit node (approve it once in the admin console). Clients using
  # it hand their DNS to this host, which resolves with its own resolv.conf:
  # Pi-hole first, the router only if Pi-hole is down.
  # The operator lets astroreen run `tailscale serve` (tailnet-only HTTPS with
  # a real certificate, e.g. for the AstroTime dev server) without sudo.
  services.tailscale = {
    useRoutingFeatures = "server";
    extraSetFlags = [
      "--advertise-exit-node"
    ];
  };
  networking.nameservers = [
    "127.0.0.1" # Pi-hole (published port 53)
    "192.168.50.1"
  ];

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. Set once at first install; never change it.
  system.stateVersion = "26.11"; # Did you read the comment?
}
