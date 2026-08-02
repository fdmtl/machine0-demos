# m0_claude-tmux-autostart

Claude Code, auto-started in a tmux session on boot, resumed with `--continue`
on every (re)start. Folder `m0_claude-tmux-autostart` on disk maps to machine
`m0-claude-tmux-autostart` on machine0.

## Layout

- `flake.nix` — inherits everything (boot, SSH, docker, dev tools, MOTD
  plumbing, the `claude-code` and `machine0` CLI packages) from
  [machine0-nixos](https://github.com/fdmtl/machine0-nixos) `main`. Don't
  touch unless changing the base image.
- `nix/profile.nix` — the only file that matters. Defines the MOTD and the
  `claude-tmux` systemd service.

There's no `files/` payload — this machine has nothing to deploy beyond the
service definition itself.

## The workload

`systemd.services.claude-tmux` runs, as user `nix`:

```
tmux kill-session -t claude 2>/dev/null || true
tmux new-session -d -s claude 'claude --dangerously-skip-permissions --continue'
```

- `tmux attach -t claude` — this is the exact command, always. It's printed
  in the MOTD verbatim so it never needs to be looked up.
- `--dangerously-skip-permissions` — no tool-use approval prompts, ever. This
  machine is meant to run fully unattended, so there's nobody there to
  approve anything; this is the whole point, not an oversight, but it means
  Claude can read/edit/execute anything under `/home/nix` without asking.
  This flag has its own one-time "WARNING: Bypass Permissions mode"
  confirmation dialog — unlike the trust dialog below, accepting it *does*
  persist, as `skipDangerousModePermissionPrompt: true` in
  `~/.claude/settings.json` (verified live). The service pre-seeds that file
  before every launch so the dialog never blocks an unattended boot even
  from a wiped `~/.claude`.
- `--continue` resumes Claude's own conversation history for `/home/nix`
  (the service's `WorkingDirectory`) — this is independent of tmux, so
  killing/restarting the tmux session (e.g. via `systemctl restart
  claude-tmux`) still picks up where the conversation left off. On the very
  first boot, with no prior conversation, `--continue` just starts fresh.
- The service depends on `machine0-profile-inject.service` (`after` +
  `requires`) — that's what writes Claude's OAuth credentials to `/home/nix`
  before boot completes. If `claude-tmux` ever exits immediately after a
  provision, check `journalctl -u machine0-profile-inject` first, then
  confirm the `claude-code` integration is still connected on the profile
  the VM was created with (`machine0 profiles get default`).
- The `machine0` CLI itself is also installed inside the VM (via the flake
  pin above) and gets authenticated the same way, through the
  `machine0-cli` integration on the profile. If `machine0 whoami` inside
  the VM ever says "Not authenticated", the VM was likely created without
  `--profile default` (or an equivalent) — run `machine0 profiles deploy
  <machine> -y` from outside to push credentials onto the already-running
  VM (new shells/sessions pick them up; an already-running `claude-tmux`
  session does not until restarted).

## Rebuild loop

1. Edit `nix/profile.nix`.
2. `git add -A && git commit`
3. `machine0 provision m0-claude-tmux-autostart ".#claude-tmux-autostart"`

Nix only sees **committed** files — an uncommitted change silently doesn't
ship.

## Don't run `sudo nixos-rebuild switch` directly on the VM

`/etc/nixos` on the VM is the upstream machine0-nixos source, not this
project. A bare rebuild there reverts the machine to the stock profile.
Always provision from this repo via `machine0 provision`.

## Runtime state

Claude's conversation history lives under `/home/nix/.claude` on the VM's
disk — outside nix and outside this repo. It survives re-provisions but is
destroyed by `machine0 rm m0-claude-tmux-autostart`.

## The snapshot image

`m0-claude-tmux-autostart` is a clonable image taken after verification:

- Clone it: `machine0 new <new-name> --image m0-claude-tmux-autostart --size large`
- Refresh it after config changes: `machine0 images save m0-claude-tmux-autostart m0-claude-tmux-autostart`

Clones boot from the image as-is — they are **not** re-provisioned from this
repo, and the image drifts stale relative to this repo until refreshed. A
clone also starts with whatever conversation state (if any) was baked into
the image at snapshot time.

## Daily commands

- `machine0 ssh m0-claude-tmux-autostart`
- `machine0 stop m0-claude-tmux-autostart` / `machine0 start m0-claude-tmux-autostart`
- `machine0 rm m0-claude-tmux-autostart` (destroys the VM and its data)
