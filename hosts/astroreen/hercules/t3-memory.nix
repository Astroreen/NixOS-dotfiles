{ pkgs, ... }:
let
  guard = "${pkgs.python3}/bin/python3 -u ${./t3_memory.py}";
in
{
  # Run as the owner of the scopes, outside the memory-capped agent slice.
  systemd.user.services.t3-memory = {
    description = "Temporarily pause T3 agents under sustained memory pressure";
    wantedBy = [ "default.target" ];
    unitConfig.ConditionUser = "astroreen";
    serviceConfig = {
      ExecStart = guard;
      ExecStopPost = "${guard} --recover";
      Restart = "on-failure";
      RestartSec = 3;
      RuntimeDirectory = "t3-memory";
      RuntimeDirectoryMode = "0700";
      RuntimeDirectoryPreserve = "yes";
      NoNewPrivileges = true;
      TimeoutStopSec = 20;
    };
  };
}
