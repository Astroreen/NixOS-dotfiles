# AnyDesk remote desktop
{ pkgs, pkgs-stable, ... }:
{
  home.packages = [
    # patchelf 0.19 (unstable) adds a LOAD segment that overlaps the next one,
    # so ld.so segfaults in dl_main on start; 0.15 from stable patches it cleanly.
    (pkgs.anydesk.overrideAttrs (old: {
      postFixup =
        builtins.replaceStrings [ "patchelf \\" ] [ "${pkgs-stable.patchelf}/bin/patchelf \\" ]
          old.postFixup;
    }))
  ];
}
