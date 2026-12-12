{ config, lib, ... }:
let
  wallpaper = ../../../common/assets/astronaut.jpg;
  avatar = ../../../common/assets/avatar.jpg;
  font = "JetBrainsMono Nerd Font";
  lock = "pidof hyprlock || ${lib.getExe config.programs.hyprlock.package} --grace 0";
in
lib.mkIf config.programs.hyprlock.enable {
  # Only used on bare Hyprland. The shells have their own idle and sleep hooks.
  custom.keybinds.binds.lock = {
    description = lib.mkDefault "Lock screen";
    key = lib.mkDefault "SUPER + L";
    exec = lib.mkDefault lock;
  };

  services.hypridle = {
    enable = true;
    systemdTarget = "hyprland-session.target";
    settings = {
      general = {
        lock_cmd = lock;
        before_sleep_cmd = "loginctl lock-session";
        inhibit_sleep = 3;
      };
      listener = [
        {
          timeout = 900;
          on-timeout = lock;
        }
      ];
    };
  };

  programs.hyprlock = {
    settings = {
      general = {
        hide_cursor = false;
        ignore_empty_input = true;
        immediate_render = true;
      };

      animations = {
        enabled = true;
        bezier = "easeOutQuint, 0.23, 1, 0.32, 1";
        animation = [
          "fadeIn, 0"
          "fadeOut, 1, 3, easeOutQuint"
          "inputFieldDots, 1, 2, easeOutQuint"
        ];
      };

      background = [
        {
          monitor = "";
          path = "${wallpaper}";
          color = "rgb(18, 18, 22)";
          blur_passes = 2;
          blur_size = 5;
          brightness = 0.7;
        }
      ];

      image = [
        {
          monitor = "";
          path = "${avatar}";
          size = 110;
          rounding = -1;
          border_size = 2;
          border_color = "rgba(255, 255, 255, 0.25)";
          position = "0, 60";
          halign = "center";
          valign = "center";
        }
      ];

      label = [
        {
          monitor = "";
          text = "$TIME";
          color = "rgba(242, 242, 247, 0.95)";
          font_size = 76;
          font_family = font;
          position = "0, 260";
          halign = "center";
          valign = "center";
          shadow_passes = 2;
        }
        {
          monitor = "";
          text = ''cmd[update:60000] date +"%a, %d %b %Y"'';
          color = "rgba(242, 242, 247, 0.72)";
          font_size = 18;
          font_family = font;
          position = "0, 185";
          halign = "center";
          valign = "center";
          shadow_passes = 1;
        }
        {
          monitor = "";
          text = "$LAYOUT[EN,RU,LT]";
          onclick = "hyprctl switchxkblayout all next";
          color = "rgba(242, 242, 247, 0.65)";
          font_size = 13;
          font_family = font;
          position = "0, -105";
          halign = "center";
          valign = "center";
        }
      ];

      input-field = [
        {
          monitor = "";
          size = "280, 48";
          outline_thickness = 2;
          dots_size = 0.25;
          dots_spacing = 0.2;
          dots_center = true;
          outer_color = "rgba(255, 255, 255, 0.22)";
          inner_color = "rgba(24, 24, 30, 0.75)";
          font_color = "rgb(242, 242, 247)";
          font_family = font;
          check_color = "rgb(138, 180, 248)";
          fail_color = "rgb(242, 139, 130)";
          fade_on_empty = false;
          placeholder_text = ''<span foreground="##a6adc8">Password...</span>'';
          fail_text = "<i>$PAMFAIL <b>($ATTEMPTS)</b></i>";
          rounding = 14;
          position = "0, -50";
          halign = "center";
          valign = "center";
          shadow_passes = 2;
        }
      ];
    };
  };
}
