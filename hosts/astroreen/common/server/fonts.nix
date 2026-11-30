{
  pkgs,
  ...
}:
{
  # Fonts for headless browser rendering (T3 Code `preview_*`, `html_preview`,
  # `html_render`). Without full sans/serif/mono/emoji families, headless
  # Chrome falls back to a single Book-weight DejaVu Sans face with no bold,
  # italic, monospace, or emoji glyphs.
  fonts.packages = with pkgs; [
    dejavu_fonts
    liberation_ttf
    ibm-plex
    noto-fonts-color-emoji
  ];
}
