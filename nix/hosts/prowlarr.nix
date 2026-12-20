{ inputs, ... }:
{
  imports = [
    inputs.homelab-media.nixosModules.prowlarr
    inputs.homelab-storage.nixosModules.postgresql
  ];
}
