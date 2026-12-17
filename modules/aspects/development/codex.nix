{
  osConfig,
  lib,
  pkgs,
  ...
}:

{
  programs.codex = {
    enable = true;
    mutableSettings = true;

    # New cargo setup hooks require system AWS-LC, but codex only supplies
    # OpenSSL. Build the crate's bundled, matching AWS-LC after that hook.
    package =
      if lib.versionAtLeast pkgs.codex.version "0.167.0" then
        pkgs.codex.overrideAttrs (old: {
          preBuild = (old.preBuild or "") + ''
            export AWS_LC_SYS_USE_SYSTEM=0
          '';
        })
      else
        pkgs.codex;

    settings = {
      model = "gpt-6.1-terra";
      model_reasoning_effort = "medium";

      agents = {
        max_concurrent_threads_per_session = 16;
        default_subagent_reasoning_effort = "medium";
      };

      approval_policy = "on-request";
      approvals_reviewer = "auto_review";
      sandbox_mode = "workspace-write";

      web_search = "cached";

      sandbox_workspace_write = {
        network_access = false;
      };

      projects = {
        "${osConfig.pino.user.home}/Projects/prog/evalution" = {
          trust_level = "trusted";
        };

        "${osConfig.pino.user.home}/prog/nvim-config" = {
          trust_level = "trusted";
        };

        ${osConfig.pino.configDir} = {
          trust_level = "trusted";
        };
      };
    };

    context = ''
      # Global Codex instructions

      - Inspect relevant files before editing.
      - Prefer small, focused changes.
      - Preserve existing architecture and code style.
      - Do not modify unrelated files.
      - Do not discard existing user changes.
      - Check git diff before finishing.
      - Do not commit or push unless explicitly requested.
      - Ask before destructive operations.
      - Never print, copy, or commit secrets.

      For C and C++:
      - Be explicit about ownership, lifetime, signedness, and conversions.
      - Follow existing project conventions.
      - Avoid unnecessary abstractions and allocations.

      For Linux, Embedded, and Android:
      - Consider cross-compilation.
      - Distinguish userspace, kernel, firmware, HAL, and framework behavior.
      - For Android, consider Soong, init, SELinux, Binder, permissions, and API level.
      - Never weaken SELinux as a final solution.
    '';

    rules = {
      git = ''
        prefix_rule(
          pattern = ["git", "push"],
          decision = "prompt",
          justification = "Pushing changes requires explicit confirmation.",
        )

        prefix_rule(
          pattern = ["git", "reset", "--hard"],
          decision = "forbidden",
          justification = "Avoid destroying uncommitted work.",
        )

        prefix_rule(
          pattern = ["git", "clean"],
          decision = "forbidden",
          justification = "Avoid deleting untracked files.",
        )
      '';
    };
  };
}
