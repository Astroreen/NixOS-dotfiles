# Google Antigravity CLI (`agy`): a T3 Code agent (provider in
# home/astroreen/profiles/apps/t3code/settings.json) and a standalone TUI agent.
# Every host gets it, next to opencode and claude-code in
# home/astroreen/common/base/default.nix.
#
# Global prompt, skills, slash commands and custom agents come from the shared
# payload (home/astroreen/profiles/terminal/ai/payload.nix):
#   * prompt   -> ~/.gemini/GEMINI.md (store symlink; `agy` follows symlinks
#                 for global rules, both standalone and under T3 Code)
#   * skills   -> ~/.gemini/config/skills/<name>/SKILL.md (T3 Code also reads
#                 this directory directly in discoverAntigravitySkills and
#                 symlinks it into its private GEMINI_HOME)
#   * commands -> ~/.gemini/config/skills/<name>/SKILL.md (Antigravity has no
#                 file-based commands; its own importer turns them into skills)
#   * agents   -> ~/.gemini/config/agents/<name>.md
# `agy` writes new skills and agents there itself, so these are real files
# tracked in .nix-managed-<kind>, not store symlinks.
#
# Pairing with T3 Code (Settings -> Providers -> Antigravity; binary path `agy`,
# sign-in method "Google account"):
#   * Click Sign in in T3 Code's provider settings. T3 runs `agy acp --login`
#     inside its own isolated profile directory and prints the Google sign-in
#     link in the UI; on a headless/remote host, approve it in any browser and
#     paste the authorization code (or full callback URL) back into T3's code
#     field. Credentials land in
#     `<state>/providers/antigravity/<sha256(instanceId)>/antigravity-acp/antigravity-oauth-token`.
#     (Standalone `agy acp --login` in a shell writes to `~/.gemini/antigravity-cli`
#     for the TUI only and does not authenticate T3's provider profile.)
#   * Alternative without OAuth: sign-in method "Gemini API key" with a Gemini
#     (or Vertex AI express) key, which the provider passes as GEMINI_API_KEY
#     (no subscription quota reporting).
#
# Usage limits: T3 Code (>= 0.1.15-nightly.20261202) reads Antigravity quotas
# via `agy usage --json` (requires `agy` >= 1.5.22 and `usageAccess: "allowed"`
# on the provider instance) from that profile's `antigravity-oauth-token`.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Default model for `agy` and T3 Code's Antigravity provider. agy matches the
  # model by its label (`agy models`, right column), not by the slug.
  model = "Gemini 4 Neon (High)";

  # `nixpkgs.overlays` (overlays/default.nix -> overlays/antigravity-cli.nix)
  # only reaches the NixOS side; Home Manager's pkgs here are instantiated
  # without overlays, so the same bump is applied to this instance directly.
  # T3 Code >= 0.1.10 needs `agy` 1.5.0+ for `agy acp`; the pinned nixpkgs
  # release is 1.4.8.
  agy = (import ../../../../../../overlays/antigravity-cli.nix pkgs).antigravity-cli;

  t3StateDir = config.custom.t3code.stateDir or "${config.home.homeDirectory}/.t3/userdata";
  t3CodeOwnsMcp =
    (config.custom.t3code.enable or false) && (config.custom.t3code.enableMcpIntegration or false);

  # Explicit T3 Code Antigravity provider instance IDs that receive MCP servers
  # when T3 Code's own `enableMcpIntegration` is off. T3 computes each profile
  # directory as sha256(instanceId) and skips injecting any server already
  # listed in that profile's mcp_config.json; when `enableMcpIntegration` is on,
  # T3 Code injects servers from `settings.json` directly (so per-project and
  # per-thread toggles work) and we clean up our previously Nix-managed entries
  # from these T3 profile dirs while leaving standalone `~/.gemini/config` alone.
  t3AntigravityInstances = [ "antigravity" ];
  t3AntigravityConfigDirs = map (
    id: "${t3StateDir}/providers/antigravity/${builtins.hashString "sha256" id}/config"
  ) t3AntigravityInstances;

  emptyMcpPayload = pkgs.writeText "antigravity-mcp-servers-empty.json" "{}";

  enabledMcpServers = lib.filterAttrs (_: s: !(s.disabled or false) && (s.enabled or null) != false) (
    config.programs.mcp.servers or { }
  );

  # Antigravity stores MCP servers in <GEMINI_HOME>/config/mcp_config.json and
  # uses `serverUrl` (not `url`) for HTTP servers. Wrap `env.<KEY>.file` refs
  # with HM's helper so secrets are read at launch instead of serialized as objects.
  agyMcpPayload = pkgs.writeText "antigravity-mcp-servers.json" (
    builtins.toJSON (
      lib.mapAttrs (
        name: rawServer:
        let
          s = lib.hm.mcp.wrapEnvFilesCommand {
            inherit pkgs name;
          } rawServer;
        in
        if (s.url or null) != null then
          {
            disabled = false;
            serverUrl = s.url;
          }
          // lib.optionalAttrs ((s.headers or { }) != { }) {
            inherit (s) headers;
          }
        else
          {
            disabled = false;
            inherit (s) command;
          }
          // lib.optionalAttrs ((s.args or [ ]) != [ ]) {
            inherit (s) args;
          }
          // lib.optionalAttrs ((s.env or { }) != { }) {
            inherit (s) env;
          }
      ) enabledMcpServers
    )
  );

  python = lib.getExe pkgs.python3;
in
{
  imports = [
    ../../../../../modules/terminal/ai # prompt/agents/commands/skills payload + custom.ai.* options
    ../payload.nix # shared with opencode, claude-code and Antigravity
  ];

  home.packages = [ agy ];

  home.activation = {
    # agy writes its own settings.json, so only the `model` key is merged in.
    antigravityDefaultModel = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      cfg="$HOME/.gemini/antigravity-cli/settings.json"
      mkdir -p "$(dirname "$cfg")"
      [ -s "$cfg" ] || echo '{}' > "$cfg"
      ${lib.getExe pkgs.jq} --arg m ${lib.escapeShellArg model} '.model = $m' "$cfg" > "$cfg.tmp"
      mv "$cfg.tmp" "$cfg"
    '';

    # Sync enabled `programs.mcp.servers` into standalone ~/.gemini/config, and
    # into T3 Code's Antigravity provider profile(s) only when T3 Code's own
    # `enableMcpIntegration` is off (when it is on, remove any previously
    # Nix-managed entries from T3's profile so T3 owns them via settings.json).
    antigravityMcpServers = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      (
        umask 077
        ${python} ${./sync-mcp-json.py} "$HOME/.gemini/config" ${agyMcpPayload} ${lib.optionalString config.custom.ai.disableExternalMcp "--disable-all"}
        ${lib.concatMapStringsSep "\n        " (
          dir:
          if t3CodeOwnsMcp then
            "if [ -s ${lib.escapeShellArg "${dir}/.nix-managed-mcp"} ]; then ${python} ${./sync-mcp-json.py} ${lib.escapeShellArg dir} ${emptyMcpPayload}; fi"
          else
            "${python} ${./sync-mcp-json.py} ${lib.escapeShellArg dir} ${agyMcpPayload}"
        ) t3AntigravityConfigDirs}
      )
    '';
  };
}
