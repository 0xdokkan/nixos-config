{
  description = "Sistema NixOS di Dokkan — il rice come sorgente";

  # Vale già al primo rebuild (previa accettazione della config del flake).
  # La stessa cache è configurata nel sistema in hosts/common.nix.
  nixConfig = {
    extra-substituters = [ "https://cache.numtide.com" ];
    extra-trusted-public-keys = [
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
    ];
  };

  # ── Gli input: pochi e giustificati. Resisti all'input creep! ──
  #   nixpkgs + home-manager: la base.
  #   helium-flake: Helium non è in nixpkgs (upstream pubblica solo .deb),
  #                 questo flake lo estrae e lo patcha. Voluto. :3
  #   llm-agents: ultime release delle CLI e app AI, aggiornabili da sole.
  #   nix-index-database: indice precompilato per i comandi non trovati.
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      # single source of truth: home-manager usa il NOSTRO nixpkgs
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

    # Niente follows: conserva il nixpkgs testato da Numtide e i cache hit,
    # anche quando aggiorni solo questo input senza aggiornare il sistema.
    llm-agents.url = "github:numtide/llm-agents.nix";
  };

  outputs = { self, nixpkgs, home-manager, nix-index-database, helium-flake, llm-agents, ... }:
    let
      system = "x86_64-linux";
      # mango con l'overview a carosello (patches/mango-overview-carousel.patch).
      # Lo stesso overlay vale per i sistemi (nixpkgs.overlays, e quindi
      # anche per home-manager con useGlobalPkgs) e per check e anteprima.
      mangoOverlay = final: prev: {
        mango = prev.mango.overrideAttrs (old: {
          patches = (old.patches or [ ]) ++ [ ./patches/mango-overview-carousel.patch ];
        });
      };
      pkgs = nixpkgs.legacyPackages.${system}.extend mangoOverlay;
      # le devshell dei template sono funzioni { pkgs } → mkShell:
      # le stesse identiche shell le esponiamo anche qui per uso "scratch"
      shell = name: import ./templates/${name}/shell.nix { inherit pkgs; };

      # Un host = hosts/<nome>/configuration.nix (+ ../common.nix dentro)
      # con la STESSA home di dokkan agganciata.
      mkHost = name: nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          ./hosts/${name}/configuration.nix
          { nixpkgs.overlays = [ mangoOverlay ]; }

          # home-manager come modulo NixOS: sistema e home si buildano
          # e switchano INSIEME, atomicamente, in un solo comando
          home-manager.nixosModules.home-manager
          {
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = {
              aiPackages = llm-agents.packages.${system};
            };
            home-manager.users.dokkan = import ./home;
            # moduli HM esterni, disponibili a tutti i file in home/
            home-manager.sharedModules = [
              helium-flake.homeModules.default   # programs.helium.*
              nix-index-database.homeModules.default # nix-locate + DB pronto
            ];
            # se un rebuild trova dotfiles pre-esistenti non gestiti,
            # invece di fallire li salva con questo suffisso:
            home-manager.backupFileExtension = "hm-backup";
            # ...e se il backup esiste già (es. mimeapps.list riscritto due
            # volte da "imposta come predefinito") lo sovrascrive invece di
            # far fallire l'attivazione della home.
            home-manager.overwriteBackup = true;
          }
        ];
      };
    in
    {
      # ── I sistemi: `sudo nixos-rebuild switch --flake .#<nome>` ──
      nixosConfigurations = {
        armoredcoreVIP = mkHost "armoredcoreVIP";   # ThinkPad T470s, Intel
        armoredcoreVIF = mkHost "armoredcoreVIF";   # il fisso: RTX 2070 nvidia
      };

      # ── `nix flake check`: i check stanno in tests/default.nix ──
      checks.${system} = import ./tests {
        inherit self pkgs system nix-index-database;
      };

      # ── Anteprima del desktop in una VM: `nix build .#desktop-preview` ──
      # mango vero con le config del portatile; screenshot in result/.
      # Non è un check: ci mette minuti e nixup lancia i check a ogni update.
      packages.${system} = {
        desktop-preview = import ./tests/desktop-preview.nix {
          inherit pkgs;
          home = self.nixosConfigurations.armoredcoreVIP.config.home-manager.users.dokkan;
          wallpaper = ./dotfiles/sddm/bg.png;
        };
        # Usa la stessa policy allowUnfree del sistema (il core Snes9x).
        retro-suite = import ./home/retro-suite-package.nix {
          pkgs = self.nixosConfigurations.armoredcoreVIP.pkgs;
        };
      };

      # ── Devshell "scratch": `nix develop ~/nixos-config#<nome>` da ovunque ──
      devShells.${system} = {
        # Le stesse shell dei template (templates/<nome>/shell.nix):
        # per provare due righe senza creare un progetto.
        c      = shell "c";
        rust   = shell "rust";
        zig    = shell "zig";
        python = shell "python";

        # Arsenale CTF 🚩 (gef è già caricato da ~/.gdbinit, vedi home/dev.nix)
        ctf = pkgs.mkShell {
          packages = with pkgs; [
            # pwn
            gdb
            gef
            pwninit          # patchelf + libc + template exploit in un colpo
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
            # rete (la GUI di wireshark è a sistema in programs.wireshark)
            termshark
            wireshark-cli    # tshark
            netcat-openbsd
            socat
            nmap
            # ghidra   # ~1 GB: scommenta quando ti serve davvero
          ];
        };
      };

      # ── Template per i progetti: ogni repo ha il SUO flake + devshell ──
      # Nella cartella del nuovo progetto:
      #     nix flake init -t ~/nixos-config#c && direnv allow
      # (o #rust, #zig, #python). Poi editi templates/<nome>/shell.nix
      # copiato nel progetto per aggiungere librerie. I toolchain non
      # toccano mai il sistema.
      templates = {
        c = {
          path = ./templates/c;
          description = "devshell C: gcc/meson/ninja/clangd/gdb + raylib e bullet";
        };
        rust = {
          path = ./templates/rust;
          description = "devshell Rust: cargo/rustc/rust-analyzer/clippy (stable da nixpkgs)";
        };
        zig = {
          path = ./templates/zig;
          description = "devshell Zig: zig + zls";
        };
        python = {
          path = ./templates/python;
          description = "devshell Python: interprete con librerie da nixpkgs, pyright, ruff, uv";
        };
      };
    };
}
