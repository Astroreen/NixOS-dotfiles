{ host, lib, ... }:
let
  # Each private key stays on its originating host. The two older machines
  # use the existing server identity, also authorized for server recovery.
  identities = {
    aktkc = "server";
    pc = "server";
    hercules = "nixos-peers";
    laptop = "nixos-peers";
  };
  peerNames = lib.concatStringsSep "," (builtins.attrNames identities);
in
{
  users.users.astroreen.openssh.authorizedKeys = {
    keyFiles = [ ../../common/base/server.pub ];
    keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKNrIp8BoNVQTfXOG7XOaVGuoT+Qqk/zTJSuUqJytfGm astroreen@hercules"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKz5PhLPhSrJ0WrLjCCezHOaEgIjytRTRrC1VzJMQwMr astroreen@laptop"
    ];
  };

  # Match the name typed by the user even if ~/.ssh/config maps it to a LAN IP.
  programs.ssh.extraConfig = ''
    Match originalhost ${peerNames} localuser astroreen user astroreen
      IdentityFile ~/.ssh/${identities.${host}}
    Host *
  '';

  services.openssh = {
    enable = true;

    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no"; # Disable root login for security

      # Allows SSH to authenticate users through the system's standard login mechanism
      UsePAM = true;
    };

    openFirewall = false; # Don't open the default SSH port in the firewall, we have own settings.
    ports = [ 22 ];
  };

  # sshd waits for network, but NOT specifically for tailscale - a tailscale
  # outage (expired auth, network flap, broken update) must never block
  # SSH/console recovery access on a headless/WoL host. The firewall rule
  # in tailscale.nix applies dynamically once tailscale0 appears, so no startup
  # ordering against tailscaled is needed for that either.
  systemd.services.sshd = {
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
  };
}
