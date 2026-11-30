# Go devshell — used both by `nix develop ~/nixos-config#go` (scratch)
# and by the flake.nix of every project created from the template.
{ pkgs }:

pkgs.mkShell {
  packages = with pkgs; [
    go
    # LazyVim extras.lang.go: LSP, formatters and linter
    gopls
    gotools         # goimports
    gofumpt
    golangci-lint
    # debug
    delve
  ];
}
