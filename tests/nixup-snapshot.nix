# Lo snapshot di nixup, con il Nix VERO: tests/nixup.py usa un Nix finto e
# non può accorgersi che quello vero ha cambiato comportamento. È successo
# con Nix 2.35 (novembre 2026): `nix flake metadata` ha smesso di creare
# nello store il percorso che annuncia, e il nixup appena installato si
# fermava prima di verificare qualunque cosa.
#
# Qui gira la riga vera di home/nixup.sh, presa dallo script e non
# ricopiata, con il Nix del flake.lock: il percorso che restituisce deve
# esistere e contenere il repository com'è in quel momento, sia da un
# checkout pulito (nixup, nixup ai) sia con modifiche non committate
# (nixup apply). Il Nix è quello nuovo, ma il check lo lancia il nixup
# vecchio prima dello switch: se si rompe, lo si scopre lì.
{ pkgs, script ? ../home/nixup.sh }:

pkgs.runCommand "nixup-snapshot-checked" {
  nativeBuildInputs = [ pkgs.nix pkgs.git pkgs.jq pkgs.gnugrep ];
} ''
  export HOME=$TMPDIR/home
  mkdir -p "$HOME"
  # Uno store scrivibile dentro la sandbox: i percorsi restano
  # /nix/store/..., i file stanno sotto $root.
  root=$TMPDIR/root
  export NIX_REMOTE="local?root=$root"
  # Senza rete: niente registro globale dei flake da scaricare.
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
  echo "da nixup.sh: $command"

  take() {
    snapshot=
    eval "$command"
    case $snapshot in
      /nix/store/*) ;;
      *) echo "non è un percorso dello store: '$snapshot'" >&2; exit 1 ;;
    esac
    if [ ! -f "$root$snapshot/flake.nix" ]; then
      echo "Nix ha restituito $snapshot, ma nello store non c'è" >&2
      exit 1
    fi
  }

  take
  clean=$snapshot
  ! grep -q 'non committata' "$root$snapshot/flake.nix"

  echo '# modifica non committata' >> flake.nix
  take
  test "$snapshot" != "$clean"
  grep -q 'non committata' "$root$snapshot/flake.nix"

  touch "$out"
''
