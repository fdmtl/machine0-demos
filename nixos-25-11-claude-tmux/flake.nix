{
  description = "Claude Code, auto-started in a tmux session on boot";
  inputs.machine0.url = "github:fdmtl/machine0-nixos";

  outputs =
    { machine0, ... }:
    {
      nixosConfigurations.claude-tmux-autostart = machine0.lib.mkSystem [
        machine0.nixosModules.loaded
        { _module.args.machine0Lib = machine0.lib; }

        ./nix/profile.nix
      ];
    };
}
