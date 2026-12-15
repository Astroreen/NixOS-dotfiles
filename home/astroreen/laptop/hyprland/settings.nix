{
  # The panel can show a custom 1080p mode unscaled in the top left.
  # Native scanout at 4/3 scale keeps the logical desktop at 1920x1080.
  monitor = [
    {
      output = "eDP-1";
      mode = "2560x1440@165";
      position = "0x0";
      scale = "1.3333334";
    }
  ];

  # `gestures` is not a top-level hl.* function - HM's naive key->function
  # mapping tried to call `hl.gestures({...})`, which doesn't exist ->
  # "attempt to call a nil value (field 'gestures')". Like general/decoration/
  # dwindle/misc/animations in settings/default.nix, workspace-swipe options
  # live under `config` and get folded into the single hl.config({...}) call.
  config = {
    gestures = {
      workspace_swipe_distance = 300;
      workspace_swipe_invert = true;
      workspace_swipe_cancel_ratio = 0.5;
      workspace_swipe_create_new = true; # Create new workspace when swiping beyond the last workspace
      workspace_swipe_forever = false;
    };

    # Hardware cursors. The default (2, auto) means software cursors whenever
    # an NVIDIA GPU is present alongside another one (Hyprland 0.57
    # CMonitor::shouldUseSoftwareCursors: isNvidia() && isMgpu()), which is
    # always true on this Intel + NVIDIA PRIME laptop even though eDP-1 is
    # driven by the iGPU. A software cursor is drawn into the frame itself, so
    # every screenshot keeps it, even "without cursor" (dux P toggle, `dms
    # screenshot --cursor off`). If an output rejects the hardware plane,
    # Hyprland still falls back to software for that output alone.
    cursor.no_hardware_cursors = 0;
  };

  # hl.gesture() needs a real Lua
  # table, not the old hyprlang comma-string. A raw string like
  # "4, horizontal, workspace" gets transliterated verbatim into
  # `hl.gesture("4, horizontal, workspace")`, which is a Lua string, not
  # a table - hence "hl.gesture: expected a table" at runtime.
  # Schema per https://wiki.hypr.land/Configuring/Advanced-and-Cool/Gestures/ :
  #   fingers (int), direction (string), action (string),
  #   optional: mods, scale, workspace_name, disable_inhibit.
  gesture = [
    {
      fingers = 4;
      direction = "horizontal";
      action = "workspace";
    }
    {
      fingers = 4;
      direction = "vertical";
      action = "special";
      workspace_name = "special";
    }
    {
      fingers = 3;
      direction = "swipe";
      action = "move";
    }
    {
      fingers = 3;
      direction = "pinch";
      action = "resize";
    }
  ];
}
