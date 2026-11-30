# t3code package (fork of the nixpkgs recipe, pinned to the newest upstream
# NIGHTLY tag in ./source.nix; nixpkgs only tracks stable releases and lags).
{
  callPackage,
  cctools,
  copyDesktopItems,
  electron_44,
  installShellFiles,
  jq,
  lib,
  libicns,
  libsecret,
  libxkbcommon,
  makeBinaryWrapper,
  makeDesktopItem,
  node-gyp,
  nodejs_26,
  patchelf,
  pkg-config,
  python3,
  spdx-license-list-data,
  stdenv,
  vulkan-loader,
  writeDarwinBundle,
  xcbuild,
  fetchPnpmDeps,
  pnpm_12,
  pnpmConfigHook,
  pnpmBuildHook,
  cacert,
  source ? callPackage ./source.nix { },
  t3code-hyprland-snap-shot ? callPackage ./hyprland-snap-shot.nix { inherit source; },
}:

stdenv.mkDerivation (
  finalAttrs:
  let
    appName = "T3 Code (Alpha)";
    electron = electron_44;
    # Upstream package.json requires Node.js 26; the nixpkgs default is still 24.
    nodejs = nodejs_26;
    pnpm = pnpm_12;
    nodeArch = stdenv.hostPlatform.node.arch;
    desktopIcon =
      if stdenv.hostPlatform.isDarwin then
        "assets/prod/black-macos-1024.png"
      else
        "assets/prod/black-universal-1024.png";

  in
  {
    pname = "t3code-unwrapped";
    inherit (source) version src;
    strictDeps = true;
    __structuredAttrs = true;

    postPatch = ''
      substituteInPlace apps/web/vite.config.ts \
        --replace-fail 'const host = explicitHost || "localhost";' \
                       'const host = explicitHost || "127.0.0.1";'

      mkdir -p .generated/third-party-licenses/spdx/v3.28.0
      cp ${spdx-license-list-data.json}/json/details/*.json \
        .generated/third-party-licenses/spdx/v3.28.0
    '';

    nativeBuildInputs = [
      installShellFiles
      jq
      makeBinaryWrapper
      node-gyp
      nodejs
      python3
      pnpmConfigHook
      pnpmBuildHook
      pnpm
      cacert
    ]
    ++ lib.optionals stdenv.hostPlatform.isLinux [
      copyDesktopItems
      patchelf
      pkg-config
    ]
    ++ lib.optionals stdenv.hostPlatform.isDarwin [
      cctools.libtool
      libicns
      writeDarwinBundle
      xcbuild
    ];

    buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
      libsecret
      libxkbcommon
      vulkan-loader
    ];

    pnpmWorkspaces = [
      # `...` suffix is used to also include other workspace packages that are
      # directly or indirectly depended on by the listed packages, such as
      # `@t3tools/contracts` and `@t3tools/shared`.
      "@t3tools/monorepo"
      "t3..."
      "@t3tools/desktop..."
      "@t3tools/scripts..."
    ];

    pnpmDeps = fetchPnpmDeps {
      inherit pnpm;
      inherit (finalAttrs)
        pname
        version
        src
        pnpmWorkspaces
        ;

      fetcherVersion = 5;
      hash = "sha256-k2/mj7fwcp3QIdH0VqrI9ubwwGma7+xPjVaTL51aGXo=";
    };

    preBuild = ''
      # pnpm otherwise detects the package version updates below as
      # dependency drift and runs another install, including lifecycle scripts.
      export pnpm_config_verify_deps_before_run=false

      node scripts/update-release-package-versions.ts ${finalAttrs.version}

      export npm_config_nodedir=${nodejs}
      export ELECTRON_SKIP_BINARY_DOWNLOAD=1
      # Exclude the `@t3tools/monorepo` workspace from the pending rebuild since
      # `vp config` needs git
      pnpm rebuild --pending "''${pnpmInstallFlags[@]}" --filter '!@t3tools/monorepo'
    '';

    pnpmBuildScript = "build:desktop";

    postBuild = ''
      pnpm vp cache clean
    '';

    # Many dependencies vendors many prebuilt native artifacts for non-host
    # platforms, and some of those binaries are statically linked. Let fixup
    # handle wrappers, shebangs, and stripping, but skip patchelf on the
    # vendored tree.
    dontPatchELF = true;
    # The tmpdir audit hook also shells out to patchelf while scanning every
    # vendored ELF for leaked build paths. That produces spurious warnings on
    # some dependencies' static foreign-platform binaries.
    noAuditTmpdir = true;

    installPhase = ''
      runHook preInstall

      mkdir --parents "$out"/libexec/t3code/apps/desktop "$out"/libexec/t3code/apps/server
      cp --recursive --no-preserve=mode node_modules "$out"/libexec/t3code
      cp --recursive --no-preserve=mode apps/server/{node_modules,dist} "$out"/libexec/t3code/apps/server
      cp --recursive --no-preserve=mode \
        apps/desktop/{package.json,node_modules,dist-electron} \
        "$out"/libexec/t3code/apps/desktop

      # Electron names its libsecret safeStorage key after productName, and
      # upstream renamed it "T3 Code (Alpha)" -> "T3 Code (Beta)" in 0.1.x. A
      # new name means a new key, so ~/.t3/userdata/connection-catalog.json
      # (encrypted with the old one) no longer decrypts and the window loses
      # its local environment: no projects, threads, theme or settings. Pin
      # the name so every upgrade keeps reading the same key.
      jq --arg name ${lib.escapeShellArg appName} '.productName = $name' \
        apps/desktop/package.json > "$out"/libexec/t3code/apps/desktop/package.json

      mkdir --parents "$out"/libexec/t3code/apps/desktop/prod-resources
      install --mode=444 ${desktopIcon} \
        "$out"/libexec/t3code/apps/desktop/prod-resources/icon.png
    ''
    + lib.optionalString stdenv.hostPlatform.isLinux ''
      install -Dm755 \
        native/browser-secret/build/${nodeArch}/t3-browser-secret \
        "$out"/libexec/t3code/apps/desktop/prod-resources/browser-secret/t3-browser-secret

      # Unpackaged Electron resolves Hyprland SnapShot from appRoot/native/hyprland-snap-shot/target/release.
      # Must be a regular file (not a symlink): HyprlandSnapShot.ts checks lstat().isSymbolicLink().
      install -Dm755 \
        ${lib.getExe t3code-hyprland-snap-shot} \
        "$out"/libexec/t3code/native/hyprland-snap-shot/target/release/t3-hyprland-snap-shot

      # Patch RPATH on vendored Linux host-arch native addons/libraries instead of
      # polluting LD_LIBRARY_PATH into spawned terminals and coding agents:
      # - @crowecawcaw/xa11y needs libxkbcommon (SnapShot accessibility tree)
      # - @transcribe-cpp Vulkan backend needs libvulkan + /run/opengl-driver/lib (GPU speech-to-text)
      # - node-pty, sharp, koffi, utf-8-validate, transcribe-cpp need libstdc++.so.6
      find "$out"/libexec/t3code/node_modules/.pnpm -type f \
        -path "*/@crowecawcaw/xa11y-linux-${nodeArch}-gnu/xa11y.linux-${nodeArch}-gnu.node" \
        -exec patchelf --add-rpath "${
          lib.makeLibraryPath [
            libxkbcommon
            stdenv.cc.cc.lib
          ]
        }" {} +
      find "$out"/libexec/t3code/node_modules/.pnpm -type f \
        -path "*/@transcribe-cpp/linux-${nodeArch}-cpu-vulkan/libggml-vulkan.so" \
        -exec patchelf --add-rpath "${
          lib.makeLibraryPath [
            vulkan-loader
            stdenv.cc.cc.lib
          ]
        }:/run/opengl-driver/lib" {} +
      find "$out"/libexec/t3code/node_modules/.pnpm -type f \( \
        -path "*/@transcribe-cpp/linux-${nodeArch}-cpu-vulkan/*.so" \
        -o -path "*/node-pty/prebuilds/linux-${nodeArch}/pty.node" \
        -o -path "*/@img/sharp-linux-${nodeArch}/lib/*.node" \
        -o -path "*/@koromix/koffi-linux-${nodeArch}/linux_${nodeArch}/koffi.node" \
        -o -path "*/utf-8-validate/prebuilds/linux-${nodeArch}/utf-8-validate.node" \
      \) ! -name "libggml-vulkan.so" \
        -exec patchelf --add-rpath "${lib.makeLibraryPath [ stdenv.cc.cc.lib ]}" {} +
    ''
    + ''

      find "$out"/libexec/t3code -xtype l -delete

      makeWrapper ${lib.getExe nodejs} "$out"/bin/t3 \
        --add-flags "$out"/libexec/t3code/apps/server/dist/bin.mjs

      # Electron (Chromium) statically links libc++ and does NOT provide
      # libstdc++.so.6, but the vendored N-API prebuilds (e.g. node-pty's
      # pty.node) dlopen it at runtime — without this the desktop backend
      # crashes in a loop with a masked "Cannot find module" error.
      makeWrapper ${lib.getExe electron} "$out"/bin/t3code-desktop \
        --add-flags "$out"/libexec/t3code/apps/desktop \
        --inherit-argv0 \
        ${lib.optionalString stdenv.hostPlatform.isLinux ''--prefix LD_LIBRARY_PATH : "${
          lib.makeLibraryPath [ stdenv.cc.cc.lib ]
        }"''}
    ''
    + lib.optionalString stdenv.hostPlatform.isDarwin ''
      # node-pty tries to chmod this helper at runtime, but the Nix store is
      # immutable by then.
      find "$out"/libexec/t3code \
        -path '*/node-pty/prebuilds/darwin-*/spawn-helper' \
        -exec chmod 755 {} +

      mkdir --parents "$out/Applications/${appName}.app/Contents/"{MacOS,Resources}
      png2icns \
        "$out/Applications/${appName}.app/Contents/Resources/t3code.icns" \
        ${desktopIcon}

      # writeDarwinBundle is a shebangless bash script; run it explicitly via
      # stdenv.shell to avoid Darwin's intermittent ENOEXEC fallback issues.
      ${stdenv.shell} ${lib.getExe writeDarwinBundle} \
        "$out" "${appName}" t3code-desktop t3code
    ''
    + ''
      mkdir --parents \
        "$out"/share/icons/hicolor/{1024x1024,scalable}/apps
      install --mode=444 ${desktopIcon} \
        "$out"/share/icons/hicolor/1024x1024/apps/t3code.png
      install --mode=444 assets/prod/logo.svg \
        "$out"/share/icons/hicolor/scalable/apps/t3code.svg

      runHook postInstall
    '';

    postInstall = lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
      for shell in bash fish zsh; do
        installShellCompletion --cmd t3 --"$shell" <("$out/bin/t3" --completions "$shell")
      done
    '';

    desktopItems = [
      (makeDesktopItem {
        name = "t3code";
        desktopName = appName;
        comment = "Minimal web GUI for coding agents";
        exec = "t3code-desktop %U";
        terminal = false;
        icon = "t3code";
        startupWMClass = "com.t3tools.T3Code";
        categories = [ "Development" ];
        mimeTypes = [ "x-scheme-handler/t3code" ];
      })
    ];

    passthru = lib.optionalAttrs stdenv.hostPlatform.isLinux {
      hyprlandSnapShot = t3code-hyprland-snap-shot;
    };

    meta = {
      description = "Minimal web GUI for coding agents";
      homepage = "https://t3.codes";
      downloadPage = "https://t3.codes/download";
      changelog = "https://github.com/pingdotgg/t3code/releases/tag/${finalAttrs.src.tag}";
      license = lib.licenses.mit;
      maintainers = with lib.maintainers; [
        iamanaws
        qweered
      ];
      mainProgram = "t3code-desktop";
      inherit (nodejs.meta) platforms;
    };
  }
)
