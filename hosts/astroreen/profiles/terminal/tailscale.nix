_: {
  # Enable IP forwarding for Tailscale exit node and subnet routing
  boot.kernel.sysctl = {
    "net.ipv4.ip_forward" = 1;
    "net.ipv6.conf.all.forwarding" = 1;
  };

  services = {
    tailscale = {
      enable = true;
      openFirewall = true; # Automatically open necessary firewall ports for Tailscale
      # Let astroreen manage `tailscale serve` (e.g. t3code-tailscale-serve) without sudo.
      extraSetFlags = [
        "--operator=astroreen"
        "--ssh=false" # Clear the persisted preference so OpenSSH handles tailnet port 22.
      ];
    };

    tailscaleAuth = {
      enable = true; # Whether to enable tailscale.nginx-auth, to authenticate users via tailscale.
    };
  };

  # Also apply extraSetFlags on a switch that leaves tailscaled running.
  systemd.services.tailscaled-set.wantedBy = [ "multi-user.target" ];

  # Servers additionally allow SSH outside the tailnet for recovery.
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 22 ];
}
