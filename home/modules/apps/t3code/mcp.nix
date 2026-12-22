# Sync Home Manager `programs.mcp.servers` into T3 Code's `settings.json`
# (`mcpServers`).
#
# T3 Code injects servers from `settings.json` (`mcpServers`) into every
# provider session alongside its built-in `t3-code` server, and lets users
# override each server's `enabled` state per project or per thread in the UI.
# Using a manifest file (`.nix-managed-mcp`) keeps Nix-managed servers synced
# while preserving manually/UI-added servers (including those backed by
# `~/.t3/userdata/secrets/` or OAuth).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.custom.t3code;

  settingsFile = "${cfg.stateDir}/settings.json";
  manifestFile = "${cfg.stateDir}/.nix-managed-mcp";

  mcpActive = cfg.enableMcpIntegration && (config.programs.mcp.enable or false);
  rawServers = if mcpActive then (config.programs.mcp.servers or { }) else { };

  # Matches T3 Code's `McpServerName` contract (`packages/contracts/src/agentTools.ts`):
  # an invalid entry in settings.json causes the server to reject the entire
  # file and fall back to defaults, so validate every server at eval time.
  reservedNames = [
    "t3-code"
    "t3-code-direct"
  ];
  isValidName =
    name:
    builtins.match "^[a-z][a-z0-9_-]*$" name != null
    && builtins.stringLength name <= 48
    && !(builtins.elem name reservedNames);
  isTrimmedNonEmpty = s: lib.isString s && s != "" && lib.trim s == s;

  declaredSettings =
    if cfg.settingsFile != null then
      builtins.fromJSON (builtins.readFile cfg.settingsFile)
    else
      cfg.settings;

  toVariables =
    attrs:
    lib.mapAttrsToList (varName: value: {
      name = varName;
      value = toString value;
      sensitive = false;
    }) attrs;

  toT3McpServer =
    name: rawServer:
    let
      resolvedEnabled = lib.hm.mcp.resolveEnabled rawServer;
      enabled = if resolvedEnabled == null then true else resolvedEnabled;
      # Wrap `env.<KEY>.file` references in a startup script so secrets are
      # read at launch instead of serialized into settings.json.
      s = lib.hm.mcp.wrapEnvFilesCommand {
        inherit pkgs name;
      } rawServer;
    in
    if (s.url or null) != null then
      {
        inherit enabled;
        transport = {
          type = "http";
          inherit (s) url;
          headers = toVariables (s.headers or { });
        };
      }
    else
      {
        inherit enabled;
        transport = {
          type = "stdio";
          inherit (s) command;
          args = s.args or [ ];
          env = toVariables (s.env or { });
        };
      };

  t3McpPayload = pkgs.writeText "t3code-mcp-servers.json" (
    builtins.toJSON (lib.mapAttrs toT3McpServer rawServers)
  );
in
{
  options.custom.t3code = {
    enableMcpIntegration = lib.mkEnableOption ''
      syncing Home Manager `programs.mcp.servers` into T3 Code's
      `settings.json` (`mcpServers`). Enabled servers land with
      `enabled = true` and disabled servers with `enabled = false` so they
      remain toggleable per project or thread in T3 Code's UI. Manually/UI-added
      servers (including entries backed by secrets or OAuth) are preserved
    '';
  };

  config = lib.mkIf cfg.enable {
    assertions = lib.optionals cfg.enableMcpIntegration (
      [
        {
          assertion = !(declaredSettings ? mcpServers);
          message = "custom.t3code: do not define `mcpServers` in `settings`/`settingsFile` when `enableMcpIntegration` is enabled.";
        }
      ]
      ++ lib.concatLists (
        lib.mapAttrsToList (name: server: [
          {
            assertion = isValidName name;
            message = ''
              custom.t3code.enableMcpIntegration: MCP server "${name}" is not a valid T3 Code server name (must match ^[a-z][a-z0-9_-]*$, <= 48 chars, and not be "t3-code" or "t3-code-direct").
            '';
          }
          {
            assertion = (server.type or null) != "sse";
            message = ''
              custom.t3code.enableMcpIntegration: MCP server "${name}" uses unsupported transport type "sse" (T3 Code only supports "stdio" and "http").
            '';
          }
          {
            assertion =
              ((server.command or null) != null && isTrimmedNonEmpty server.command)
              || ((server.url or null) != null && isTrimmedNonEmpty server.url);
            message = ''
              custom.t3code.enableMcpIntegration: MCP server "${name}" must set a non-empty trimmed `command` or `url`.
            '';
          }
          {
            assertion = lib.all isTrimmedNonEmpty (
              builtins.attrNames (server.env or { }) ++ builtins.attrNames (server.headers or { })
            );
            message = ''
              custom.t3code.enableMcpIntegration: MCP server "${name}" has an empty or untrimmed `env`/`headers` key.
            '';
          }
        ]) rawServers
      )
    );

    # Always run when T3 Code is enabled (with an empty payload when
    # `enableMcpIntegration` is off) so toggling the option off cleanly drops
    # previously Nix-managed entries from settings.json without touching manual
    # entries or creating files when the feature was never enabled.
    home.activation.t3codeMcpServers = lib.hm.dag.entryAfter [ "writeBoundary" "t3code" ] ''
      run ${lib.getExe pkgs.python3} ${./sync-mcp-json.py} \
        ${lib.escapeShellArg settingsFile} \
        ${lib.escapeShellArg manifestFile} \
        ${t3McpPayload}
    '';
  };
}
