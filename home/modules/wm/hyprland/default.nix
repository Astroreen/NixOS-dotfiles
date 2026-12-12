# Generic Hyprland helpers (options only; profiles supply concrete values).
{ lib, ... }:
{
  options.custom.hyprland.postUnlockExec = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = ''
      Hyprland `hl.exec_cmd` commands (supporting `[rules]` prefixes) launched
      after the autologin session unlocks so PAM has opened the login
      keyring. On authenticated logins they launch immediately.
    '';
  };
}
