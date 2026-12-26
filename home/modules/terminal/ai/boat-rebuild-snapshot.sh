#!/usr/bin/env bash
# Always start from stock. Updating an older dev-base would retain agent state.
set -euo pipefail

name=${BOAT_DEFAULT_SNAPSHOT:-dev-base}
machine=default
while (( $# )); do
  case "$1" in
    --type) machine=${2:?missing machine type}; shift 2 ;;
    -h|--help) echo "Usage: boat-rebuild-snapshot [--type TYPE] [SNAPSHOT_NAME]"; exit 0 ;;
    -*) echo "Unknown option: $1" >&2; exit 2 ;;
    *) name=$1; shift ;;
  esac
done

sid=""
# shellcheck disable=SC2329 # EXIT trap
cleanup() {
  if [[ -n "$sid" ]]; then
    boat delete "$sid" --yes >/dev/null || echo "Builder cleanup failed: $sid" >&2
  fi
}
trap cleanup EXIT
# boat new streams multiple JSON objects, including the ID before readiness.
rc=0
result=$(boat new --no-env --ttl 1800 --type "$machine" --name "rebuild-$name" --json) || rc=$?
sid=$(jq -ers '[.[] | .sandbox.id // .id // empty] | last | select(type == "string" and length > 0)' <<<"$result")
if (( rc )); then exit "$rc"; fi
echo "Provisioning $sid from the stock image"
boat ssh "$sid" 'bash -se' <<'PROVISION'
set -euo pipefail
# Boat supplies Git, Node, pnpm and Python. Caspian also needs a JDK 21 compiler.
if ! javac -version 2>&1 | grep -q '^javac 21\.'; then
  sudo -n apt-get update -qq
  sudo -n env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends openjdk-21-jdk-headless
  sudo -n apt-get clean
fi
javac -version | grep '^javac 21\.'
java -version 2>&1 | grep 'version "21\.'
jdk=$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")
sudo -n sed -i '/^JAVA_HOME=/d' /etc/environment
printf 'JAVA_HOME=%s\n' "$jdk" | sudo -n tee -a /etc/environment >/dev/null

# Boat can re-add its own CLI shims when restoring a VM. Remove stock CLIs here. Keep Boat's own control plane,
# SSH, desktop utilities and the pnpm installation alongside the Node CLIs.
sudo -n rm -rf /usr/local/lib/node_modules/{@openai/codex,@anthropic-ai/claude-code,@earendil-works/pi-coding-agent} \
  /usr/local/lib/ascii-npm/{claude,codex,pi} /opt/{kimi-code,prime-agent}
sudo -n rm -f /usr/local/bin/{claude,codex,agy,opencode,pi,kimi,prime-agent,vibe,vibe-acp} \
  /usr/local/lib/ascii-harnesses/bin/{agy,opencode,pi,kimi,prime-agent,vibe,vibe-acp}
rm -rf ~/.claude ~/.claude.json ~/.codex ~/.config/opencode ~/.pi ~/.prime ~/.kimi-code ~/.vibe ~/.ascii/claude
for tool in git node pnpm python3; do command -v "$tool"; done
for tool in t3 tailscale tailscaled agy claude codex opencode graphify-mcp codebase-memory-mcp; do
  if command -v "$tool"; then echo "Unexpected tool: $tool" >&2; exit 1; fi
done
test ! -e ~/.config/tailscale/authkey
test ! -e ~/.t3
PROVISION

echo "Saving $name"
boat snapshot "$sid" "$name" --exact --json >/dev/null
for _ in {1..100}; do
  status=$(boat snapshots --json | jq -r --arg name "$name" '.named[] | select(.name == $name) | .status')
  case "$status" in
    ready) echo "Snapshot $name is ready"; exit 0 ;;
    error|failed) echo "Failed to save $name" >&2; exit 1 ;;
  esac
  sleep 3
done
echo "Timed out waiting for $name" >&2
exit 1
