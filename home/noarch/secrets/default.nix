# import & decrypt secrets in `my-secrets` in this module
{
  config,
  agenix,
  my-secrets,
  lib,
  pkgs,
  ...
}: let
  userSshDir = "${config.home.homeDirectory}/.ssh";
  sshScopes = ["personal" "work"];

  workGitSecretName = "git-work-gitconfig";
  workGitSecretFile = "${my-secrets}/git/work.gitconfig.age";

  listAgeFiles = dir:
    if builtins.pathExists dir
    then
      builtins.attrNames (
        lib.filterAttrs
        (name: type: type == "regular" && lib.hasSuffix ".age" name)
        (builtins.readDir dir)
      )
    else [];

  mkSshSecret = {
    secretName,
    sourcePath,
    sshRelPath,
  }: {
    age.secrets.${secretName} = {
      file = sourcePath;
      mode = "0400";
      symlink = true;
    };

    # Store only a symlink to the runtime secret, never its decrypted contents.
    home.file.".ssh/${sshRelPath}".source =
      config.lib.file.mkOutOfStoreSymlink config.age.secrets.${secretName}.path;
  };

  # Collect encrypted SSH keys and configs for one scope (`personal` or `work`),
  # mapping `ssh/<scope>/keys/*.age` -> `~/.ssh/<name>` and
  # `ssh/<scope>/configs/*.age` -> `~/.ssh/config.d/<scope>/<name>`.
  mkSshScopeSecrets = scope:
    lib.concatMap (
      {
        kind,
        dirName,
        sshPrefix,
      }: let
        dir = "${my-secrets}/ssh/${scope}/${dirName}";
        mkSshSecretFromAgeFile = file: let
          baseName = lib.removeSuffix ".age" file;
        in
          mkSshSecret {
            secretName = "ssh-${scope}-${kind}-${baseName}";
            sourcePath = "${dir}/${file}";
            sshRelPath = "${sshPrefix}${baseName}";
          };
      in
        map mkSshSecretFromAgeFile (listAgeFiles dir)
    )
    [
      {
        kind = "key";
        dirName = "keys";
        sshPrefix = "";
      }
      {
        kind = "config";
        dirName = "configs";
        sshPrefix = "config.d/${scope}/";
      }
    ];
in {
  # export secret names for use in other modules
  _module.args.secretNames = {
    workGitconfig = workGitSecretName;
  };

  # agenix module
  imports =
    [agenix.homeManagerModules.default]
    # SSH secrets
    ++ lib.concatMap mkSshScopeSecrets sshScopes
    # Work git config
    ++ lib.optional (builtins.pathExists workGitSecretFile) {
      age.secrets.${workGitSecretName} = {
        file = workGitSecretFile;
        mode = "0400";
        symlink = true;
      };
    };

  # Keep a stable symlink address; plaintext stays in agenix's default runtime mountpoint.
  age.secretsDir = "${config.home.homeDirectory}/.agenix";

  launchd.agents.activate-agenix = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    config = {
      KeepAlive = {
        # https://github.com/ryantm/agenix/issues/308
        Crashed = lib.mkForce null;
      };
    };
  };

  # Create new SSH directories privately; leave permissions of existing directories alone.
  home.activation.prepareSshSecretDirs = lib.hm.dag.entryBetween ["linkGeneration"] ["writeBoundary"] ''
    (
      umask 077
      run mkdir -p -- ${lib.escapeShellArg "${userSshDir}/config.d"} \
        ${lib.concatMapStringsSep " " (scope: lib.escapeShellArg "${userSshDir}/config.d/${scope}") sshScopes}
    )
  '';
  home.activation.tipSshIncludeConfig = lib.hm.dag.entryAfter ["writeBoundary"] ''
    echo "Tip: add 'Include config.d/personal/*.conf', 'Include config.d/work/*.conf' (or 'Include config.d/*/*.conf') \
      to ~/.ssh/config to load decrypted SSH configs."
  '';
}
