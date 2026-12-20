{ inputs, ... }:
{
  imports = [ inputs.homelab-storage.nixosModules.postgresql ];
  nixpkgs.config.allowUnfreePackages = [
    "plexmediaserver"
    "unrar"
  ];
}
