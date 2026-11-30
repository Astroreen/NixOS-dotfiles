{
  pkgs,
  ...
}:
{
  # Shared libraries needed by prebuilt non-Nix binaries on headless servers
  # (on top of ../base/nix-ld.nix). In particular, T3 Code downloads Google's
  # `chrome-headless-shell` into ~/.t3/tools/chrome-headless-shell/ for its
  # `preview_*` browser automation and `html_preview` / `html_render` tools.
  programs.nix-ld.libraries = with pkgs; [
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    dbus
    expat
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    libdrm
    libgbm
    libxkbcommon
    mesa
    nspr
    nss
    pango
    vulkan-loader
    libX11
    libxcb
    libXcomposite
    libXdamage
    libXext
    libXfixes
    libXrandr
  ];
}
