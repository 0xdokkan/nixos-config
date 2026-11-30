# The nixup snapshot, with the REAL Nix: tests/nixup.py uses a fake Nix and
# cannot notice that the real one has changed behaviour. It happened with
# Nix 2.35 (November 2026): `nix flake metadata` stopped creating in the
# store the path it announces, and the freshly installed nixup stopped
# before checking anything.
#
# Here the real line of home/nixup.sh runs, taken from the script and not
# copied, with the Nix of flake.lock: the path it returns must exist and
# contain the repository as it is at that moment, both from a clean
# checkout (nixup, nixup ai) and with uncommitted changes (nixup apply).
# The Nix is the new one, but the check is run by the old nixup before
# the switch: if it breaks, that is where you find out.
{ pkgs, script ? ../home/nixup.sh }:

pkgs.runCommand "nixup-snapshot-checked" {
  nativeBuildInputs = [ pkgs.nix pkgs.git pkgs.jq pkgs.gnugrep ];
} ''
  export HOME=$TMPDIR/home
  mkdir -p "$HOME"
  # A writable store inside the sandbox: the paths stay
  # /nix/store/..., the files are under $root.
  root=$TMPDIR/root
  export NIX_REMOTE="local?root=$root"
  # No network: no global flake registry to download.
  NIX_CONFIG=$(printf '%s\n' 'experimental-features = nix-command flakes' 'flake-registry = ')
  export NIX_CONFIG

  mkdir repo
  cd repo
  git init -q
  git config user.name 'Nixup test'
  git config user.email nixup@example.invalid
  printf '%s\n' '{ outputs = _: { }; }' > flake.nix
  git add flake.nix
  git commit -qm 'test fixture'

  command=$(grep -m1 '^snapshot=$(nix flake ' ${script})
  echo "from nixup.sh: $command"

  take() {
    snapshot=
    eval "$command"
    case $snapshot in
      /nix/store/*) ;;
      *) echo "not a store path: '$snapshot'" >&2; exit 1 ;;
    esac
    if [ ! -f "$root$snapshot/flake.nix" ]; then
      echo "Nix returned $snapshot, but it is not in the store" >&2
      exit 1
    fi
  }

  take
  clean=$snapshot
  ! grep -q 'uncommitted' "$root$snapshot/flake.nix"

  echo '# uncommitted change' >> flake.nix
  take
  test "$snapshot" != "$clean"
  grep -q 'uncommitted' "$root$snapshot/flake.nix"

  touch "$out"
''
