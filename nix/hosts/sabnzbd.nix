{ inputs, ... }:
{
  imports = [ inputs.homelab-media.nixosModules.sabnzbd ];
  nixpkgs.config.allowUnfreePackages = [ "unrar" ];
}
