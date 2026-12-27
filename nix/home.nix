{
  config,
  pkgs,
  lib,
  username,
  profile,
  llmAgentsPkgs,
  herdrPkg,
  ...
}: let
  # Platform-agnostic paths
  homeDir =
    if pkgs.stdenv.hostPlatform.isDarwin
    then "/Users/${username}"
    else "/home/${username}";
  ghqRoot = "${homeDir}/ghq";
  dotfilesDir = "${ghqRoot}/github.com/v01d42/dotfiles";

  # Direct symlink (not via Nix store)
  symlink = config.lib.file.mkOutOfStoreSymlink;

  # Third-party Claude Code skills, frozen at a rev. `path` is the skill
  # directory inside the repository. Update by replacing rev and hash
  # (`nix run nixpkgs#nurl -- <repo-url> <rev>`).
  externalSkills = {
    ponytail = {
      src = pkgs.fetchFromGitHub {
        owner = "DietrichGebert";
        repo = "ponytail";
        rev = "1d95ff7d39de12d87014ea40d4e22201bddc501b"; # v4.10.0
        hash = "sha256-PES5XrSYx0VBXWVHEDRykGy0SAmJfV/luzy8Gfg0aAQ=";
      };
      path = "skills/ponytail";
    };
    i-have-adhd = {
      src = pkgs.fetchFromGitHub {
        owner = "ayghri";
        repo = "i-have-adhd";
        rev = "839872f9d1cd634fed642b4589ce7226199cc15f";
        hash = "sha256-UExi0k71MOtLwqVaFRGhgvqq6+jxwbQxZZVZxceHGrw=";
      };
      path = "skills/i-have-adhd";
    };
    grilling = {
      src = pkgs.fetchFromGitHub {
        owner = "mattpocock";
        repo = "skills";
        rev = "d81f3a183412e71a5b1e84ca21bc1a35eea03a60";
        hash = "sha256-zQ/wVrcHjIC+UjP4nDw3HARMqZd6LIDFmHKlp8AADYI=";
      };
      path = "skills/productivity/grilling";
    };
    yomiyasu = {
      src = pkgs.fetchFromGitHub {
        owner = "nanaism";
        repo = "yomiyasu";
        rev = "5477b4b9da5a08efce256abb1bb64174315fe78e"; # v3.5.0
        hash = "sha256-4MHI92PN501wqQpDaZ68qMymjU1aP5G25Dz4OfRyDtA=";
      };
      path = "skills/yomiyasu";
    };
    skill-creator = {
      src = pkgs.fetchFromGitHub {
        owner = "anthropics";
        repo = "skills";
        rev = "c82f95bc9d46711013adb11f692bcd915f559ce0";
        hash = "sha256-nRGOpLtU+chTbXIm5j9nKTLWFhGz4I16NF3f0GAZibU=";
      };
      path = "skills/skill-creator";
    };
    # A whole plugin (poteto-mode and the skills and agents it depends on), not
    # a single skill. Claude Code loads it as pstack@skills-dir, so its skills
    # are namespaced: /pstack:poteto-mode.
    pstack = {
      src = pkgs.fetchFromGitHub {
        owner = "cursor";
        repo = "plugins";
        rev = "3f7f415a493a0d5d42c8a178469f0146e8e7f6a1"; # pstack v0.15.51
        hash = "sha256-+RaJW4cvR+7SvZq0uh+faBudr1VOwdbv0gTsxJz2e3o=";
      };
      path = "harness/pstack/claude-code";
    };
  };

  # Own skills, discovered from the repository. "synced" is what Claude Code
  # writes into ~/.claude/skills itself.
  ownSkills =
    lib.subtractLists
    (builtins.attrNames externalSkills ++ ["synced"])
    (builtins.attrNames
      (lib.filterAttrs (_: type: type == "directory")
        (builtins.readDir ../config/claude/skills)));
