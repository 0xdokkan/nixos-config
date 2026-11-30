{
  description = "Dokkan's NixOS system — the rice as source code";

  # Applies from the very first rebuild (once the flake's config is accepted).
  # The same cache is configured in the system in hosts/common.nix.
  nixConfig = {
    extra-substituters = [ "https://cache.numtide.com" ];
    extra-trusted-public-keys = [
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    ];
  };

  # ── The inputs: few, and each one justified. Resist input creep! ──
  #   nixpkgs + home-manager: the base.
  #   helium-flake: Helium is not in nixpkgs (upstream only publishes a
  #                 .deb), this flake extracts and patches it. On purpose. :3
  #   llm-agents: latest releases of the AI CLIs and apps, which can be
  #               updated on their own.
  #   nix-index-database: prebuilt index for commands that are not found.
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      # single source of truth: home-manager uses OUR nixpkgs
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    helium-flake = {
      url = "github:oxcl/nix-flake-helium-browser";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # No follows: this keeps the nixpkgs tested by Numtide and the cache
    # hits, even when you update only this input without updating the system.
    llm-agents.url = "github:numtide/llm-agents.nix";
  };

  outputs = { self, nixpkgs, home-manager, nix-index-database, helium-flake, llm-agents, ... }:
    let
      system = "x86_64-linux";
      # mango with the carousel overview (patches/mango-overview-carousel.patch).
      # The same overlay applies to the systems (nixpkgs.overlays, and so
      # to home-manager too, with useGlobalPkgs) and to checks and preview.
      mangoOverlay = final: prev: {
        mango = prev.mango.overrideAttrs (old: {
          patches = (old.patches or [ ]) ++ [ ./patches/mango-overview-carousel.patch ];
        });
      };
      pkgs = nixpkgs.legacyPackages.${system}.extend mangoOverlay;
      # the templates' devshells are functions { pkgs } → mkShell:
      # we expose the very same shells here too, for "scratch" use
      shell = name: import ./templates/${name}/shell.nix { inherit pkgs; };

      # A host = hosts/<name>/configuration.nix (+ ../common.nix inside it)
      # with the SAME dokkan home attached.
      mkHost = name: nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          ./hosts/${name}/configuration.nix
          { nixpkgs.overlays = [ mangoOverlay ]; }

          # home-manager as a NixOS module: system and home are built
          # and switched TOGETHER, atomically, in a single command
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = {
              aiPackages = llm-agents.packages.${system};
            };
            home-manager.users.dokkan = import ./home;
            # external HM modules, available to every file in home/
            home-manager.sharedModules = [
              helium-flake.homeModules.default   # programs.helium.*
              nix-index-database.homeModules.default # nix-locate + prebuilt DB
            ];
            # if a rebuild finds pre-existing dotfiles it does not manage,
            # instead of failing it saves them with this suffix:
            home-manager.backupFileExtension = "hm-backup";
            # ...and if the backup already exists (e.g. mimeapps.list
            # rewritten twice by "set as default") it overwrites it instead
            # of making the home activation fail.
            home-manager.overwriteBackup = true;
          }
        ];
      };
    in
    {
      # ── The systems: `sudo nixos-rebuild switch --flake .#<name>` ──
      nixosConfigurations = {
        armoredcoreVIP = mkHost "armoredcoreVIP";   # ThinkPad T470s, Intel
        armoredcoreVIF = mkHost "armoredcoreVIF";   # the desktop: RTX 2070 nvidia
      };

      # ── `nix flake check`: the checks live in tests/default.nix ──
      checks.${system} = import ./tests {
        inherit self pkgs system nix-index-database;
      };

      # ── Desktop preview in a VM: `nix build .#desktop-preview` ──
      # The real mango with the laptop's configs; screenshots in result/.
      # Not a check: it takes minutes and nixup runs the checks at every
      # update.
      packages.${system} = {
        desktop-preview = import ./tests/desktop-preview.nix {
          inherit pkgs;
          home = self.nixosConfigurations.armoredcoreVIP.config.home-manager.users.dokkan;
          wallpaper = ./dotfiles/sddm/bg.png;
        };
        # Uses the same allowUnfree policy as the system (the Snes9x core).
        retro-suite = import ./home/retro-suite-package.nix {
          pkgs = self.nixosConfigurations.armoredcoreVIP.pkgs;
        };
      };

      # ── "Scratch" devshells: `nix develop ~/nixos-config#<name>` from anywhere ──
      devShells.${system} = {
        # The same shells as the templates (templates/<name>/shell.nix):
        # for trying out a couple of lines without creating a project.
        c      = shell "c";
        rust   = shell "rust";
        zig    = shell "zig";
        python = shell "python";
        odin   = shell "odin";
        go     = shell "go";

        # CTF arsenal 🚩 (gef is already loaded by ~/.gdbinit, see home/dev.nix)
        ctf = pkgs.mkShell {
          packages = with pkgs; [
            # pwn
            gdb
            gef
            pwninit          # patchelf + libc + exploit template in one go
            patchelf
            ropgadget
            one_gadget
            (python3.withPackages (ps: with ps; [
              pwntools
              pycryptodome
              ipython
            ]))
            # reversing / forensics
            radare2
            binwalk
            file
            hexyl
            strace
            ltrace
            # network (the wireshark GUI is system-wide, in programs.wireshark)
            termshark
            wireshark-cli    # tshark
            netcat-openbsd
            socat
            nmap
            # ghidra   # ~1 GB: uncomment when you really need it
          ];
        };
      };

      # ── Project templates: every repo has ITS OWN flake + devshell ──
      # In the new project's folder:
      #     nix flake init -t ~/nixos-config#c && direnv allow
      # (or #rust, #zig, #python, #odin, #go). Then you edit the copy of
      # templates/<name>/shell.nix in the project to add libraries. The
      # toolchains never touch the system.
      templates = {
        c = {
          path = ./templates/c;
          description = "C devshell: gcc/meson/ninja/cmake/clangd/gdb + raylib and bullet";
        };
        rust = {
          path = ./templates/rust;
          description = "Rust devshell: cargo/rustc/rust-analyzer/clippy (stable from nixpkgs)";
        };
        zig = {
          path = ./templates/zig;
          description = "Zig devshell: zig + zls";
        };
        python = {
          path = ./templates/python;
          description = "Python devshell: interpreter with libraries from nixpkgs, pyright, ruff, uv";
        };
        odin = {
          path = ./templates/odin;
          description = "Odin devshell: odin/ols/gdb + raylib for vendor:raylib";
        };
        go = {
          path = ./templates/go;
          description = "Go devshell: go/gopls/goimports/gofumpt/golangci-lint/delve";
        };
      };
    };
}
