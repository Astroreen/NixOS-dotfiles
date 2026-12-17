# Payload shared by opencode, claude-code, Antigravity and Codex: the global
# prompt plus the agents, commands and skills those CLIs get. The custom.ai.*
# options are not per-CLI, so this lives in one file imported by each CLI
# profile (the module system deduplicates the import). Items limited to one CLI
# use `<kind>.definitions.<name>.targets`.
_: {
  custom.ai = {
    # Global prompt (AGENTS.md for opencode, CLAUDE.md for claude-code,
    # ~/.gemini/GEMINI.md for Antigravity, ~/.codex/AGENTS.md for Codex). The
    # module appends the caveman always-on snippet when it is enabled.
    prompt = ./CustomPrompt.md;

    # Bundled payload (home/modules/terminal/ai/<kind>/<name>.md, metadata in
    # <kind>/definitions.nix). The modules render a header per CLI and wire
    # both programs from these lists. Per-item tweaks go in
    # `<kind>.definitions.<name>` (e.g. `agent.definitions.atlas.temperature`).
    agent.local.include = [
      # "atlas"
      # "explore"
      # "hephaestus"
      # "librarian"
      # "metis"
      # "momus"
      # "multimodal-looker"
      # "oracle"
      # "prometheus"
      # "scribe"
      # "sisyphus"
      # "sisyphus-junior"
    ];

    command.local.include = [
      # "goal"
      # "handoff"
      # "hyperplan"
      # "refactor"
      # "remove-ai-slops"
      # "start-work"
    ];

    skill = {
      # Bundled local skills (home/modules/terminal/ai/skills/<name>) to deploy.
      local.include = [
        # Disabled as unused in T3 Code (2026-11-09..23): annotations, catch-up,
        # design-taste-frontend, tips, spike, simplify-diff, review-loop.
        # "annotations"
        # "catch-up"
        "changes-page"
        # "orchestrate"
        "timesheet"
        # "tips"
        # "commit-message"
        # "design-taste-frontend"
        # "docx"
        # "spike"

        # review before the PR, for every CLI (built-in /code-review,
        # /simplify, /security-review are Claude-only)
        # "self-review"
        # "simplify-diff"
        # "security-check"
        # "review-loop"
        # "subagent-driven-development"
        # "systematic-debugging"
        # "test-driven-development"

        # user-invoked: its SKILL.md sets disable-model-invocation, so the model
        # never auto-loads it (pick it via /skills or @unslop); from
        # github:cursor/plugins pstack/skills/unslop
        # "unslop"
        # "verify-before-done"

        # tstack PR/review workflow skills (from github:t3dotgg/tstack, adapted for T3 Code)
        "babysit-pr"
        "council"
        "file-pr"
        "full-send"
        "prep-pr"
        "leaving-pr-comments"
        "modernize"
        "sol-loop"
        "takeover"

        # boat.dev ephemeral cloud sandbox orchestration via t3boat MCP
        "orchestrate-boat-sandboxes"
      ];

      # Caveman — off (2026-11-12): nothing below is deployed while
      # `enable = false`; the list is kept for turning it back on. include
      # trims the upstream set: keep core + local tools + native workflow
      # guards; drop the Caveman Cloud suite (setup, discover,
      # evidence-review, manage, optimize, learn) — no gateway in use.
      caveman = {
        enable = false;
        alwaysOn = false;
        include = [
          # core + local skills
          "caveman"
          "caveman-commit"
          "caveman-review"
          "caveman-compress"
          "caveman-help"
          "caveman-stats"
          "caveman-explore"
          "cavecrew"
          # native workflow guards (classified, auto-applied by task type)
          "native"
          "investigate-first"
          "lean-build"
          "migration"
          "safe-refactor"
          "surgical-patch"
          "verify-and-stop"
          # infra referenced by the skills above
          "compile.mjs"
          "verbs-gate.mjs"
          "engine-mcp-tools.json"
          "registry.json"
        ];
      };

      # Matt Pocock skills — fetched from the mattpocock-skills flake input.
      # To adopt a new upstream skill: `nix flake update mattpocock-skills`,
      # then add its name here.
      matt-pocock = {
        enable = true;
        include = [
          # engineering
          # "tdd"
          # "diagnosing-bugs"
          # "code-review"
          # "pr"
          # "retro"
          # "codebase-design"
          # productivity
          "grilling"
          "grill-me"
          # Disabled as unused in T3 Code (2026-11-09..23): handoff.
          # "handoff"
          # "writing-for-agents"
          # "wait-what"
        ];
      };
    };
  };
}
