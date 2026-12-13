# clean-room-release

**Catch the release bugs AI coding agents leave behind, before your users do. Plain bash, no AI tokens.**

AI agents ship code fast, but three things tend to slip through:

1. **"Works on the test server."** The agent installed a package or edited a file by hand on the test machine, so the build only works there.
2. **Slow, expensive re-testing.** Asking the AI to smoke-test every build burns tokens and hours.
3. **Leaked secrets.** An API or SSH key ends up in a commit.

This repo is a small, copy-paste setup for all three:

| File | What it does |
|---|---|
| `clean-room.sh` | Builds a fresh container from **only what is in git**, installs only the **declared** packages, installs your project, starts it and checks it answers. With a previous git ref it also checks that **upgrading leaves no stale files** and that **uninstall leaves nothing behind**. Same command locally and in CI. |
| `scripts/smoke.sh` | The scripted check that runs inside the container. Deterministic, takes about a minute, uses no AI. |
| `scripts/drift-report.sh` | Run it on a test machine: it lists what was changed by hand (packages, `/usr/local`, `/opt`, systemd units, recently edited `/etc` files), i.e. what still has to go into the repo. Read-only. |
| `.github/workflows/release-guard.yml` | CI: gitleaks secret scan + clean room on every push and PR. |
| `.pre-commit-config.yaml` | Blocks commits containing secrets, before they reach git. |
| `AGENTS.md` | Rules for your coding agents: every change in a commit, every dependency declared, "done" means the clean room is green. |

## Try it (2 minutes, needs Docker)

```bash
./clean-room.sh     # the example app: PASS
./demo.sh           # 3 scenarios: all declared (PASS), undeclared dependency (FAIL), stale file after upgrade (FAIL)
```

What a failure looks like (scenario 2, a dependency installed on the dev machine but never declared):

```text
==> Fresh install
ok: fresh install: 2 files in /opt/example-app
--- service output (last 30 lines) ---
Traceback (most recent call last):
  File "/opt/example-app/server.py", line 6, in <module>
    import yaml  # works only if python3-yaml is declared in packages.txt
    ^^^^^^^^^^^
ModuleNotFoundError: No module named 'yaml'
---
FAIL: fresh install: service exited before answering (often a dependency missing from example/packages.txt)
```

## Use it in your repo

1. Copy `clean-room.sh`, `scripts/` and `.github/workflows/release-guard.yml` into your repo (delete the `self-test` job).
2. Add a `release-guard.conf` (start from the one here). It sets: base image, packages file, install/uninstall commands, install directory, start command, health port and optional HTTP path.
3. Run `./clean-room.sh . HEAD~1` locally, then push.
4. Optional: `pip install pre-commit && pre-commit install` for the secret check on every commit, and copy `AGENTS.md` for your agents.

On a test machine that has drifted:

```bash
./scripts/drift-report.sh --save-baseline clean.txt              # once, on a clean image
./scripts/drift-report.sh --baseline clean.txt --days 30         # on the test machine
```

## Limits

- Debian/Ubuntu-based images only (it uses apt).
- A container has no systemd, GPU or kernel modules. For services that need them, run `scripts/smoke.sh` on a disposable VM or a self-hosted runner instead; the checks are the same.
- The health check is "port open" or "HTTP 200". It catches broken builds and installs, not wrong behaviour; keep your real tests.

## License

MIT
