{pkgs, ...}: let
  pname = "linked";
  version = "1.5.2";

  src = pkgs.fetchurl {
    url = "https://github.com/lostdesign/linked/releases/download/v${version}/linked-${version}.AppImage";
    hash = "sha256-w5t9UyXFqYhSywycMecvEUcOzYIxoEjAQPDrQ3PJNfA=";
  };

  appimageContents = pkgs.appimageTools.extract {inherit pname version src;};
in
  pkgs.appimageTools.wrapType2 {
    inherit pname version src;

    extraInstallCommands = ''
      install -m 444 -D ${appimageContents}/${pname}.desktop -t $out/share/applications
      substituteInPlace $out/share/applications/${pname}.desktop \
        --replace-fail 'Exec=AppRun' 'Exec=${pname}'
      cp -r ${appimageContents}/usr/share/icons $out/share
    '';

    extraBwrapArgs = [
      "--bind-try /etc/nixos/ /etc/nixos/"
    ];
  }
