# Pino NixOS agent guide

## Communication

- Answer in Russian, including reports and reviews. Keep it concise and practical.
- Use English for repository documentation, code comments and CLI help.
- Make reasonable assumptions; ask only when missing information blocks work.
- Use an available user-input tool for questions; never treat silence or a default selection as consent.

## Repository layout

- Start with `hosts/<host>/default.nix` for the Den user, aspect selection and imports. Keep machine settings in `configuration.nix`, disk layout and mount permissions in `storage.nix`, and large host-specific declarations in sibling files.
- Trace shared defaults and aspect dependencies through `modules/aspects/default.nix`. Den defines hostnames and accounts. If adding a second user, explicitly select the administrator with `pino.user.name`.
- Keep shared system policy in `modules/core/`. Put feature code in its owning aspect and its Shell or Python helpers in that aspect's `scripts/` directory. Keep package helpers beside their definitions in `pkgs/`.
- Register runtime commands under `pino.subcommands`. Help and Fish completions come from the registry. Shared handlers live in `modules/pino/{os,data,provision,host}/`. Keep installation and disk preparation in `install/`.
- See `README.md` for the file map and recovery procedures. Update it when paths, commands or workflows change.

## Working style

- Inspect before editing, preserve unrelated changes and follow project style.
- When searching for skills, follow symlinks (for example, use `rg --follow`) before concluding a skill is absent.
- Explain project-facing changes for the future reader: what changes and why. Keep material limitations visible; omit routine implementation history.
- Prefer small changes. Preserve existing CLI names, backup layouts and host behavior unless the task calls for changing them.
- Format edited Nix, Shell and Python files with `nix fmt -- <paths>`. Keep unrelated formatting out of focused changes.
- For nontrivial work, agree on testable milestones and maintain a compact plan and review context in the workspace.
- Follow the user's validation instructions. Do not add or run tests unless asked. Ask before expensive checks unless already authorized.
- Check `git diff` and `git diff --check` before finishing. Verify that new files referenced by the Git flake are visible to Git.
- For Nix changes, prefer targeted offline evaluation of affected hosts. Report evaluation, builds and activation separately, including what remains unverified.

## Safety

- Keep desktop sudo available through `wheel`. Keep Nix daemon trust restricted to root. Preserve SSH key access and the existing server sudo policy.
- Never print, copy or commit secrets. Keep private payloads out of Nix expressions, the Nix store and logs.
- A source edit does not authorize system activation, service restarts, disk operations, provisioning or changes to live backups. Both `pino os rebuild` and `pino os rebuild-test` activate a configuration.
- Do not access secrets or credentials without explicit authorization. Sending messages, destructive actions, installation, commits, pushes and publication require explicit authorization. Follow user and repository rules.
- Use web and browser tools when appropriate, subject to the user's task permissions.

## Agents

- Do not delegate routine tasks unless the user asks or an explicitly invoked workflow skill requires it. Respect the runtime's actual agent and concurrency limits; configuration cannot raise them.
