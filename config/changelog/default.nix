{
  config,
  inputs,
  lib,
  options,
  pkgs,
  ...
}:

# Embeds a manifest in every generation, so `apply` can report what changed
# without re-evaluating the previous configuration.
let
  inherit (lib)
    concatLists
    concatMap
    elem
    filter
    hasPrefix
    isAttrs
    isDerivation
    isFunction
    isList
    isOption
    isString
    mapAttrs
    mapAttrsToList
    ;

  repoRoot = "${inputs.self}/";

  isRepoPath = value: builtins.isPath value && hasPrefix repoRoot (toString value);

  # The flake's own store path changes with every commit.
  stripRepoRoot = builtins.replaceStrings [ repoRoot ] [ "" ];

  shortHash =
    path: builtins.substring (builtins.stringLength "${builtins.storeDir}/") 8 (toString path);

  serialize =
    value:
    if isDerivation value then
      "<${lib.getName value}>"
    else if isFunction value then
      "<function>"
    else if isRepoPath value then
      "${stripRepoRoot (toString value)} (${shortHash "${value}"})"
    else if isString value || builtins.isPath value || value ? outPath then
      stripRepoRoot (toString value)
    else if isAttrs value then
      mapAttrs (_: serialize) value
    else if isList value then
      map serialize value
    else
      value;

  # Drops disabled `mkIf`s and unwraps `mkMerge`, `mkOverride` and `mkOrder`.
  discharge =
    value:
    {
      "if" = lib.optionals value.condition (discharge value.content);
      merge = concatMap discharge value.contents;
      override = discharge value.content;
      order = discharge value.content;
    }
    .${value._type or ""} or [ value ];

  flatten =
    path: value:
    concatMap (
      content:
      if isAttrs content && !isDerivation content && !(content ? outPath) then
        concatLists (mapAttrsToList (name: flatten (path ++ [ name ])) content)
      else
        [
          {
            name = lib.showOption path;
            value = serialize content;
          }
        ]
    ) (discharge value);

  ignoredOptions = [
    "home.extraBuilderCommands"
    # Reported with versions and links as packages.
    "home.packages"
  ];

  repoDefinitions =
    path: option:
    let
      # Throws when the option falls back to the default of a package removed from nixpkgs.
      evaluated = builtins.tryEval option.definitionsWithLocations;
      definitions = lib.optionals evaluated.success (
        filter (definition: hasPrefix repoRoot (toString definition.file)) evaluated.value
      );
    in
    if elem (lib.showOption path) ignoredOptions || definitions == [ ] then
      [ ]
    else if option ? valueMeta.configuration then
      collectDefinitions path option.valueMeta.configuration.options
    else
      concatMap (definition: flatten path definition.value) definitions;

  # Aliases of renamed options have no default, and warn when read.
  isDisabled =
    tree:
    isOption (tree.enable or null)
    && tree.enable ? default
    && (
      let
        enabled = builtins.tryEval tree.enable.value;
      in
      enabled.success && enabled.value == false
    );

  # Options of disabled modules have no effect, and their defaults may not even evaluate.
  collectDefinitions =
    path: tree:
    concatLists (
      mapAttrsToList (
        name: node:
        if isOption node then
          repoDefinitions (path ++ [ name ]) node
        else
          collectDefinitions (path ++ [ name ]) node
      ) (if isDisabled tree then { inherit (tree) enable; } else removeAttrs tree [ "_module" ])
    );

  # Wrappers in `home.packages` hide the versions of what they run.
  agentPackages =
    let
      cfg = config.mdarocha.llm-agents;
      agents =
        lib.optional (cfg.claude-code.enable && cfg.claude-code.package != null) cfg.claude-code.package
        ++ lib.optional cfg.copilot-cli.enable pkgs.llm-agents.copilot-cli
        ++ lib.optional cfg.cursor-agent.enable pkgs.llm-agents.cursor-agent
        ++ lib.optionals cfg.oh-my-pi.enable [
          pkgs.llm-agents.omp
          pkgs.yt-dlp
        ];
    in
    agents ++ lib.optionals (agents != [ ]) (cfg.environment.path ++ cfg.environment.extraPath);

  neovimPackages =
    let
      cfg = config.programs.nixvim;
    in
    lib.optionals cfg.enable (
      [ cfg.package ] ++ map (plugin: plugin.plugin or plugin) cfg.extraPlugins ++ cfg.extraPackagesAfter
    );

  packageInfo =
    package:
    let
      meta = package.meta or { };
      changelog = lib.head (lib.toList (meta.changelog or null));
      # Only a fallback for a missing changelog; reading `nodejs.src` warns.
      src = lib.optionalAttrs (changelog == null) (package.src or { });
    in
    {
      name = lib.removeSuffix "-wrapped" (lib.removeSuffix "-wrapper" (lib.getName package));
      value = {
        version = lib.getVersion package;
        description = meta.description or null;
        homepage = lib.head (lib.toList (meta.homepage or null));
        inherit changelog;
        repository = src.gitRepoUrl or null;
        rev = src.rev or null;
      };
    };

  lock = lib.importJSON ../../flake.lock;

  manifest = {
    inputs = mapAttrs (_: node: lock.nodes.${node}.locked) lock.nodes.${lock.root}.inputs;

    packages = lib.listToAttrs (
      filter ({ value, ... }: value.version != "") (
        map packageInfo (config.home.packages ++ agentPackages ++ neovimPackages)
      )
    );

    options = mapAttrs (_: map (option: option.value)) (
      lib.groupBy (option: option.name) (collectDefinitions [ ] options)
    );
  };
in
{
  # Without its context, the manifest doesn't keep the packages it names alive.
  home.extraBuilderCommands = ''
    ln -s ${pkgs.writeText "changelog.json" (builtins.unsafeDiscardStringContext (builtins.toJSON manifest))} $out/changelog.json
  '';
}
