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
  loginctl = "${pkgs.systemd}/bin/loginctl";
  systemctl = "${pkgs.systemd}/bin/systemctl";
  timeout = "${pkgs.coreutils}/bin/timeout";
  sleep = "${pkgs.coreutils}/bin/sleep";
  shellService = if dux.enable then "dms" else "caelestia";
  ipc =
    if dux.enable then
      "${lib.getExe config.programs.dank-material-shell.package} ipc call lock"
    else
      "${lib.getExe caelestia.package} ipc call lock";

  # Everything that must wait for PAM to open the login keyring.
  afterUnlock = pkgs.writeShellScript "hyprland-after-unlock" ''
    # PAM may have created login.keyring for the first time on this unlock.
    ${pkgs.systemd}/bin/busctl --user call org.freedesktop.secrets \
      /org/freedesktop/secrets org.freedesktop.Secret.Service SetAlias \
      so default /org/freedesktop/secrets/collection/login >/dev/null 2>&1 || true

    ${lib.concatMapStringsSep "\n" (
      cmd:
      "${hyprctl} eval ${lib.escapeShellArg "hl.exec_cmd(${lib.generators.toLua { } cmd})"} >/dev/null"
    ) config.custom.hyprland.postUnlockExec}
  '';

  # Locks the autologin session with the shell (or hyprlock on bare Hyprland),
  # waits for the password, then runs afterUnlock.
  #
  # --started-locked: Hyprland was launched with --locked-cmd, so input is
  # already blocked and the shell only has to put its surface on top.
  # Without it (an older NixOS generation whose SDDM lacks --locked-cmd, while
  # Home Manager is newer) the desktop is briefly usable until the shell locks.
  #
  # Never ends the session on failure: killing it from here sent every boot
  # back to a dead SDDM. A locked Hyprland with no lock surface is still safe.
  autologinLock = pkgs.writeShellScript "hyprland-autologin-lock" ''
    started_locked=0
    [ "''${1:-}" = --started-locked ] && started_locked=1

    # Initialize the secrets module before PAM tries to open login.keyring.
    ${pkgs.systemd}/bin/busctl --user call org.freedesktop.secrets \
      /org/freedesktop/secrets org.freedesktop.DBus.Peer Ping >/dev/null 2>&1 &

    ${
      if hasShell then
        ''
          # `ipc call` exits 0 even while the shell has not registered its
          # lock handler yet ("Target not found."), so a single early request
          # was silently lost. Repeat it until the shell reports a secure lock;
          # the shell ignores lock requests while it is already locking.
          since=$SECONDS
          until [ "$(${timeout} 2 ${ipc} isLocked 2>/dev/null)" = true ]; do
            # Started locked, Hyprland only reports false after an unlock.
            if [ "$started_locked" = 1 ] && [ "$(${hyprctl} locked)" = false ]; then
              break
            fi
            ${timeout} 2 ${ipc} lock >/dev/null 2>&1 || true
            # A shell stuck before locking: restart it, Hyprland stays locked.
            if (( SECONDS - since >= 20 )); then
              echo "Shell did not lock in 20 s, restarting ${shellService}" >&2
              ${systemctl} --user restart ${shellService} || true
              since=$SECONDS
            fi
            ${sleep} 0.5
          done
        ''
      else
        ''
          until ${lib.getExe config.programs.hyprlock.package} --grace 0 --immediate-render --no-fade-in; do
            ${sleep} 1
          done
        ''
    }
    # Shell IPC can disappear on a crash. Only Hyprland can confirm unlock.
    while true; do
      case "$(${hyprctl} locked)" in
        false) break ;;
        true) ${sleep} 0.5 ;;
        *) exit 1 ;;
      esac
    done

    exec ${afterUnlock}
  '';

  # SDDM's wayland-session wrapper passes this to Hyprland --locked-cmd.
  bootLock = pkgs.writeShellScript "hyprland-boot-lock" ''
    exec ${autologinLock} --started-locked
  '';

  # hyprland.start for every session not started with --locked-cmd.
  sessionStart = pkgs.writeShellScript "hyprland-session-start" ''
    service="$(${loginctl} show-session "$XDG_SESSION_ID" -p Service --value 2>/dev/null || true)"
    if [ "$service" = sddm-autologin ]; then
      # Autologin from an SDDM config without --locked-cmd (system rolled
      # back, Home Manager not): lock late instead of killing the session.
      exec ${autologinLock}
    fi
    # The greeter already authenticated this login and unlocked the keyring.
    exec ${afterUnlock}
  '';
in
{
  imports = [ ./hyprlock.nix ];

  config = lib.mkIf config.wayland.windowManager.hyprland.enable {
    programs.hyprlock.enable = !hasShell;
    xdg.configFile."hypr/boot-lock".source = bootLock;

    wayland.windowManager.hyprland.settings.on = lib.mkBefore [
      {
        _args = [
          "hyprland.start"
          (lib.generators.mkLuaInline ''
            function()
              if os.getenv("HYPRLAND_AUTOLOGIN") ~= "1" then
                hl.exec_cmd("${sessionStart}")
              end
            end'')
        ];
      }
    ];
  };
}
