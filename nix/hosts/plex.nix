{ inputs, ... }:
{
  imports = [ inputs.homelab-media.nixosModules.plex ];
  nixpkgs.config.allowUnfreePackages = [ "plexmediaserver" ];
}
