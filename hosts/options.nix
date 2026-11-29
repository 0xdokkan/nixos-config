# ══ Ciò che i moduli devono sapere dell'host ═════════════════════════
# Lo dichiara hosts/<nome>/configuration.nix; lo leggono i moduli in home/
# (osConfig.host.*) e i check del flake. Così nessuno confronta
# networking.hostName con un nome scritto a mano: un terzo pc, o un host
# rinominato, non diventa "il fisso" in silenzio.
{ lib, ... }:

{
  options.host = {
    laptop = lib.mkEnableOption
      "le parti da portatile: batteria nella barra, avviso di batteria scarica e luminosità nel centro di controllo";

    # La config di mango è una sola per i due pc (dotfiles/mango): ciò che
    # dipende dal ferro passa da qui e finisce in host.conf, che
    # config.conf include per ultimo. Quindi vale anche per le opzioni già
    # impostate nella config condivisa: vince l'host.
    mango.extraConfig = lib.mkOption {
      type = lib.types.lines;
      default = "";
      example = ''
        monitor_rule=name:^DP-1$,width:2560,height:1440,refresh:144,x:0,y:0,scale:1,vrr:1
      '';
      description = ''
        Righe aggiunte a host.conf di mango: regole dei monitor
        (risoluzione, refresh, posizione, scala, VRR) e opzioni che su
        questo host devono vincere su dotfiles/mango/config.conf.
        Passano da `mango -p` al build come il resto della config.
      '';
    };
  };
}
