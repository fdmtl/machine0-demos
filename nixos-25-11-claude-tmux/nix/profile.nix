# Machine-specific configuration. Everything else is inherited from
# github:fdmtl/machine0-nixos (loaded profile: docker, dev tools, agents).
{
  pkgs,
  lib,
  machine0Lib,
  ...
}:
{
  # ── Shown on SSH login: what this machine is, in a few lines ──
  machine0.motd.text = lib.mkOverride 10 (
    machine0Lib.mkMotd {
      title = "[ m0 ] NixOS 25.11 · claude-tmux-autostart";
      body = [
        "Claude Code auto-starts in a tmux session:"
        ""
        "$ tmux attach -t claude"
      ];
    }
  );

  # Nightly auto-upgrade pulls the PUBLIC machine0-nixos repo and would
  # revert this private profile. Rebuild with `machine0 provision` instead.
  system.autoUpgrade.enable = lib.mkForce false;

  # The MOTD box already says everything worth saying on login; sshd's own
  # "Last login: ..." line underneath it is just noise.
  services.openssh.settings.PrintLastLog = false;

  # ── Workload ──
  # claude-code's OAuth credentials are written to /home/nix by
  # machine0-profile-inject (from the `claude-code` integration on the
  # machine0 profile this VM was created with) before this unit starts.
  # Without the after/requires below, claude would launch unauthenticated
  # and exit immediately.
  systemd.services.claude-tmux = {
    description = "Claude Code in a tmux session, resumed with --continue";
    wantedBy = [ "multi-user.target" ];
    after = [
      "network-online.target"
      "machine0-profile-inject.service"
    ];
    wants = [ "network-online.target" ];
    requires = [ "machine0-profile-inject.service" ];
    environment.HOME = "/home/nix";
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      User = "nix";
      Group = "users";
      WorkingDirectory = "/home/nix";
    };
    # tmux daemonizes itself (-d), so this oneshot script returns
    # immediately while the session keeps running; RemainAfterExit is what
    # keeps the systemd unit itself reporting "active".
    #
    # `claude --continue` errors out ("No conversation found to continue")
    # and exits instead of falling back to a fresh session when /home/nix
    # has no prior conversation (e.g. the very first boot) — which would
    # otherwise kill the only pane and take the whole tmux session down
    # with it. Fall back to a plain `claude` in that case.
    #
    # Claude's one-time "do you trust this folder" dialog accepts input but
    # never actually persists hasTrustDialogAccepted=true to ~/.claude.json
    # (verified live) — left alone, it reappears on every single boot with
    # nobody there to press Enter, permanently blocking startup. Force it
    # true directly in the config before every launch instead.
    #
    # --dangerously-skip-permissions has its own one-time confirmation (the
    # "WARNING: Bypass Permissions mode" dialog) — unlike the trust dialog,
    # accepting it *does* persist, as skipDangerousModePermissionPrompt in
    # ~/.claude/settings.json (verified live). Pre-seed it so a fresh image
    # or a wiped ~/.claude never has to accept it interactively either.
    script = ''
      CLAUDE_JSON="/home/nix/.claude.json"
      if [ -f "$CLAUDE_JSON" ]; then
        ${pkgs.jq}/bin/jq '.projects["/home/nix"].hasTrustDialogAccepted = true' "$CLAUDE_JSON" > "$CLAUDE_JSON.tmp" \
          && mv "$CLAUDE_JSON.tmp" "$CLAUDE_JSON"
      else
        printf '%s' '{"projects":{"/home/nix":{"hasTrustDialogAccepted":true}}}' > "$CLAUDE_JSON"
      fi

      CLAUDE_SETTINGS="/home/nix/.claude/settings.json"
      mkdir -p "$(dirname "$CLAUDE_SETTINGS")"
      if [ -f "$CLAUDE_SETTINGS" ]; then
        ${pkgs.jq}/bin/jq '.skipDangerousModePermissionPrompt = true' "$CLAUDE_SETTINGS" > "$CLAUDE_SETTINGS.tmp" \
          && mv "$CLAUDE_SETTINGS.tmp" "$CLAUDE_SETTINGS"
      else
        printf '%s' '{"skipDangerousModePermissionPrompt":true}' > "$CLAUDE_SETTINGS"
      fi

      ${pkgs.tmux}/bin/tmux kill-session -t claude 2>/dev/null || true
      ${pkgs.tmux}/bin/tmux new-session -d -s claude '${pkgs.claude-code}/bin/claude --dangerously-skip-permissions --continue || exec ${pkgs.claude-code}/bin/claude --dangerously-skip-permissions'
    '';
  };
}
