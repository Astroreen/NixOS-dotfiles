{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.custom) dux caelestia;
  hasShell = dux.enable || caelestia.enable;
  hyprctl = "${inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland}/bin/hyprctl";
  ipc =
    if dux.enable then
      "${lib.getExe config.programs.dank-material-shell.package} ipc call lock"
    else
      "${lib.getExe caelestia.package} ipc call lock";

  postUnlock = pkgs.writeShellScript "hyprland-post-unlock" ''
    # Home Manager and NixOS switch independently. An old SDDM config can
    # still autologin without --locked-cmd. Never treat that as a manual login.
    if [ "''${HYPRLAND_AUTOLOGIN:-}" != 1 ] &&
       [ "$(${pkgs.systemd}/bin/loginctl show-session "$XDG_SESSION_ID" -p Service --value)" = sddm-autologin ]; then
      ${pkgs.systemd}/bin/loginctl terminate-session "$XDG_SESSION_ID"
      exit 1
    fi

    ${lib.concatMapStringsSep "\n" (
      cmd:
      "${hyprctl} eval ${lib.escapeShellArg "hl.exec_cmd(${lib.generators.toLua { } cmd})"} >/dev/null"
    ) config.custom.hyprland.postUnlockExec}
  '';

  # Hyprland --locked-cmd starts this before graphical-session.target.
  # Only wait for the shell to become ready, never time out password entry.
  bootLock = pkgs.writeShellScript "hyprland-boot-lock" ''
    fail() {
      echo "Could not start the session locker, returning to SDDM" >&2
      ${pkgs.systemd}/bin/loginctl terminate-session "$XDG_SESSION_ID"
      exit 1
    }

    # Initialize the secrets module before PAM tries to open login.keyring.
    ${pkgs.systemd}/bin/busctl --user call org.freedesktop.secrets \
      /org/freedesktop/secrets org.freedesktop.DBus.Peer Ping >/dev/null 2>&1 &

    ${
      if hasShell then
        ''
          until ${pkgs.coreutils}/bin/timeout 2 ${ipc} lock >/dev/null 2>&1; do
            (( SECONDS < 30 )) || fail
            sleep 0.2
          done

          until [ "$(${pkgs.coreutils}/bin/timeout 2 ${ipc} isLocked)" = true ]; do
            [ "$(${hyprctl} locked)" = false ] && break
            (( SECONDS < 30 )) || fail
            sleep 0.2
          done
        ''
      else
        ''
          ${lib.getExe config.programs.hyprlock.package} --grace 0 --immediate-render --no-fade-in || fail
        ''
    }
    # Shell IPC can disappear on a crash. Only Hyprland can confirm unlock.
    while true; do
      case "$(${hyprctl} locked)" in
        false) break ;;
        true) sleep 0.5 ;;
        *) exit 1 ;;
      esac
    done

    # PAM may have created login.keyring for the first time on this unlock.
    ${pkgs.systemd}/bin/busctl --user call org.freedesktop.secrets \
      /org/freedesktop/secrets org.freedesktop.Secret.Service SetAlias \
      so default /org/freedesktop/secrets/collection/login >/dev/null 2>&1 || true
    exec ${postUnlock}
  '';
in
{
  imports = [ ./hyprlock.nix ];

  config = lib.mkIf config.wayland.windowManager.hyprland.enable {
    programs.hyprlock.enable = !hasShell;
    xdg.configFile."hypr/boot-lock".source = bootLock;

    # A password login already unlocked the keyring. Autologin runs the same
    # commands from bootLock instead, exactly once per session.
    wayland.windowManager.hyprland.settings.on = lib.mkBefore [
      {
        _args = [
          "hyprland.start"
          (lib.generators.mkLuaInline ''
            function()
              if os.getenv("HYPRLAND_AUTOLOGIN") ~= "1" then
                hl.exec_cmd("${postUnlock}")
              end
            end'')
        ];
      }
    ];
  };
}
