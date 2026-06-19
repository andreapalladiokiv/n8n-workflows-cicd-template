# n8n workflows — CI/CD template

Version-control your [n8n](https://n8n.io) workflows in git and sync them to a
running n8n instance (local or remote) over `docker exec`. **Fork this repo per
project**, point it at your n8n, and `make export` / `make import`.

Sync is powered by [**n8n-sync**](https://github.com/andreapalladiokiv/n8n-sync),
vendored here as a git submodule at `vendor/n8n-sync`.

## What you get

- **Id-preserving** sync (the n8n CLI, not the REST API) — entity ids stay stable across instances.
- **Folder** sync (via `psql` — n8n folders have no CLI/API) mirrored as repo directories.
- **Credential-aware, cycle-safe activation** — see `vendor/n8n-sync/n8n-sync help`.
- **Clean merges** — workflows are normalized on commit (pre-commit hook + optional `mergiraf` driver), so git sees only real changes.
- **CI deploy** — push to `master` → a GitHub Action imports into your remote n8n over SSH.
- A local **n8n sandbox** via `docker compose` (stock image + Postgres).

## Quickstart

```sh
# 1. fork/clone, then pull the submodule + set up hooks + .env (generated key)
make setup

# 2. edit .env  ->  N8N_CONTAINER, N8N_API_KEY, (N8N_REMOTE_DOCKER_HOST)

# 3. local sandbox
make up                    # n8n at http://localhost:5678  (+ Postgres)

# 4. build workflows in the UI, then version-control them:
make export                # n8n -> ./workflows/ (normalized) — commit it
make import                # ./workflows/ -> n8n
make import-remote         # ...into N8N_REMOTE_DOCKER_HOST (over SSH)
```

`make help` lists all commands. Core: `setup`, `up`/`down`/`restart`/`logs`,
`export`/`import`, `export-remote`/`import-remote`, `pull` (safe `git pull` +
3-way merge + re-import), `normalize`.

## Scope

`workflow-ids.json` (`{"workflows":[{ "id", "name" }]}`) limits which workflows
this repo manages. Empty = all — a safety check refuses to mirror an entire
**remote** instance when the scope is empty.

## CI deploy (GitHub Actions)

`.github/workflows/deploy.yml` imports into your remote n8n on push to `master`
(checkout uses `submodules: true` to pull `vendor/n8n-sync`). Set in repo Settings:

| kind | name | value |
|---|---|---|
| secret | `SSH_KEY` | private deploy key authorized on the remote host |
| secret | `SSH_KNOWN_HOSTS` | `ssh-keyscan` of the remote host |
| secret | `N8N_API_KEY` | the remote n8n's public API key (live activation) |
| var | `N8N_REMOTE_SSH` | `user@host` of the remote Docker daemon |
| var | `N8N_CONTAINER` | n8n container name on the remote |

`.github/workflows/validate.yml` checks every PR: valid JSON, no duplicate ids,
files normalized.

`.github/workflows/sync-scope.yml` — when a **PR** changes `workflow-ids.json`
(add ids you want to manage), it exports those workflows from the remote n8n and
**appends a commit with the pulled definitions to the same PR**. Review scope +
workflows together, then merge. Same secrets/vars as deploy.

## Layout

```
docker-compose.yml      local n8n sandbox (stock image + Postgres)
.env.example            config template (copied to .env by `make setup`)
Makefile                commands (WSL-aware on Windows)
workflows/              ← versioned workflow JSON (one per workflow, by id) + folders.json
workflow-ids.json       ← scope: ids this repo manages (empty = all)
vendor/n8n-sync/        the sync utility (git submodule → andreapalladiokiv/n8n-sync)
bin/setup.sh            one-time dev setup (submodule init, hooks, .env, mergiraf)
.githooks/              pre-commit normalize; post-merge/rewrite reminders
.github/workflows/      deploy (push → remote), validate (PRs), sync-scope (scope change → PR)
```

## Requirements

`bash` 4+, `jq`, `docker`, and `git`. `jq` is host-side only — the n8n container
needs nothing extra. See [`vendor/n8n-sync`](https://github.com/andreapalladiokiv/n8n-sync)
for the full command reference and the activation model.
