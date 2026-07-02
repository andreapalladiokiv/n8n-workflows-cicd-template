.DEFAULT_GOAL := help

# On native Windows (cmd/PowerShell/Git Bash — where $(OS)=Windows_NT) forward
# every target into WSL, since Docker, n8n and the tooling run there. Inside WSL
# (and on Linux/macOS) $(OS) is unset, so the real targets below run directly.
ifeq ($(OS),Windows_NT)

%:
	@wsl.exe --cd "$(CURDIR)" -- make $@

else

.PHONY: help setup install up down restart logs ps export import export-remote import-remote pull normalize projects creds-load creds-export reset

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
	  awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

setup: ## One-time setup: git hooks + npm install (n8n-sync) + .env (generated key) + mergiraf
	./bin/setup.sh

install: ## Install the n8n-sync engine from GitHub Packages (needs NODE_AUTH_TOKEN = read:packages PAT)
	npm install

up: ## Start the local n8n sandbox (UI at http://localhost:5678; realtime UI->repo sync always on)
	@[ -f node_modules/@andreapalladiokiv/n8n-sync/dist/hook.cjs ] || { echo "==> n8n-sync engine missing (node_modules/@andreapalladiokiv/n8n-sync/dist/hook.cjs) -- run 'make setup' or 'make install' (needs NODE_AUTH_TOKEN) first; the n8n container mounts it for the realtime hook"; exit 1; }
	docker compose up -d

down: ## Stop containers (keeps data)
	docker compose down

restart: ## Restart n8n
	docker compose restart n8n

logs: ## Follow n8n logs
	docker compose logs -f n8n

ps: ## Show container status
	docker compose ps

export: ## n8n -> repo, LOCAL (normalized, pruned folder mirror)
	./bin/n8n-sync export

import: ## repo -> n8n, LOCAL (import + folders + credential-aware activation)
	./bin/n8n-sync import

export-remote: ## n8n -> repo, REMOTE (DOCKER_HOST=$N8N_REMOTE_DOCKER_HOST, ssh://user@host)
	N8N_SYNC_REMOTE=1 ./bin/n8n-sync export

import-remote: ## repo -> n8n, REMOTE (DOCKER_HOST=$N8N_REMOTE_DOCKER_HOST, ssh://user@host)
	N8N_SYNC_REMOTE=1 ./bin/n8n-sync import

pull: ## Safe sync (LOCAL): export local edits, git pull (3-way merge), then import
	./bin/n8n-sync export
	N8N_SYNC=1 git pull --no-rebase
	./bin/n8n-sync import

normalize: ## Re-normalize all workflow JSON in place
	./bin/n8n-sync normalize

projects: ## List the target's n8n projects (pick an id for N8N_PROJECT_ID)
	./bin/n8n-sync projects

creds-load: ## Load shared TEST credentials from credentials.local.json into local n8n (paste it from PrivateBin first)
	./bin/n8n-sync creds-load

creds-export: ## Print this instance's credentials (decrypted) to stdout -- paste into PrivateBin to share
	./bin/n8n-sync creds-export

reset: ## DANGER: stop and delete all data (volumes)
	docker compose down -v

endif
