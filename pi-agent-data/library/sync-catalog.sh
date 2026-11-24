#!/usr/bin/env bash
# Sync and refresh upstream agent and skill repositories locally
set -euo pipefail

CATALOG_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/catalog/upstream"
mkdir -p "$CATALOG_DIR"

echo "=== Syncing Upstream Repositories ==="

sync_repo() {
  local url="$1"
  local dest="$2"
  if [ -d "$dest/.git" ]; then
    echo "Updating $(basename "$dest")..."
    git -C "$dest" pull --ff-only || true
  else
    echo "Cloning $(basename "$dest")..."
    git clone --depth 1 "$url" "$dest"
  fi
}

sync_repo "https://github.com/wshobson/agents.git" "$CATALOG_DIR/wshobson-agents"
sync_repo "https://github.com/alirezarezvani/claude-skills.git" "$CATALOG_DIR/claude-skills"
sync_repo "https://github.com/rshah515/claude-code-subagents.git" "$CATALOG_DIR/rshah515-subagents"

echo "=== Catalog sync complete ==="
echo "Total Upstream Agents: $(find "$CATALOG_DIR" -name "*.md" | grep -E "/agents/|subagents" | wc -l)"
echo "Total Upstream Skills: $(find "$CATALOG_DIR" -name "SKILL.md" | wc -l)"
