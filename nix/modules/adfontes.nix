# adfontes: personal knowledge base (`adf` CLI and MCP server).
# The repository is private, so it can't be a flake input: CI has no access to
# it. Build from the ghq clone instead, and skip everything when it is absent.
# `adf` needs the clone at runtime anyway, since the articles live there.
# Enabled only for profile "1" (ubuntu-1).
{
  config,
  pkgs,
  lib,
  profile,
  ...
}: let
  adfontesDir = "${config.home.homeDirectory}/ghq/github.com/v01d42/adfontes";
  packageFile = /. + "${adfontesDir}/package.nix";
  jq = "${pkgs.jq}/bin/jq";
  mcpEntry = builtins.toJSON {
    type = "stdio";
    command = "adf";
    args = ["mcp"];
    env.ADF_ROOT = adfontesDir;
  };
in
  lib.mkIf (profile == "1" && builtins.pathExists packageFile) {
    home.packages = [(pkgs.callPackage packageFile {})];

    programs.zsh.sessionVariables.ADF_ROOT = adfontesDir;

    # Claude Code rewrites ~/.claude.json at runtime, so it can't be a symlink.
    # Upsert just our MCP server, and only write when it actually differs.
    home.activation.syncClaudeMcpAdfontes = lib.hm.dag.entryAfter ["writeBoundary"] ''
      claudeJson="${config.home.homeDirectory}/.claude.json"
      entry=${lib.escapeShellArg mcpEntry}
      if [ -f "$claudeJson" ] && ! ${jq} -e --argjson entry "$entry" '.mcpServers.adfontes == $entry' "$claudeJson" >/dev/null; then
        tmp="$(${pkgs.coreutils}/bin/mktemp)"
        if ${jq} --argjson entry "$entry" '.mcpServers.adfontes = $entry' "$claudeJson" > "$tmp"; then
          run ${pkgs.coreutils}/bin/cp "$tmp" "$claudeJson"
        fi
        ${pkgs.coreutils}/bin/rm -f "$tmp"
      fi
    '';
  }
