# n8n workflows — CI/CD template

Version-control your [n8n](https://n8n.io) workflows in git and sync them to a running
n8n instance (local or remote). **Fork this repo per project**, point it at your n8n,
and `make export` / `make import`.

Sync is powered by [**n8n-sync**](https://github.com/andreapalladiokiv/n8n-sync) (the
TypeScript engine), installed from **GitHub Packages** as the npm package
`@andreapalladiokiv/n8n-sync` — no git submodule.

## What you get

- **Id-preserving** sync (the n8n CLI, not the REST API) — entity ids stay stable across instances.
- **Folder** sync mirrored as repo directories (+ `folders.json`).
- **Credential-aware, cycle-safe activation**.
- **Realtime UI→repo sync** — save a workflow in the n8n UI and the local sandbox exports it to `./workflows/` automatically (no `make export` needed while developing).
- **Clean merges** — workflows are normalized on commit (pre-commit hook + optional `mergiraf` driver), so git sees only real changes.
- **CI deploy** — push to `master` → a GitHub Action imports into your n8n; an optional gated `stage` promotion.
- A local **n8n sandbox** via `docker compose` (stock image + Postgres).

The engine runs **INSIDE the n8n container, IN-PROCESS**: n8n-sync 2.x ships its whole
`dist/`, and `preload.cjs` (loaded via `NODE_OPTIONS`) registers `n8n n8n-sync:*` commands
into n8n's own CLI. Those commands reuse n8n's OWN DataSource + ImportService — no
standalone bundle, no `pg`, no REST, no `jq`. Locally, `bin/n8n-sync` copies the dist into
the container and `docker exec`s it; CI does the same over SSH. `normalize` is pure and
runs on the host.

## Quickstart

```sh
# 1. hooks + .env (generated key) + install n8n-sync from GitHub Packages.
#    First run prompts for a PAT (read:packages) if one isn't already set/saved
#    (see "GitHub Packages auth") — paste one, or export NODE_AUTH_TOKEN beforehand.
make setup

# 2. edit .env  ->  N8N_CONTAINER, N8N_PROJECT_ID, (N8N_REMOTE_DOCKER_HOST)

# 3. local sandbox
make up                    # n8n at http://localhost:5678  (+ Postgres)

# 4. build workflows in the UI — they export to ./workflows/ automatically (realtime
#    hook). Or run it by hand, then version-control them:
make export                # n8n -> ./workflows/ (normalized) — commit it
make import                # ./workflows/ -> n8n
make import-remote         # ...into N8N_REMOTE_DOCKER_HOST (over SSH)
```

`make help` lists all commands. Core: `setup`, `install`, `up`/`down`/`restart`/`logs`,
`export`/`import`, `export-remote`/`import-remote`, `pull` (safe `git pull` + 3-way merge
+ re-import), `normalize`, `projects`, `creds-load`/`creds-export` (share local test
credentials via PrivateBin).

## GitHub Packages auth

`@andreapalladiokiv/n8n-sync` is published to GitHub Packages. The package (and repo) is
public, but GitHub Packages still requires a token to install from it — unlike the
Container registry, it has no anonymous-access exception for public packages. Any GitHub
account's own PAT with the `read:packages` scope works; you don't need to be a
collaborator on the repo. The repo `.npmrc` points the `@andreapalladiokiv` scope at
`npm.pkg.github.com` and reads the token from `NODE_AUTH_TOKEN`:

- **Local:** `bin/setup.sh` (`make setup`) prompts for a PAT interactively when one isn't
  already in `NODE_AUTH_TOKEN` or `~/.npmrc`, and saves it to `~/.npmrc` so later installs
  — in this repo or any other using the scope — don't ask again. To skip the prompt,
  `export NODE_AUTH_TOKEN=<PAT with read:packages>` before running.
- **CI:** add a repo secret `GH_PACKAGES_TOKEN` (a PAT with `read:packages`); the workflows pass it as `NODE_AUTH_TOKEN`.

## Scope

`workflow-ids.json` (`{"workflows":[{ "id", "name" }]}`) limits which workflows this repo
manages. Empty = all — a safety check refuses to mirror an entire **remote** instance
when the scope is empty.

## CI (GitHub Actions)

| workflow | trigger | does |
|---|---|---|
| `deploy.yml` | push to `master` (workflows/scope/deps change) | install n8n-sync, scp the dist to the host, `docker exec` an in-process import |
| `deploy-stage.yml` | manual (`workflow_dispatch`), gated by the `stage` environment | same import, against a separate STAGE host/container/project |
| `validate.yml` | every PR / push to `master` | valid JSON, no duplicate ids, files normalized |
| `sync-scope.yml` | push to a branch changing `workflow-ids.json` | export the scoped workflows from n8n, append a normalized commit to the branch |

Secrets/vars (repo Settings):

| kind | name | value |
|---|---|---|
| secret | `SSH_KEY` | private deploy key authorized on the remote host |
| secret | `GH_PACKAGES_TOKEN` | PAT with `read:packages` (to install the engine) |
| var | `N8N_REMOTE_SSH` | `user@host` of the remote n8n host |
| var | `N8N_CONTAINER` | n8n container name on the remote |
| var | `N8N_PROJECT_ID` | (optional) project that owns imported workflows |
| var | `SSH_USER` | (optional) ssh user on the remote host, defaults to `root` |

`stage` promotion (`deploy-stage.yml`) reads the same var/secret names, but scoped to a
`stage` GitHub Environment (repo Settings → Environments → `stage`) so they can point at a
different host and, optionally, require a reviewer approval before running.

## Layout

```
docker-compose.yml      local n8n sandbox (stock image + Postgres, realtime export hook)
.env.example            config template (copied to .env by `make setup`)
package.json / .npmrc   n8n-sync dependency (GitHub Packages) + scope/registry
Makefile                commands (WSL-aware on Windows)
bin/n8n-sync            local/remote runner: normalize on host, export/import in-process
bin/setup.sh            one-time dev setup (hooks, .env, npm install, mergiraf)
workflows/              ← versioned workflow JSON (one per workflow, by id) + folders.json
workflow-ids.json       ← scope: ids this repo manages (empty = all)
.githooks/              pre-commit normalize; post-merge/rewrite auto-import
.github/workflows/      deploy + deploy-stage + validate + sync-scope
```

## Requirements

`node`, `docker`, and `git` (`bash` 4+ for the helper/hooks). No `jq` — JSON
canonicalization is done by the n8n-sync engine. See
[`@andreapalladiokiv/n8n-sync`](https://github.com/andreapalladiokiv/n8n-sync) for the
full command reference and the activation model.
