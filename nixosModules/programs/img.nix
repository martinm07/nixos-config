{
  config,
  pkgs,
  pkgsUnstable,
  inputs,
  ...
}: {
  environment.systemPackages = with pkgs; [
    naps2 # Scanning software
    darktable
    gimp # GNU Image Manipulation Program
    pkgsUnstable.krita
    inputs.wayscriber.packages.${pkgs.stdenv.hostPlatform.system}.default # I imagine pkgs.system is the "x86_64-linux" string, like in "nixpkgsUnstable.legacyPackages.x86_64-linux.[pkgname]" declarations.
    inputs.wayscriber.packages.${pkgs.stdenv.hostPlatform.system}.wayscriber-configurator
  ];
}
