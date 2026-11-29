#!/usr/bin/env bash
# Il wrapper Nix fissa repository, host e sistema corrente. I test usano
# questo stesso script con percorsi temporanei e comandi Nix/sudo simulati.
set -euo pipefail

usage() {
    printf '%s\n' \
        'Uso: nixup [all|ai|apply]' \
        '  all    aggiorna tutti gli input e Codex alpha (default), verifica e mostra il diff' \
        '  ai     aggiorna soltanto le app AI (llm-agents e Codex alpha), verifica e mostra il diff' \
        '  apply  usa il lock e le modifiche già presenti, senza aggiornare input' \
        'Il sistema cambia soltanto dopo conferma. Niente pull, commit o push automatici.'
}

die() {
    printf 'nixup: %s\n' "$*" >&2
    exit 1
}

mode=${1:-all}
[[ $# -le 1 ]] || { usage >&2; exit 2; }
case "$mode" in
    -h|--help) usage; exit 0 ;;
    all|ai|apply) ;;
    *) usage >&2; exit 2 ;;
esac

[[ $EUID -ne 0 ]] || die 'avvialo come utente normale, senza sudo.'
: "${NIXUP_REPO:?repository non configurato}"
: "${NIXUP_HOST:?host non configurato}"
: "${NIXUP_SYSTEM:?sistema corrente non configurato}"
: "${NIXUP_REBUILD:?nixos-rebuild non configurato}"
[[ -x "$NIXUP_SYSTEM/bin/switch-to-configuration" ]] || die 'questo comando va eseguito sul sistema NixOS installato.'
[[ $(uname -n) == "$NIXUP_HOST" ]] || die "host diverso da $NIXUP_HOST: nessuna operazione eseguita."
repo=$(realpath -e -- "$NIXUP_REPO")
[[ -d "$repo" ]] || die 'repository non trovato.'
cd -- "$repo"
[[ $(git rev-parse --show-toplevel) == "$repo" ]] || die 'il percorso deve essere la radice del repository Git.'
[[ -f flake.nix && -f flake.lock ]] || die 'servono flake.nix e flake.lock nel repository.'
git ls-files --error-unmatch -- flake.nix flake.lock >/dev/null || die 'flake.nix e flake.lock devono essere tracciati da Git.'

# Serializza le istanze del comando sullo stesso checkout. Il file del lock
# resta in .git; il lock del processo viene rilasciato all'uscita.
exec 9> "$(git rev-parse --git-path nixup.lock)"
flock -n 9 || die 'un altro nixup sta già lavorando su questo repository.'

[[ -z $(git ls-files --others --exclude-standard) ]] || die 'ci sono file non tracciati: controlla git status e aggiungi quelli della config con git add.'
if [[ "$mode" != apply && -n $(git status --porcelain) ]]; then
    die 'salva/committa le modifiche prima di aggiornare, oppure usa nixup apply per verificare quelle presenti senza aggiornare gli input.'
fi

