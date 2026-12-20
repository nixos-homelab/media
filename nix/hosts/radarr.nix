{ inputs, ... }:
{
  imports = [
    inputs.homelab-media.nixosModules.radarr
    inputs.homelab-storage.nixosModules.postgresql
  ];
}
