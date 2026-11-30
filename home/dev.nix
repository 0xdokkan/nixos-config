{ config, lib, pkgs, aiPackages, ... }:

let
  # Protects the whole CLI session, even while it waits for a new prompt.
  # The inhibitor only covers sleep: the desktop still locks and turns off
  # the screen. systemd releases it when the command ends.
  keepAwake = package: command:
    let
      launcher = pkgs.writeShellScript command ''
        exec ${pkgs.systemd}/bin/systemd-inhibit \
          --what=sleep --mode=block --no-ask-password \
          --who=${command} --why="${command} session open" \
          -- ${lib.getExe' package command} "$@"
      '';
    in
    pkgs.symlinkJoin {
      name = "${package.pname}-keep-awake";
      paths = [ package ];
      # Keeps the package's completions, resources and auxiliary binaries.
      postBuild = ''
        ln -sfn ${launcher} "$out/bin/${command}"
      '';
      inherit (package) meta;
    };
in
{
  programs.git = {
    enable = true;
    # (recent HM: userName/userEmail have become settings.user.*)
    settings.user = {
      name = "Dokkan";
      email = "ashigaruimpero@gmail.com";
    };
    # settings.init.defaultBranch = "main";
    # was ~/.config/git/ignore
    ignores = [ "**/.claude/settings.local.json" ];
  };

  # gh + credential helper for github.com and gist.github.com, as on Arch
  programs.gh = {
    enable = true;
    gitCredentialHelper.enable = true;
  };

  programs.lazygit.enable = true;

  # direnv: enter the folder of a project that has an `.envrc` (`use flake`)
  # and the devshell loads by itself. See templates/c in the flake.
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  programs.neovim = {
    enable = true;
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;   # was `alias vim=nvim` in .zshrc
    # Tools injected into nvim's PATH (and ONLY nvim's, via the wrapper):
    extraPackages = with pkgs; [
      # treesitter compiles parsers at runtime → it needs a compiler
      gcc
      gnumake
      # nvim-treesitter (main branch) installs parsers through the CLI
      tree-sitter
      # telescope & co.
      ripgrep
      fd
      # ── "editor" LSPs and tools, not tied to a project ──
      lua-language-server   # for the nvim config itself
      nil                   # Nix (extras.lang.nix is in lazyvim.json)
      stylua                # lua formatter (LazyVim would want it from mason)
      # The toolchain LSPs (clangd, gopls, rust-analyzer, jdtls...) live in
      # the per-project devshells together with the compiler: nvim finds
      # them in PATH when you open it from inside `nix develop` / direnv.
    ];
  };

  # ══ The nvim config: strategy (B), "live" symlink INTO the repo ══════
  # LazyVim/lazy.nvim write lazy-lock.json and download the plugins
  # themselves into ~/.local/share/nvim: with the file in the store
  # (read-only) the lockfile would not be writable and every tweak =
  # rebuild. This way you edit on the fly and it is still versioned.
  # Requires the repo in ~/nixos-config.
  xdg.configFile."nvim".source = config.lib.file.mkOutOfStoreSymlink
    "${config.home.homeDirectory}/nixos-config/dotfiles/nvim";
  # programs.neovim generates its own ~/.config/nvim/init.lua (containing
  # only `vim.g.loaded_*_provider=0`): with the whole folder symlinked on
  # top the build fails ("file outside $HOME"). We turn it off: the real
  # init.lua is LazyVim's. If :checkhealth complains about the providers
  # (python/ruby/node/perl), put those lines in lua/config/options.lua.
  xdg.configFile."nvim/init.lua".enable = lib.mkForce false;

  # 🚩 gef inside gdb — even when pwntools does gdb.attach() and launches
  # plain `gdb`. (It was `source /usr/share/gef/gef.py` on Arch.)
  home.file.".gdbinit".text = "source ${pkgs.gef}/share/gef/gef.py";

  home.packages = with pkgs; [
    # Releases from the llm-agents flake, not from the system's nixpkgs.
    # The anti-suspend wrapper stays valid after updates too.
    (keepAwake aiPackages.claude-code "claude")
    # Codex instead follows the alpha channel, with the official GitHub
    # binaries (codex-alpha.nix). To go back to llm-agents' stable release:
    #   (keepAwake aiPackages.codex "codex")
    (keepAwake (import ./codex-alpha.nix { inherit pkgs; }) "codex")
    aiPackages.claude-desktop
    # The official preview uses XWayland: native Wayland support is
    # experimental. This flag overrides the one added for NIXOS_OZONE_WL.
    (aiPackages.chatgpt.override { commandLineArgs = "--ozone-platform=x11"; })
    opencode
    # ═══ DEVSHELL DOCTRINE ═══════════════════════════════════════════
    # NO global toolchains here! go/rustup/jdk/python/meson/raylib/
    # odin/bullet live in per-project `nix develop` shells.
    # Ready in this repo's flake.nix:
    #   - scratch, from anywhere:  nix develop ~/nixos-config#c   (or rust/zig/python/odin/go/ctf)
    #   - new project:             nix flake init -t ~/nixos-config#c && direnv allow
    # postgresql: same, per-project with PGDATA=./.pgdata (git-ignored).
    # ═════════════════════════════════════════════════════════════════
  ];
}
