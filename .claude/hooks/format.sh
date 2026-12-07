#!/usr/bin/env bash
set -euo pipefail

file=$(jq -r '.tool_input.file_path // empty')

case "$file" in
  *.ex|*.exs|*.heex)
    cd "$CLAUDE_PROJECT_DIR"
    mix format "$file"
    ;;
esac
