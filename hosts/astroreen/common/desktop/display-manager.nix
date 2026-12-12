{
  config,
  lib,
  pkgs,
  ...
}:
let
  # https://github.com/Keyitdev/sddm-astronaut-theme
  # embeddedTheme picks one of its Themes/*.conf (astronaut, black_hole, cyberpunk, ...)
  sddm-astronaut = pkgs.sddm-astronaut.override { embeddedTheme = "astronaut"; };
  dm = config.services.displayManager;

  # Keep SDDM's login shell setup, but start the compositor locked before
  # any clients run. Manual logins keep the greeter's choice of desktop.
  waylandSession = pkgs.writeShellScript "sddm-wayland-session" ''
    set -eu
    service="$(${pkgs.systemd}/bin/loginctl show-session "$XDG_SESSION_ID" -p Service --value)"
    case "$service" in
      sddm-autologin)
        locker="$HOME/.config/hypr/boot-lock"
        test -x "$locker" || exit 1
        export HYPRLAND_AUTOLOGIN=1
        set -- ${config.programs.hyprland.package}/bin/start-hyprland -- --locked-cmd "$locker"
        ;;
      sddm) ;; # The greeter already authenticated this login.
      *) exit 1 ;;
    esac
    exec ${dm.sddm.package}/share/sddm/scripts/wayland-session "$@"
  '';
in
{
  # The theme has to be in systemPackages too, so its fonts and QML are found
  environment.systemPackages = [ sddm-astronaut ];

  services = {
    # Display managers
    displayManager = {
      # CAUTION: ENABLE ONLY ONE DISPLAY MANAGER AT A TIME
      sddm = {
        enable = true;
        package = pkgs.kdePackages.sddm; # Qt6 build, required by the astronaut theme
        wayland.enable = true;
        autoNumlock = true;
        theme = "sddm-astronaut-theme";
        extraPackages = [ sddm-astronaut ];
        # Only autologin once at boot; an explicit logout returns to SDDM.
        autoLogin.relogin = false;
        settings.Wayland.SessionCommand = lib.mkIf dm.autoLogin.enable (toString waylandSession);
      };
      gdm = {
        enable = false;
      };

      # Only Hyprland has the locked startup path. Other desktops use SDDM.
      autoLogin = {
        enable = config.programs.hyprland.enable && dm.defaultSession == "hyprland";
        user = "astroreen";
      };
    };

    greetd = {
      enable = false;
      settings = {
        default_session = {
          command = "Hyprland";
          user = "astroreen";
        };
      };
    };
  };
}
