# ╔════════════════════════════════════════════════════════════════════╗
# ║  armoredcoreVIF — il fisso: i7-9700K, GeForce RTX 2070 (nvidia-open)║
# ║  Tutto il resto (desktop, audio, app, utente...) è in ../common.nix║
# ╚════════════════════════════════════════════════════════════════════╝
{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ../common.nix
  ];

  networking.hostName = "armoredcoreVIF";

  # host.laptop resta false (hosts/options.nix): niente batteria nella
  # barra, niente batsignal, niente luminosità nel centro di controllo.

  # Tastiera: US, cioè il default di services.xserver.xkb.layout.
  # (il portatile invece dichiara "it" — vedi hosts/armoredcoreVIP)

  # ══ CPU ═════════════════════════════════════════════════════════════
  hardware.cpu.intel.updateMicrocode = true;   # Coffee Lake, i7-9700K

  # ══ Grafica: RTX 2070 ═══════════════════════════════════════════════
  # Su Arch: nvidia-open-dkms + nvidia-utils. Qui il modulo del kernel lo
  # compila nix per il kernel che stai usando, niente dkms da tenere in vita.
  services.xserver.videoDrivers = [ "nvidia" ];   # vale anche per wayland
  hardware.nvidia = {
    # obbligatorio con driver >= 560: la RTX 2070 (Turing) è supportata
    # dai moduli open, esattamente come nvidia-open-dkms su Arch
    open = true;
    # DRM KMS: senza questo mango/wayland non partono con nvidia
    modesetting.enable = true;
    # nvidia-settings (GUI)
    nvidiaSettings = true;
    # Il default è il ramo "stable" di nixpkgs: a fine novembre 2026 è il
    # 620.73.04, lo stesso di nvidia-open-dkms su Arch. Se un giorno resta
    # indietro e vuoi il più recente, scommenta (può rompersi con i kernel
    # nuovissimi, a te la scelta)
    # package = config.boot.kernelPackages.nvidiaPackages.latest;
    # Sospensione/ripresa: salva la VRAM prima dello sleep
    # (NVreg_PreserveVideoMemoryAllocations), altrimenti su Wayland al
    # resume le finestre possono tornare nere o corrotte. Con driver open
    # >= 595 NixOS usa i suspend notifier del kernel, senza servizi systemd.
    powerManagement.enable = true;
  };
  hardware.graphics.extraPackages = with pkgs; [
    nvidia-vaapi-driver   # VAAPI via NVDEC (era l'extension flatpak su Arch)
  ];

  # ══ Le env var nvidia che erano nella config di Hyprland/HyDE ═══════
  # La config di mango è condivisa col portatile e non le ha: qui le
  # mettiamo nella sessione utente, così mango e ciò che lancia le ereditano.
  # GBM_BACKEND e __GLX_VENDOR_LIBRARY_NAME non servono più con i driver
  # recenti (GBM e glvnd trovano nvidia da soli) e GBM_BACKEND è il primo
  # sospettato quando Firefox/Electron crashano: rimettile solo se servono.
  environment.sessionVariables = {
    LIBVA_DRIVER_NAME = "nvidia";
    __GL_VRR_ALLOWED = "1";
  };

  # ══ mango su NVIDIA: VRAM ═══════════════════════════════════════════
  # Il driver non restituisce al pool la VRAM liberata dai compositor
  # Wayland: un compositor arriva verso 1 GiB invece di ~100 MiB
  # (controlla con nvtop). NVIDIA ha già un profilo "No VidMem Reuse" per
  # Hyprland, kwin, mutter, Xwayland... scelti per nome del processo, e
  # "mango" non c'è: è lo stesso fix che serviva a niri (la sua wiki,
  # docs/wiki/Nvidia.md), con il nome di mango.
  environment.etc."nvidia/nvidia-application-profiles-rc.d/50-limit-free-buffer-pool-in-wayland-compositors.json".text =
    builtins.toJSON {
      rules = [
        {
          pattern = { feature = "procname"; matches = "mango"; };
          profile = "Limit Free Buffer Pool On Wayland Compositors";
        }
      ];
      profiles = [
        {
          name = "Limit Free Buffer Pool On Wayland Compositors";
          settings = [ { key = "GLVidHeapReuseRatio"; value = 0; } ];
        }
      ];
    };

  # ══ mango: il monitor del fisso ═════════════════════════════════════
  # Uno solo: ASUS VG279, 27" 1920x1080, sulla DisplayPort della RTX 2070
  # (uscita DP-1). Dati letti su Arch il 2026-11-30 con `niri msg outputs`
  # e dall'EDID.
  #
  # Righe aggiunte a host.conf, l'ultimo file che la config di mango
  # include (hosts/options.nix): regole dei monitor (risoluzione, refresh,
  # posizione, scala, VRR) e ciò che qui deve vincere sulla config
  # condivisa. Passano da `mango -p` come tutto il resto: una chiave
  # sbagliata e il sistema non si builda. In una regola width, height e
  # refresh vanno messi insieme. Nomi delle uscite e modalità:
  # `niri msg outputs` su Arch, `mmsg get all-monitors` sotto mango.
  #
  # refresh:144 — la modalità preferita del VG279 è 1920x1080 a 60 Hz (su
  #   Arch girava lì) e senza regola mango userebbe quella. Tra le
  #   modalità con la stessa risoluzione mango prende la più vicina al
  #   numero scritto: qui 143,999 Hz. Le altre: 120, 100, 85, 60, 50.
  # vrr:0 — l'EDID dichiara 40-144 Hz, ma su Arch il driver non presenta
  #   l'uscita come capace di VRR (niri: "not supported"). Se cambia (per
  #   esempio accendendo Adaptive-Sync nel menu del monitor) metti vrr:1:
  #   mango lo prova e, se il driver rifiuta, resta senza.
  # name — è il nome della presa: col cavo sull'altra DisplayPort l'uscita
  #   diventa DP-2 e la regola non vale più (si torna a 60 Hz).
  host.mango.extraConfig = ''
    monitor_rule=name:^DP-1$,width:1920,height:1080,refresh:144,x:0,y:0,scale:1,vrr:0
  '';

  # Se il cursore dà problemi (sparisce o lascia scie), mango è wlroots:
  # aggiungi WLR_NO_HARDWARE_CURSORS = "1" alle sessionVariables qui sopra.
  # Di default no: non tutti i sistemi NVIDIA ne hanno bisogno.

  # ══ NON TOCCARE MAI ═════════════════════════════════════════════════
  # Marcatore di compatibilità per i dati stateful, NON una versione da
  # aggiornare: resta al valore della prima install per sempre.
  system.stateVersion = "26.05";
}
