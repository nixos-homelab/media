{ inputs, lib, ... }:
{
  imports = [ inputs.homelab-storage.nixosModules.postgresql ];
  nixpkgs.config.allowUnfreePredicate =
    pkg:
    builtins.elem (lib.getName pkg) [
      "plexmediaserver"
      "unrar"
    ];
}
