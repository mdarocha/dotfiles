final: prev: {
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (pyFinal: pyPrev: {
      jupyter_kernel_gateway = pyFinal.callPackage ./jupyter-kernel-gateway.nix { };

      # Its tests need PyTables 3.11.1, whose own tests fail with c-blosc2 3.9.
      # The import check needs pandas, which is only a test dependency.
      pandas-stubs = pyPrev.pandas-stubs.overridePythonAttrs {
        doCheck = false;
        pythonImportsCheck = [ ];
      };
    })
  ];

  # devenv's Nix 2.35 doesn't build against libgit2 2.0: https://github.com/NixOS/nixpkgs/issues/606560
  devenv = prev.devenv.override {
    nixVersions = prev.nixVersions // {
      nixComponents_git = prev.nixVersions.nixComponents_git.overrideScope (
        _: _: { inherit (final) libgit2; }
      );
    };
  };

  zsh-history-substring-search = prev.zsh-history-substring-search.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      (final.writeText "history-search-preserve-highlights.patch" ''
        --- a/zsh-history-substring-search.zsh
        +++ b/zsh-history-substring-search.zsh
        @@ -115,10 +115,12 @@
           #
        -  # Dummy implementation of _zsh_highlight() that
        -  # simply removes any existing highlights when the
        -  # user inserts printable characters into $BUFFER.
        +  # On Zsh 5.9, keep other plugins' highlights when removing query highlights.
           #
           _zsh_highlight() {
             if [[ $KEYS == [[:print:]] ]]; then
        -      region_highlight=()
        +      if [[ $_history_substring_search_zsh_5_9 -eq 1 ]]; then
        +        region_highlight=( "''${(@)region_highlight:#*memo=history-substring-search*}" )
        +      else
        +        region_highlight=()
        +      fi
             fi
           }
         
      '')
    ];
  });

  # Neovim runs in a terminal, so its "Neovim wrapper" launcher entry is clutter.
  wrapNeovimUnstable =
    neovim: args:
    (prev.wrapNeovimUnstable neovim args).overrideAttrs (old: {
      postBuild = old.postBuild + ''
        rm -r $out/share/applications
      '';
    });
}
