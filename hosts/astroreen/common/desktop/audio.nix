{ pkgs, ... }: {

  services = {
    pulseaudio.enable = false;
    pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      wireplumber.enable = true;
    };
  };

  environment.systemPackages = with pkgs; [
    pipewire.jack # Run JACK clients with pw-jack without changing the session's LD_LIBRARY_PATH.
    playerctl # Music player control
    ffmpeg-full
  ];
}
