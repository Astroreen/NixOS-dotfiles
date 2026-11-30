{
  lib,
  callPackage,
  rustPlatform,
  source ? callPackage ./source.nix { },
}:

rustPlatform.buildRustPackage {
  pname = "t3code-hyprland-snap-shot";
  inherit (source) version src;

  sourceRoot = "${source.src.name}/native/hyprland-snap-shot";

  cargoHash = "sha256-oki1DAzUJ/8YIFhaJlw2wOukiQMcAaexdJqxDcFXFW4=";

  meta = {
    description = "Hyprland window capture and feedback helper for T3 Code SnapShots";
    homepage = "https://t3.codes";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "t3-hyprland-snap-shot";
  };
}
