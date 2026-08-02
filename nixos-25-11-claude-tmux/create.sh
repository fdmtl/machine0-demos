#!/usr/bin/env bash
# Boot + provision this machine (one-time). To re-apply config changes to
# the running machine: commit, then `machine0 provision m0-claude-tmux-autostart ".#claude-tmux-autostart"`.
set -euo pipefail
cd "$(dirname "$0")"

NAME="m0-claude-tmux-autostart"
PROFILE="claude-tmux-autostart"

# Nix builds from the git tree: uncommitted files would be silently
# missing from the machine.
if [ -n "$(git status --porcelain)" ]; then
  echo "error: uncommitted changes — commit first (nix only sees committed files)" >&2
  exit 1
fi

# --profile default injects the claude-code OAuth credentials (connected
# on this machine0 profile) into the VM before boot — without it, claude
# launches unauthenticated and the tmux session dies immediately.
#
# Fails hard if the name is taken — never silently provision a
# pre-existing machine that happens to share the name.
machine0 new "$NAME" --image nixos-25-11-loaded --size large --profile default

machine0 provision "$NAME" ".#$PROFILE"

echo
echo "machine:  $NAME"
echo "folder:   $(pwd)"
echo "ssh:      machine0 ssh $NAME"
