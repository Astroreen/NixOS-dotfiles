_: {
  users.users.astroreen = {
    isNormalUser = true;
    description = "astroreen";
    extraGroups = [
      "networkmanager"
      "wheel"
      "video"
      "render"
      "audio"
      "input"
      "seat"
      "bluetooth"
      "docker"
      "wireshark"
      "dialout"
      "kvm"
      "libvirtd"
      "dialout"
    ];
  };

  # astroreen is the only wheel member on every host (the servers' `agent`
  # account is not in wheel), so sudo never asks: remote deploys and agents
  # in astroreen's session run root commands non-interactively.
  security.sudo.wheelNeedsPassword = false;

  # Background user services (e.g. T3 Code's `systemd-inhibit --what=sleep`
  # keep-awake) run outside an active local seat session, where logind's
  # default polkit policy requires interactive auth. Allow wheel to hold sleep
  # inhibitors non-interactively on both servers and lingering sessions.
  security.polkit.extraConfig = ''
    polkit.addRule(function(action, subject) {
      if (action.id == "org.freedesktop.login1.inhibit-block-sleep" &&
          subject.isInGroup("wheel")) {
        return polkit.Result.YES;
      }
    });
  '';

  nix.settings.trusted-users = [
    "root"
    "astroreen"
  ];
}
