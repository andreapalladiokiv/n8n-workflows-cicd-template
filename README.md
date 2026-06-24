# n8n workflows — CI/CD template

Version-control your [n8n](https://n8n.io) workflows in git and sync them to a running
n8n instance (local or remote). **Fork this repo per project**, point it at your n8n,
and `make export` / `make import`.

Sync is powered by [**n8n-sync**](https://github.com/andreapalladiokiv/n8n-sync) (the
TypeScript engine), installed from **GitHub Packages** as the npm package
`@andreapalladiokiv/n8n-sync` — no git submodule.

## What you get

- **Id-preserving** sync (the n8n CLI, not the REST API) — entity ids stay stable across instances.
- **Folder** sync (raw SQL run inside the n8n container via `pg` — n8n folders have no CLI/API) mirrored as repo directories.
- **Credential-aware, cycle-safe activation**.
- **Clean merges** — workflows are normalized on commit (pre-commit hook + optional `mergiraf` driver), so git sees only real changes.
- **CI deploy** — push to `master` → a GitHub Action imports into your remote n8n.
- A local **n8n sandbox** via `docker compose` (stock image + Postgres).

The engine runs **inside the n8n container** (its `n8n` CLI, `pg`, the `DB_POSTGRESDB_*`
env, the REST API). Locally, `bin/n8n-sync` copies the npm bundle into the container and
`docker exec`s it; remote sync tunnels the same over `DOCKER_HOST=ssh://…`. `normalize`
is pure and runs on the host.

## Quickstart

```sh
# 1. hooks + .env (generated key) + install n8n-sync from GitHub Packages.
#    Needs a PAT with read:packages as NODE_AUTH_TOKEN (see "GitHub Packages auth").
export NODE_AUTH_TOKEN=<your PAT with read:packages>
make setup

# 2. edit .env  ->  N8N_CONTAINER, N8N_API_KEY, (N8N_REMOTE_DOCKER_HOST)

# 3. local sandbox
make up                    # n8n at http://localhost:5678  (+ Postgres)

# 4. build workflows in the UI, then version-control them:
make export                # n8n -> ./workflows/ (normalized) — commit it
make import                # ./workflows/ -> n8n
make import-remote         # ...into the remote (DOCKER_HOST=ssh://$N8N_REMOTE_DOCKER_HOST)
```

`make help` lists all commands. Core: `setup`, `install`, `up`/`down`/`restart`/`logs`,
`export`/`import`, `export-remote`/`import-remote`, `pull` (safe `git pull` + 3-way merge
+ re-import), `normalize`, `projects`.

## GitHub Packages auth

`@andreapalladiokiv/n8n-sync` is published to GitHub Packages. The repo `.npmrc` points
the `@andreapalladiokiv` scope at `npm.pkg.github.com` and reads the token from
`NODE_AUTH_TOKEN`:

- **Local:** `export NODE_AUTH_TOKEN=<PAT with read:packages>` before `npm install` / `make setup`.
- **CI:** add a repo secret `GH_PACKAGES_TOKEN` (a PAT with `read:packages`); the workflows pass it as `NODE_AUTH_TOKEN`.

## Scope

`workflow-ids.json` (`{"workflows":[{ "id", "name" }]}`) limits which workflows this repo
manages. Empty = all — a safety check refuses to mirror an entire **remote** instance
when the scope is empty.

## CI (GitHub Actions)

| workflow | trigger | does |
|---|---|---|
| `deploy.yml` | push to `master` (workflows/scope/deps change) | install n8n-sync, then `docker exec` an in-container import on the remote (`DOCKER_HOST=ssh://`) |
| `validate.yml` | every PR / push to `master` | valid JSON, no duplicate ids, files normalized |
| `sync-scope.yml` | PR changing `workflow-ids.json` | export the scoped workflows from the remote, append a normalized commit to the PR |

Secrets/vars (repo Settings):

| kind | name | value |
|---|---|---|
| secret | `SSH_KEY` | private deploy key authorized on the remote host |
| secret | `SSH_KNOWN_HOSTS` | `ssh-keyscan` of the remote host |
| secret | `N8N_API_KEY` | the remote n8n's public API key (live activation) |
| secret | `GH_PACKAGES_TOKEN` | PAT with `read:packages` (to install the engine) |
| var | `N8N_REMOTE_SSH` | `user@host` of the remote Docker daemon |
| var | `N8N_CONTAINER` | n8n container name on the remote |
| var | `N8N_PROJECT_ID` | (optional) project that owns imported workflows |

## Layout

```
docker-compose.yml      local n8n sandbox (stock image + Postgres)
.env.example            config template (copied to .env by `make setup`)
package.json / .npmrc   n8n-sync dependency (GitHub Packages) + scope/registry
Makefile                commands (WSL-aware on Windows)
bin/n8n-sync            local/remote runner: normalize on host, export/import in-container
bin/setup.sh            one-time dev setup (hooks, .env, npm install, mergiraf)
workflows/              ← versioned workflow JSON (one per workflow, by id) + folders.json
workflow-ids.json       ← scope: ids this repo manages (empty = all)
.githooks/              pre-commit normalize; post-merge/rewrite auto-import
.github/workflows/      deploy (push → remote), validate (PRs), sync-scope (scope change → PR)
```

## Requirements

`node`, `docker`, and `git` (`bash` 4+ for the helper/hooks). No `jq` — JSON
canonicalization is the engine's job. See
[`@andreapalladiokiv/n8n-sync`](https://github.com/andreapalladiokiv/n8n-sync) for the
full command reference and the activation model.
