.DEFAULT_GOAL := help

# On native Windows (cmd/PowerShell/Git Bash — where $(OS)=Windows_NT) forward
# every target into WSL, since Docker, n8n and the tooling run there. Inside WSL
# (and on Linux/macOS) $(OS) is unset, so the real targets below run directly.
ifeq ($(OS),Windows_NT)

%:
	@wsl.exe --cd "$(CURDIR)" -- make $@

else

.PHONY: help setup up down restart logs ps export import export-remote import-remote pull normalize projects reset

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
	  awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

setup: ## One-time setup: submodule + git hooks + .env (generated key) + mergiraf
	./bin/setup.sh

up: ## Start the local n8n sandbox (UI at http://localhost:5678)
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
	./vendor/n8n-sync/n8n-sync export

import: ## repo -> n8n, LOCAL (import + folders + credential-aware activation)
	./vendor/n8n-sync/n8n-sync import

export-remote: ## n8n -> repo, REMOTE (N8N_REMOTE_DOCKER_HOST)
	./vendor/n8n-sync/n8n-sync export --remote

import-remote: ## repo -> n8n, REMOTE (N8N_REMOTE_DOCKER_HOST)
	./vendor/n8n-sync/n8n-sync import --remote

pull: ## Safe sync (LOCAL): export local edits, git pull (3-way merge), then import
	./vendor/n8n-sync/n8n-sync pull

normalize: ## Re-normalize all workflow JSON in place
	./vendor/n8n-sync/n8n-sync normalize

projects: ## List the target's n8n projects (pick an id for N8N_PROJECT_ID)
	./vendor/n8n-sync/n8n-sync projects

reset: ## DANGER: stop and delete all data (volumes)
	docker compose down -v

endif
