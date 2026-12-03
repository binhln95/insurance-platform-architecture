# Insurance Platform — management repository tasks.
# Run `make` or `make help` to list targets.

SHELL := /bin/bash
.DEFAULT_GOAL := help

SCRIPTS := ./scripts

.PHONY: help validate clone pull status status-fetch build gitignore setup sync

help: ## List available targets
	@echo "Usage: make <target>"
	@echo
	@awk 'BEGIN { FS = ":.*## " } /^[a-zA-Z_-]+:.*## / { printf "  \033[1m%-14s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)
	@echo
	@echo "Environment: WORKSPACE_DIR, GITHUB_ORG, GIT_REMOTE_BASE (see README.md)"

validate: ## Validate config/*.yaml
	@$(SCRIPTS)/validate-config.sh

clone: validate ## Clone all platform repositories into WORKSPACE_DIR
	@$(SCRIPTS)/clone-all.sh

pull: ## Fast-forward pull all cloned repositories
	@$(SCRIPTS)/pull-all.sh

status: ## Show branch and change status of all repositories
	@$(SCRIPTS)/status-all.sh

status-fetch: ## Fetch, then show status with current ahead/behind counts
	@$(SCRIPTS)/status-all.sh --fetch

build: validate ## Build all cloned repositories in dependency order
	@$(SCRIPTS)/build-all.sh

gitignore: ## Opt-in: copy templates/service/.gitignore into service repos (FORCE=1 to replace)
	@$(SCRIPTS)/apply-gitignore.sh $(if $(FORCE),--force)

setup: clone ## First-time setup: validate and clone everything

sync: pull status ## Pull everything, then show status
