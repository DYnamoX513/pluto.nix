{mkDarwinConfig, ...}:
#############################################################
#
#  Charon - MacBook Air 15"
#  Chip: M5
#  RAM: 24G
#  SSD: 1T
#
#############################################################
let
  hostname = "Charon-M5-Air";
  system = "aarch64-darwin";
  username = "administrator";
  config-modules = [
    ../../modules/darwin
    (
      _: {
        homebrew = {
          # `brew install`
          brews = [];

          # `brew install --cask`
          casks = [];
        };
      }
    )
  ];
  home-modules =
    [
      (
        {
          config,
          lib,
          secretNames,
          ...
        }: let
          hasWorkGitSecret = config.age.secrets ? ${secretNames.workGitconfig};
        in {
          programs.git.includes = [
            {
              path = "~/Developer/work/.gitconfig";
              condition = "gitdir:~/Developer/work/";
            }
          ];

          home.file."Developer/work/.gitconfig" = lib.mkIf hasWorkGitSecret {
            source = config.lib.file.mkOutOfStoreSymlink config.age.secrets.${secretNames.workGitconfig}.path;
          };
        }
      )
    ]
    ++ import ../../home/collect-home-modules.nix {
      noGui = false;
      noCli = false;
      ageSecrets = true;
      isDarwin = true;
    };
in {
  darwinConfiguration.${hostname} = mkDarwinConfig {
    inherit system hostname username;
    inherit config-modules home-modules;
  };
}