in {
  imports = [
    ./modules/editorconfig.nix
    ./modules/efm-langserver.nix
    ./modules/git.nix
  ];
  home = {
    # User info
    inherit username;
    homeDirectory = lib.mkForce homeDir;

    # Home Manager state version.
    # You should not change this value, even if you update Home Manager. If you do
    # want to update the value, then make sure to first check the Home Manager
    # release notes.
    stateVersion = "25.11";

    sessionPath = [
      "${homeDir}/.local/bin"
      "${dotfilesDir}/bin"
    ];

    # User packages
    packages =
      lib.optionals pkgs.stdenv.hostPlatform.isLinux [
        pkgs.zsh
      ]
      ++ [
        # Version Manager
        pkgs.gh
        pkgs.ghq
        pkgs.lazygit

        # Search
        pkgs.fd
        pkgs.fzf

        # File viewers
        pkgs.jq

        # System
        pkgs.unzip
        pkgs.wget

        # Cloud & Infrastructure
        pkgs.awscli2
        pkgs.aws-vault
        pkgs.gnupg
        pkgs.pass
        pkgs.pinentry-curses
        pkgs.tenv

        # Language Runtimes
        pkgs.deno
        pkgs.go
        pkgs.nodejs
        pkgs.python3
        pkgs.uv

        # Linters & Formatters
        pkgs.alejandra
        pkgs.efm-langserver

        # LSP

        # Editor
        pkgs.neovim
        pkgs.vim

        # Build tools
        pkgs.cmake
        pkgs.gcc
        pkgs.gnumake

        # containers
        pkgs.docker

        # k8s packages
        pkgs.kubectl
        pkgs.kind
        pkgs.kubernetes-helm
        pkgs.helmfile
      ]
      # AI coding agent
      ++ [
        pkgs.claude-code
        herdrPkg
        llmAgentsPkgs.ccusage
        # llmAgentsPkgs.copilot-cli
        # llmAgentsPkgs.gemini-cli  # TODO: hash mismatch in upstream
      ]
      # Profile-specific packages
      ++ lib.optionals (profile == "1") [
        llmAgentsPkgs.codex
      ]
      ++ lib.optionals (profile == "2") [
        pkgs.glab
      ];
    file =
      {
        # Individual file, not the whole ".claude/hooks" dir: herdr owns that
        # directory and writes its own hook script into it directly.
        ".claude/hooks/lint-ai-words.sh".source = symlink "${dotfilesDir}/config/claude/hooks/lint-ai-words.sh";
        ".codex/config.toml".source = symlink "${dotfilesDir}/config/codex/config.toml";
      }
      # One entry per skill, not the whole ".claude/skills" dir: Claude Code
      # syncs Anthropic-managed skills into it, and the Nix store holds the
      # third-party ones.
      // lib.listToAttrs (map (name: {
          name = ".claude/skills/${name}";
          value.source = symlink "${dotfilesDir}/config/claude/skills/${name}";
        })
        ownSkills)
      // lib.mapAttrs' (name: skill:
        lib.nameValuePair ".claude/skills/${name}" {
          source = "${skill.src}/${skill.path}";
        })
      externalSkills;
  };

  xdg.configFile = {
    "nvim".source = symlink "${dotfilesDir}/config/nvim";
    # "skk".source = symlink "${dotfilesDir}/config/skk";
    # "tmux".source = symlink "${dotfilesDir}/config/tmux";
    "vim".source = symlink "${dotfilesDir}/config/vim";
    "zeno".source = symlink "${dotfilesDir}/config/zeno";
    "zsh".source = symlink "${dotfilesDir}/config/zsh";
  };

  programs = {
    # Let Home Manager manage itself
    home-manager.enable = true;

    # direnv (auto-activate devShell when cd into project)
    # Note: zsh hook is handled by zinit turbo mode for faster startup
    direnv = {
      enable = true;
      nix-direnv.enable = true;
      enableZshIntegration = false; # Handled by zinit turbo
    };

    # zsh (managed by home-manager)
    zsh = {
      enable = true;
      enableCompletion = false; # Handled by zinit turbo mode

      # Environment variables
      sessionVariables = {
        # CLAUDE_CONFIG_DIR = "${dotfilesDir}/config/claude";
        AWS_SESSION_TOKEN_TTL = "3h";
        AWS_VAULT_BACKEND = "pass";
        AWS_VAULT_PASS_PREFIX = "aws-vault";
        DENO_NO_PROMPT = "1";
        DENO_NO_UPDATE_CHECK = "1";
        EDITOR = "vim";
        # FZF_DEFAULT_OPTS = "--reverse --bind 'ctrl-y:accept'";
        NVIM_APPNAME = "nvim";
        TZ = "Asia/Tokyo";
        VISUAL = "vim";
        XDG_CACHE_HOME = "$HOME/.cache";
        XDG_CONFIG_HOME = "$HOME/.config";
      };

      # History
      history = {
        extended = true;
        ignoreAllDups = true;
        ignoreDups = true;
        ignoreSpace = true;
        path = "$HOME/.zsh_history";
        save = 1000000;
        share = true;
        size = 1000000;
      };

      # ~/.zshenv additions (dynamic processing)
      # NOTE: ''${VAR} escapes to ${VAR} in shell (prevents nix interpolation)
      envExtra = ''
        # Nix PATH recovery (in case macOS update overwrites /etc/zshenv)
        if [ -z "''${__NIX_DARWIN_SET_ENVIRONMENT_DONE-}" ]; then
          if [ -e '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh' ]; then
            . '/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh'
          fi
        fi

        # Home-manager session variables (standalone HM without nix-darwin, Linux only)
        if [ -f "/etc/profiles/per-user/''${USER}/etc/profile.d/hm-session-vars.sh" ]; then
          source "/etc/profiles/per-user/''${USER}/etc/profile.d/hm-session-vars.sh"
        fi

        # Workaround for https://github.com/NixOS/nixpkgs/issues/550181: jsr:@db/sqlite
        # dlopen()s libsqlite3.so, conflicting with deno's own linked copy unless pinned.
        # Exported here rather than via sessionVariables: that block is skipped whenever
        # __HM_ZSH_SESS_VARS_SOURCED is inherited from a long-lived parent (Orca relay,
        # herdr daemon), which leaves a stale store path behind after a nixpkgs bump and
        # segfaults every deno process that touches sqlite (e.g. zeno.zsh's server).
        export DENO_SQLITE_PATH="${pkgs.sqlite.out}/lib/libsqlite3.so"

        # locale
        if locale -a 2>/dev/null | grep -q "en_US.UTF-8"; then
          export LC_ALL=en_US.UTF-8
        else
          export LC_ALL=C.UTF-8
        fi

        # PATH deduplication (prevents duplicates in nested shells, e.g. tmux)
        typeset -U path PATH

        # Linux snap
        if [[ -d /snap/bin ]]; then
          export PATH="''${PATH}":/snap/bin
        fi

        # Homebrew PATH (macOS only)
        if [[ -d /opt/homebrew ]]; then
          export PATH=/opt/homebrew/bin:"''${PATH}"
        fi

        # Local config
        if [[ -f ~/.zshenv.local ]]; then
          source ~/.zshenv.local
        fi
      '';

      # ~/.zshrc additions
      initContent = ''
        # Keep GPG pinentry attached to the current terminal for pass/aws-vault.
        export GPG_TTY="$TTY"
        gpg-connect-agent updatestartuptty /bye >/dev/null 2>&1

        # Disable Ctrl-D to exit
        setopt IGNORE_EOF

        # History options (values are set by home-manager)
        setopt append_history
        setopt hist_fcntl_lock
        setopt hist_reduce_blanks
        setopt hist_save_no_dups

        # Source modular configs
        source ${dotfilesDir}/config/zsh/keybind.zsh
        source ${dotfilesDir}/config/zsh/zinit.zsh
        source ${dotfilesDir}/config/zsh/prompt.zsh

        # Local config
        if [[ -f ~/.zshrc.local ]]; then
          source ~/.zshrc.local
        fi
      '';
    };
  };

  # Run `home-manager switch` periodically via a systemd user timer.
  # It applies whatever is checked out in dotfilesDir. flake.lock is updated by
  # CI, so neither `git pull` nor `nix flake update` runs here.
  services.home-manager.autoUpgrade = {
    enable = pkgs.stdenv.hostPlatform.isLinux;
    frequency = "*-*-* 06:00:00 Asia/Tokyo";
    useFlake = true;
    flakeUrl = "${dotfilesDir}#ubuntu-${profile}";
    flags = ["--impure"]; # flake.nix reads $USER
  };

  home.activation = let
    npm = "${pkgs.nodejs}/bin/npm";
    npmPrefix = "${homeDir}/.local";
    ghq = "${pkgs.ghq}/bin/ghq";
    git = "${pkgs.git}/bin/git";
    fd = "${pkgs.fd}/bin/fd";
    jq = "${pkgs.jq}/bin/jq";
    ghqListEssential = "${dotfilesDir}/nix/ghq-list-essential.txt";
    tpmDir = "${dotfilesDir}/config/tmux/plugins/tpm";
  in {
    # Claude Code rewrites ~/.claude/settings.json at runtime, so it can't be
    # a symlink like .claude/skills. Upsert just our hook entry (matched by
    # command substring), leaving everything else untouched.
    syncClaudeHooks = lib.hm.dag.entryAfter ["writeBoundary"] ''
      settings="${homeDir}/.claude/settings.json"
      hookEntry="${dotfilesDir}/config/claude/hooks/lint-ai-words.hook.json"
      if [ -f "$hookEntry" ]; then
        [ -f "$settings" ] || echo '{}' > "$settings"
        tmp="$(${pkgs.coreutils}/bin/mktemp)"
        ${jq} --argjson entry "$(${jq} -c . "$hookEntry")" '
          .hooks.PostToolUse = ((.hooks.PostToolUse // []) | map(select(((.hooks[0].command // "") | contains("lint-ai-words.sh")) | not))) + [$entry]
        ' "$settings" > "$tmp"
        ${pkgs.coreutils}/bin/cat "$tmp" > "$settings"
        ${pkgs.coreutils}/bin/rm -f "$tmp"
      fi
    '';

    # 0. Clean temporary files (node caches for security)
    cleanTemporaryFiles = lib.hm.dag.entryAfter ["writeBoundary"] ''
      echo "Cleaning temporary files..."
      # Node.js caches
      rm -rf "${homeDir}/.npm"
      ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ''
        rm -rf "${homeDir}/Library/Caches/deno"
        ${fd} ".DS_Store" ${ghqRoot} --hidden --no-ignore | xargs rm -f || true
        /usr/bin/xattr -rc ${ghqRoot} || true
      ''}
    '';

    # 1. Clone essential repositories (ghq-get-essential)
    # Note: ghq requires git in PATH
    ghqGetEssential = lib.hm.dag.entryAfter ["writeBoundary"] ''
      export PATH="${pkgs.git}/bin:$PATH"
      if [ -f "${ghqListEssential}" ]; then
        echo "Cloning essential repositories..."
        ${ghq} get -p < "${ghqListEssential}" || true
      fi
    '';

    # 3. Install/update npm packages (after safe-chain, so they get scanned)
    installNpmPackages = lib.hm.dag.entryAfter ["writeBoundary"] ''
      export PATH="${npmPrefix}/bin:${pkgs.nodejs}/bin:$PATH"
      # AI tools moved to Nix: claude-code, ccusage, codex, copilot, gemini-cli
      NPM_PACKAGES=(
        "@devcontainers/cli"
        "vde-layout"
        "textlint"
        "textlint-rule-preset-ai-words-ja"
        ${lib.optionalString (profile == "2") ''"@pnp/cli-microsoft365"''}
      )

      # Install missing packages
      for pkg in "''${NPM_PACKAGES[@]}"; do
        if ! ${npm} --prefix ${npmPrefix} list -g --depth=0 "$pkg" >/dev/null 2>&1; then
          echo "Installing $pkg..."
          ${npm} --prefix ${npmPrefix} install -g "$pkg"
        fi
      done

      # Update outdated packages in one batch
      outdated=$(${npm} --prefix ${npmPrefix} outdated -g --parseable --depth=0 2>/dev/null | cut -d: -f4 || true)
      if [ -n "$outdated" ]; then
        echo "Updating outdated packages: $outdated"
        echo "$outdated" | xargs ${npm} --prefix ${npmPrefix} install -g
      fi
    '';
  };
}