workDir=$(mktemp -d -t nixup.XXXXXXXX)
cleanup() {
    # Solo i link creati da questa esecuzione; non cancellare store o dati utente.
    rm -f -- "$workDir/result"
    rmdir -- "$workDir"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# I file che l'aggiornamento ha cambiato. Il checkout era pulito fino a un
# attimo fa, quindi sono tutti e soli quelli toccati da questo comando:
# modifiche fatte dall'editor mentre check e build girano non ci finiscono.
updated=()
note_updated() {
    mapfile -t updated < <(git diff --name-only)
}

# Un passo fallito lascia il sistema com'era, ma gli input aggiornati
# restano nel repository. Lo si dice in fondo, dove si guarda dopo una
# schermata di errori di Nix, insieme al comando per tornare indietro.
failed() {
    local status=$?
    {
        printf '\nnixup: %s (i dettagli sono qui sopra). Il sistema attivo non è cambiato.\n' "$1"
        if (( ${#updated[@]} > 0 )); then
            printf '%s\n' 'Gli aggiornamenti restano nel repository. Per tornare a prima:'
            printf '    git -C %q restore --' "$repo"
            printf ' %q' "${updated[@]}"
            printf '\n'
        fi
        printf '%s\n' 'Dopo una correzione: nixup apply (riprova senza cercare altri aggiornamenti).'
    } >&2
    exit "$status"
}

printf 'Repository: %s\nHost: %s\nModalità: %s\n' "$repo" "$NIXUP_HOST" "$mode"
printf '%s\n' 'Il flake.lock (e il pin di Codex) aggiornati restano nel repository anche in caso di errore o annullamento.'
case "$mode" in
    all) nix flake update ;;
    ai) nix flake update llm-agents ;;
    apply) printf '%s\n' 'Uso gli input già bloccati, senza cercare aggiornamenti.' ;;
esac
# Codex dal canale alpha non è un input del flake: il suo pin lo aggiorna
# uno script a parte, nello stesso momento e con le stesse regole del lock.
if [[ "$mode" != apply ]]; then
    note_updated
    if [[ -n "${NIXUP_PIN_UPDATE:-}" ]]; then
        "$NIXUP_PIN_UPDATE" || failed 'aggiornamento del pin di Codex non riuscito'
        note_updated
    fi
fi

# Check, build e attivazione devono usare lo STESSO snapshot immutabile:
# una modifica dal desktop/editor mentre si guarda il diff non deve cambiare
# silenziosamente ciò che verrà applicato dopo la conferma.
# `nix flake prefetch` lo copia nello store e ne dà il percorso. Non `nix
# flake metadata`: da Nix 2.35 dice solo quale percorso AVREBBE, senza
# crearlo, e il controllo qui sotto fermava ogni nixup (novembre 2026).
# Il check nixup-snapshot prova questo comando con il Nix vero.
snapshot=$(nix flake prefetch --json --no-update-lock-file --no-write-lock-file . | jq -er '.storePath')
[[ "$snapshot" == /nix/store/* && -d "$snapshot" ]] || die 'Nix non ha restituito uno snapshot valido nello store.'
printf '\n%s\n' 'Verifico la configurazione...'
nix flake check --no-update-lock-file --no-write-lock-file "$snapshot" || failed 'verifica non riuscita'
printf '\n%s\n' 'Costruisco il sistema candidato (senza attivarlo)...'
nix build --no-update-lock-file --no-write-lock-file --out-link "$workDir/result" \
    "$snapshot#nixosConfigurations.$NIXUP_HOST.config.system.build.toplevel" \
    || failed 'build del sistema non riuscita'
candidate=$(readlink -e -- "$workDir/result")
[[ -x "$candidate/bin/switch-to-configuration" ]] || die 'il risultato non è un sistema NixOS attivabile.'
printf '\n%s\n' 'Differenze rispetto al sistema attivo:'
nvd diff "$NIXUP_SYSTEM" "$candidate"

printf '\nApplicare questo sistema a %s? [s/N] ' "$NIXUP_HOST"
answer=
if ! IFS= read -r answer; then
    answer=
fi
case "${answer,,}" in
    s|si|sì|y|yes) ;;
    *)
        printf '\n%s\n' 'Annullato: sistema invariato. Il lock resta disponibile; puoi riprovare con nixup apply.'
        exit 0
        ;;
esac

# --store-path evita una seconda valutazione: si applica proprio la closure
# appena costruita e mostrata, non un nuovo risultato risolto come root.
# --no-reexec evita anche il bootstrap di nixos-rebuild: fino al nixpkgs di
# ottobre 2026, senza un --flake cercava <nixpkgs/nixos> e <nixos-config>
# nonostante --store-path. Le versioni dopo non lo fanno più; il flag resta:
# non costa niente e dice in chiaro che qui non c'è nulla da rivalutare.
sudo "$NIXUP_REBUILD" switch --no-reexec --store-path "$candidate"
printf '\n%s\n' \
    'Configurazione applicata. Provala prima di committare e pubblicare flake.lock.' \
    'Se è cambiato il kernel, serve un riavvio. Nessun reboot o garbage collection automatico.'
