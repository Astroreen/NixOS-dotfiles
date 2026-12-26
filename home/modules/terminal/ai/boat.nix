# Generic Home Manager module for boat.dev CLI and SSH workspaces.
# Routes Boat API calls through a private key-injecting reverse proxy
# (`proxyUrl`, e.g. `custom.services.boatProxy` over Tailscale Serve),
# authenticating to the proxy with `proxyTokenFile` (mode 0600) so the real
# BOAT_API_KEY never leaves the proxy host.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.ai.boat;

  proxyOrigin = lib.removeSuffix "/" cfg.proxyUrl;

  loadProxyToken = ''
    if [ -z "''${BOAT_API_KEY:-}" ]; then
      tokenFile=${lib.escapeShellArg cfg.proxyTokenFile}
      if [ -r "$tokenFile" ]; then
        BOAT_API_KEY=$(tr -d '\r\n' < "$tokenFile")
        export BOAT_API_KEY
      fi
    fi
    if [ -z "''${BOAT_API_KEY:-}" ]; then
      echo "[boat] BOAT_API_KEY is not set and ${cfg.proxyTokenFile} is missing or empty." >&2
      exit 1
    fi
  '';

  boatWrapped = pkgs.writeShellScriptBin "boat" ''
    set -euo pipefail
    export BOAT_NO_UPDATE=1

    # Interactive account-management commands talk to boat.dev directly;
    # sandbox API calls go through the tailnet proxy unless BOAT_DIRECT=1.
    case "''${1:-}" in
      onboard|login|logout|api-key|dashboard|help|-h|--help|-V|--version) ;;
      *)
        if [ "''${BOAT_DIRECT:-0}" != "1" ]; then
          : "''${BOAT_API_URL:=${proxyOrigin}}"
          export BOAT_API_URL
          ${loadProxyToken}
        fi
        ;;
    esac

    exec ${lib.getExe cfg.package} "$@"
  '';

  boatRebuildSnapshot = pkgs.writeShellScriptBin "boat-rebuild-snapshot" ''
    export PATH=${
      lib.makeBinPath [
        boatWrapped
        pkgs.coreutils
        pkgs.jq
        pkgs.openssh
      ]
    }:"$PATH"
    export BOAT_DEFAULT_SNAPSHOT=${lib.escapeShellArg cfg.defaultSnapshot}
    exec ${pkgs.bash}/bin/bash ${./boat-rebuild-snapshot.sh} "$@"
  '';

  boatWorktree = pkgs.writeShellScriptBin "boat-worktree" ''
    export PATH=${
      lib.makeBinPath [
        boatWrapped
        pkgs.coreutils
        pkgs.git
        pkgs.gnutar
        pkgs.gzip
        pkgs.openssh
      ]
    }:"$PATH"
    exec ${pkgs.bash}/bin/bash ${./boat-worktree.sh} "$@"
  '';

  boatShellFunction = ''
    boat() {
      local current_file convo_file old_current_file old_convo_file boat_status current_id current_convo
      current_file=$(mktemp)
      convo_file=$(mktemp)
      old_current_file=''${BOAT_CURRENT_ID_FILE-}
      old_convo_file=''${BOAT_CURRENT_CONVO_FILE-}
      export BOAT_CURRENT_ID_FILE="$current_file"
      export BOAT_CURRENT_CONVO_FILE="$convo_file"
      command ${lib.getExe boatWrapped} "$@"
      boat_status=$?
      if [ "$boat_status" -eq 0 ]; then
        case "''${1:-}" in
          new|start|fork)
            if [ -s "$current_file" ]; then
              current_id=$(tr -d '[:space:]' < "$current_file")
              if [ -n "$current_id" ]; then export BOAT_CURRENT_ID="$current_id"; fi
            fi
            ;;
          prompt)
            if [ -s "$convo_file" ]; then
              IFS= read -r current_convo < "$convo_file" || current_convo=""
              if [ -n "$current_convo" ]; then export BOAT_CURRENT_CONVO="$current_convo"; fi
            fi
            ;;
        esac
      fi
      if [ -n "$old_current_file" ]; then export BOAT_CURRENT_ID_FILE="$old_current_file"; else unset BOAT_CURRENT_ID_FILE; fi
      if [ -n "$old_convo_file" ]; then export BOAT_CURRENT_CONVO_FILE="$old_convo_file"; else unset BOAT_CURRENT_CONVO_FILE; fi
      rm -f "$current_file" "$convo_file"
      return "$boat_status"
    }
  '';
in
{
  options.custom.ai.boat = {
    enable = lib.mkEnableOption "boat.dev CLI and SSH workspaces";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../../../package/terminal/ai/boat.nix { };
      description = "Boat CLI package to install.";
    };

    proxyUrl = lib.mkOption {
      type = lib.types.str;
      example = "https://server.tailnet.ts.net:8318";
      description = ''
        Origin URL of the private Boat API reverse proxy (e.g.
        `custom.services.boatProxy` exposed via Tailscale Serve). The CLI uses this origin so no
        real Boat API key is stored on client hosts.
      '';
    };

    proxyTokenFile = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/.config/boat/proxy-token";
      description = ''
        Path to a mode-0600 file holding the client bearer token accepted by
        `proxyUrl` (never the upstream BOAT_API_KEY itself).
      '';
    };

    defaultSnapshot = lib.mkOption {
      type = lib.types.str;
      default = "dev-base";
      description = "Saved snapshot built by boat-rebuild-snapshot.";
    };

    enableShellIntegration = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Wrap `boat` in interactive bash/zsh sessions so `current` tracks the latest sandbox.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [
      boatWrapped
      boatWorktree
      boatRebuildSnapshot
    ];

    xdg.configFile."ascii/boat/config.json".text = builtins.toJSON {
      api_url = "https://boat.dev";
      channel = "prod";
    };

    programs = {
      bash.initExtra = lib.mkIf cfg.enableShellIntegration boatShellFunction;
      zsh.initContent = lib.mkIf cfg.enableShellIntegration (lib.mkAfter boatShellFunction);
    };
  };
}
