# `make fmt` and `make check-fmt` call mdtablefix directly. `--git` selects the
# Markdown files Git tracks and `--include-untracked` adds the untracked files
# Git does not ignore, so a new document is formatted before it is staged.
# Both modes need mdtablefix 0.6.0 or later.
# The estate probe: markdownlint-cli2 from PATH, else Bun's global install.
MDLINT ?= $(shell command -v markdownlint-cli2 2>/dev/null || printf '%s' "$$HOME/.bun/bin/markdownlint-cli2")
MDTABLEFIX ?= mdtablefix
MDTABLEFIX_SELECT = --git --include-untracked
MDTABLEFIX_RULES = --wrap --renumber --breaks --ellipsis --fences

.PHONY: help all clean build lint biomejs oxlint fmt check-fmt typecheck test refresh-fixtures whitespace-hygiene branch-freshness review-evidence review-evidence-artefact markdownlint spelling nixie yamllint actionlint

.DEFAULT_GOAL := all

all: build check-fmt whitespace-hygiene lint typecheck test
	+$(MAKE) spelling

node_modules: package.json bun.lock
	bun install
	@touch node_modules

build: node_modules ## Install dependencies

clean: ## Remove build artifacts
	rm -rf dist node_modules .bun
	rm -f .typos-oxendict-base.json .typos-oxendict-base.toml

fmt: build ## Format sources
	bun run fmt
	$(MDTABLEFIX) --in-place $(MDTABLEFIX_SELECT) $(MDTABLEFIX_RULES)
	$(MDLINT) --fix "**/*.md"

check-fmt: build ## Verify formatting
	bunx biome check --formatter-enabled=true --linter-enabled=false src tests package.json biome.jsonc bunfig.toml tsconfig.json .oxlintrc.json
	$(MDTABLEFIX) --check $(MDTABLEFIX_SELECT) $(MDTABLEFIX_RULES)

lint: biomejs oxlint yamllint actionlint ## Run linters

biomejs: build ## Run Biome lint
	bun run lint:biome

oxlint: build ## Run Oxlint
	bun run lint:oxlint

typecheck: build ## Run type checking
	bun run check:types

test: build ## Run tests
	bun test

refresh-fixtures: build ## Refresh workflow fixture metadata
	bun run tests/static-analysis/fixtures/refresh-metadata.ts

whitespace-hygiene: ## Check tracked files for trailing whitespace
	bun run tests/build-gate/whitespace-hygiene.ts

branch-freshness: ## Check roadmap task branch freshness
	bun run tests/build-gate/branch-freshness-git.ts

review-evidence: ## Re-run independent roadmap review evidence gates
	bun run tests/build-gate/review-evidence-cli.ts

review-evidence-artefact: ## Check recorded review evidence artefact
	bun run tests/build-gate/review-evidence-artefact-cli.ts

markdownlint: ## Lint Markdown files
	bunx markdownlint-cli2 '**/*.md'
	+$(MAKE) spelling

TYPOS_CONFIG_BUILDER_VERSION ?= v0.1.4
TYPOS_CONFIG_BUILDER = uv tool run --python 3.14 --from \
	"git+https://github.com/leynos/typos-config-builder.git@$(TYPOS_CONFIG_BUILDER_VERSION)" \
	typos-config-builder

# The gate reads tracked files only, so stage new Markdown files before running
# this target; untracked files are not checked.
spelling: ## Enforce en-GB-oxendict spelling in prose
	$(TYPOS_CONFIG_BUILDER) gate --repository .

nixie: ## Validate Mermaid diagrams in Markdown files
	nixie --no-sandbox

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*##' $(MAKEFILE_LIST) | \
	sed 's/:.*##/##/' | \
	awk 'BEGIN {FS="##"; printf "Available targets:\n"} {gsub(/^[ \t]+/, "", $$2); printf "  %-20s %s\n", $$1, $$2}'

YAMLLINT ?= yamllint
ACTIONLINT ?= actionlint

# yamllint reads `.yamllint.yml`, which extends `.yamllint-estate.yml`, and
# resolves that path against the working directory, so it runs from the root.
yamllint: ## Lint every tracked YAML file strictly
	git ls-files -z '*.yml' '*.yaml' | xargs -0 -r $(YAMLLINT) --strict --

actionlint: ## Lint the GitHub Actions workflows, including their shell scripts
	$(ACTIONLINT)
