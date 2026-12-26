{ config, lib, ... }:
let
  # Enabled by default (overridable per host with `programs.mcp.servers.<name>.disabled = true`).
  enabledServers = {
    context7 = {
      type = "http";
      url = "https://mcp.context7.com/mcp";
      headers = { };
      description = "For fetching relevant documentation";
    };

    drawio = {
      command = "pnpm";
      args = [
        "dlx"
        "@drawio/mcp"
      ];
      description = "Draw.io diagram interactions";
    };

    boat-docs = {
      type = "http";
      url = "https://docs.boat.dev/mcp";
      description = "Boat.dev cloud sandbox documentation search";
    };
  };

  # Enable per host with programs.mcp.servers.<name>.disabled = false.
  disabledServers = {
    youtube-transcript = {
      command = "docker";
      args = [
        "run"
        "-i"
        "--rm"
        "mcp/youtube-transcript"
      ];
      description = "Fetch YouTube video transcripts";
    };

    cloudflare-docs = {
      type = "http";
      url = "https://docs.mcp.cloudflare.com/mcp";
      description = "Cloudflare documentation search";
    };

    excel = {
      command = "uvx";
      args = [
        "excel-mcp-server"
        "stdio"
      ];
      description = "Excel spreadsheet interactions";
    };

    playwright = {
      command = "docker";
      args = [
        "run"
        "-i"
        "--rm"
        "mcp/playwright"
      ];
      description = "Browser automation for web interactions";
    };

    persistent-memory = {
      command = "npx";
      args = [
        "-y"
        "@modelcontextprotocol/server-memory"
      ];
      env = {
        MEMORY_FILE_PATH = "${config.xdg.configHome}/mcp/memory.jsonl";
      };
      description = "Persistent memory across sessions";
    };

    sequential-thinking = {
      command = "npx";
      args = [
        "-y"
        "@modelcontextprotocol/server-sequential-thinking"
      ];
      description = "Chain-of-thought reasoning";
    };

    magic-ui-components = {
      command = "npx";
      args = [
        "-y"
        "@magicuidesign/mcp@latest"
      ];
      description = "React components";
    };

    token-optimizer = {
      command = "npx";
      args = [
        "-y"
        "token-optimizer-mcp"
      ];
      description = "Token optimization for 95%+ context reduction via content deduplication and compression in session";
    };

    rea = {
      command = "pnpm";
      args = [
        "dlx"
        "rea-agents@6.4.0"
        "mcp"
      ];
      description = "Reverse engineering of binaries, APK, Electron, .NET";
    };
  };
in
{
  options.custom.ai.disableExternalMcp = lib.mkEnableOption ''
    disabling external MCP servers for local agents, including project servers
    in Claude and existing manual Codex and Antigravity entries
  '';

  config.programs.mcp = {
    enable = true;
    servers =
      lib.mapAttrs (
        _: v: { disabled = lib.mkDefault config.custom.ai.disableExternalMcp; } // v
      ) enabledServers
      // lib.mapAttrs (_: v: { disabled = lib.mkDefault true; } // v) disabledServers;
  };
}
