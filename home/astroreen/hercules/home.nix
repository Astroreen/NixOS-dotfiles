_: {
  imports = [
    ../common/server # Headless server home shared by all server hosts

    ./astro-dashboard.nix # FastAPI dashboard from ~/astro (moved from aktkc)
    ../profiles/terminal/dictation # Only its transcription server, see below
  ];

  # No external MCP processes per agent. T3 still supplies its control channel.
  custom.ai.disableExternalMcp = true;

  # faster-whisper server on the RTX 4080 SUPER for the desktops' dictation in
  # `remote` mode and the Astro dashboard. 0.0.0.0: the host firewall keeps it
  # tailnet-only.
  #
  # Model: stock large-v3 (the module default, Systran/faster-whisper-large-v3).
  # The Russian fine-tune bzikst/faster-whisper-large-v3-russian had a lower WER
  # on paper but kept appending fluent text that was never said, even with the
  # server's anti-hallucination settings; turbo was clearly worse on Russian.
  custom.dictation = {
    server.enable = true;
    host = "0.0.0.0";
    # Give the ~3.6 GB of VRAM back to other GPU services between dictations.
    server.idleUnloadMinutes = 10;
  };

  # Android emulator for T3 Code's device tools (Device panel), given to the
  # T3 service only. astrotime-36 is the AstroTime app's test device (KVM:
  # astroreen is in `kvm`, hosts/astroreen/common/base/user.nix).
  custom.t3code = {
    android = {
      enable = true;
      avds.astrotime-36.device = "pixel_7";
    };

    # https://hercules.<tailnet>.ts.net:8443 for linking this T3 server from
    # another T3 Code (plain http is refused), plus the AstroTime dev server
    # and CLIProxyAPI (:8317, bound to 127.0.0.1 on the host).
    # Note: boat-proxy (:8318) is served by its own root systemd unit over a
    # private Unix socket so unprivileged local accounts cannot reach it.
    tailscaleServe = {
      enable = true;
      extraProxies = {
        "5180" = "http://127.0.0.1:5180";
        "8317" = "http://127.0.0.1:8317";
      };
    };
  };
}
