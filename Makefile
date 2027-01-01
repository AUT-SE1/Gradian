.DEFAULT_GOAL := all

ALL_TEAMS       := 1 2 3 4 5 6 7 8 9 10
TEAM            ?=
TEAMS           ?=
NET             ?= gradian
COMPOSE         ?= docker compose
CORE_SERVICE    ?= core
EXEC_FLAGS      ?=
CMD             ?=
FIXTURES        ?= profiles services landing widgets
INTEGRATION_CMD ?= python manage.py test --tag=integration --keepdb -v2

CORE_ENV   := backend/.env
STACK_COMPOSE = $(COMPOSE) --env-file $(CORE_ENV) -f docker-compose.yml
HOST_USER  := $(shell id -u):$(shell id -g)
RUN_TOOLS   = $(STACK_COMPOSE) run --rm -T --user $(HOST_USER) -e HOME=/tmp
CORE_TOOLS  = $(RUN_TOOLS) tools
ROOT_TOOLS  = $(RUN_TOOLS) -w /repo tools
PY_PATHS   := . ../scripts ../packages
MYPY_PATHS := . ../scripts $(patsubst backend/%,../%,$(wildcard backend/packages/*/src))

TOOLS_INPUTS := docker-compose.yml backend/docker-compose.yml backend/core/Dockerfile \
                $(wildcard backend/core/requirements*.txt backend/core/pyproject.toml backend/packages/*/pyproject.toml)
TOOLS_HASH   := $(shell cat $(TOOLS_INPUTS) | (sha256sum 2>/dev/null || shasum -a 256) | cut -c1-12)
TOOLS_STAMP  := backend/build/.images-$(TOOLS_HASH)
TOOLS_DEPS   := $(CORE_ENV) network tools-image

# The first target can select teams directly, or use TEAMS for named targets.
FIRST_GOAL := $(or $(firstword $(MAKECMDGOALS)),all)
REQUESTED_TEAMS := $(TEAMS)
ifeq ($(FIRST_GOAL),all)
  REQUESTED_TEAMS := all
else ifeq ($(FIRST_GOAL),core)
  REQUESTED_TEAMS :=
else ifeq ($(FIRST_GOAL),teams)
  REQUESTED_TEAMS := $(or $(filter $(ALL_TEAMS),$(wordlist 2,$(words $(MAKECMDGOALS)),$(MAKECMDGOALS))),$(TEAMS))
else ifneq ($(filter $(FIRST_GOAL),$(ALL_TEAMS)),)
  REQUESTED_TEAMS := $(FIRST_GOAL)
endif

ifeq ($(REQUESTED_TEAMS),all)
  SELECTED := $(ALL_TEAMS)
else
  SELECTED := $(filter $(ALL_TEAMS),$(REQUESTED_TEAMS))
  ifneq ($(filter-out $(ALL_TEAMS),$(REQUESTED_TEAMS)),)
    $(error Unknown team(s): $(filter-out $(ALL_TEAMS),$(REQUESTED_TEAMS)). Valid: $(ALL_TEAMS) or "all")
  endif
endif

ALL_ENVS := $(CORE_ENV) $(foreach n,$(ALL_TEAMS),$(addprefix teams/team$(n)/,backend/.env frontend/.env))
team_secret = $(if $(wildcard backend/build/team-secrets),--env-file backend/build/team-secrets/team$(1).env)
team_cmd  = $(COMPOSE) $(call team_secret,$(1)) --env-file teams/team$(1)/frontend/.env -f teams/team$(1)/docker-compose.yml
team_each = @set -e; for n in $(1); do echo "==> team $$n: $(2)"; $(call team_cmd,$$n) $(2); done

.PHONY: help all core teams start stop down reset check itest users format logs shell django-shell manage \
        env network tools-image seed realm up bootstrap lint typecheck test schema migrations packages dev-frontend check-service baseline perf

TEAM_TARGETS := team-test team-logs team-shell team-migrate team-build team-check
ifneq ($(filter $(TEAM_TARGETS),$(MAKECMDGOALS)),)
  ifneq ($(words $(TEAM)),1)
    $(error Specify one team number, for example TEAM=3)
  endif
  ifeq ($(filter $(ALL_TEAMS),$(TEAM)),)
    $(error Unknown TEAM=$(TEAM). Valid: $(ALL_TEAMS))
  endif
endif
TEAM_COMPOSE = $(call team_cmd,$(TEAM))
TEAM_MANAGE = $(TEAM_COMPOSE) run --rm -T team$(TEAM) python manage.py

.PHONY: $(TEAM_TARGETS)
.PHONY: $(ALL_TEAMS)
.NOTPARALLEL: start

help: ## Show this help
	@echo "Usage: make <target> [VAR=value]"
	@echo ""
	@echo "Main targets, the ones you normally run:"
	@awk 'BEGIN {FS = ":.*## "} /^[a-z-]+:.*## [^(]/ {printf "  %-14s %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@echo "  1 through 10   Start Core, frontend, and a single team with demo data"
	@echo ""
	@echo "Steps they are made of, to run one on its own:"
	@awk 'BEGIN {FS = ":.*## \\(step\\) "} /^[a-z-]+:.*## \(step\) / {printf "  %-14s %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@echo ""
	@echo "Variables: TEAMS=\"1 6 5\"|all (teams to start), CMD=\"...\" (for manage), COMPOSE, EXEC_FLAGS"
	@echo "Docker, Docker Compose v2.20 or newer, and make are needed on the host."

all: start ## Start Core, frontend, and all ten teams with demo data (default)

core: start ## Start Core and frontend with demo data

teams: start ## Start Core, frontend, and teams selected by numbers or TEAMS

ifeq ($(FIRST_GOAL),teams)
$(ALL_TEAMS): ; @:
else
$(ALL_TEAMS): start
endif

start: up bootstrap ## Start Core, frontend, and selected teams with demo data

stop: $(ALL_ENVS) ## Stop the containers and keep the data
	$(call team_each,$(ALL_TEAMS),stop)
	$(STACK_COMPOSE) --profile dev-frontend stop

down: $(ALL_ENVS) ## Remove the containers and keep the data
	$(call team_each,$(ALL_TEAMS),down)
	$(STACK_COMPOSE) --profile dev-frontend down

reset: $(ALL_ENVS) ## Wipe all data, then start clean [stop, then start]
	$(call team_each,$(ALL_TEAMS),down)
	$(STACK_COMPOSE) --profile dev-frontend down -v
	$(MAKE) start

check: lint typecheck test schema ## All static checks and fast tests, before every push [lint typecheck test schema]

itest: start ## Tests that need the running system [start, then the integration tests]
	$(STACK_COMPOSE) exec $(EXEC_FLAGS) $(CORE_SERVICE) $(INTEGRATION_CMD)

dev-frontend: $(ALL_ENVS) realm ## Serve the sign-in tester on http://localhost:5173
	$(STACK_COMPOSE) stop frontend
	$(STACK_COMPOSE) --profile dev-frontend up -d dev-frontend
	$(call team_each,$(SELECTED),up -d)

perf: $(TOOLS_DEPS) ## Load test: 50 concurrent users against /me and the panel endpoints, p95 must stay within 300 ms (needs the stack)
	$(ROOT_TOOLS) python scripts/perf_load.py --url http://core:8000 $(ARGS)

check-service: $(TOOLS_DEPS) ## Check that a group service follows the integration rules: make check-service URL=http://team1:8001 [ARGS=...]
	@test -n "$(URL)" || { echo "error: give URL=, for example http://team1:8001" >&2; exit 2; }
	$(ROOT_TOOLS) python scripts/check_service.py --url $(URL) $(ARGS)

users: $(TOOLS_DEPS) ## Write seeded user and group credentials to backend/build/credentials/
	@./backend/scripts/refuse_production.sh users
	$(ROOT_TOOLS) python scripts/seed_credentials.py

team-test: $(ALL_ENVS) realm ## Run a team's Django tests (TEAM=3)
	$(TEAM_MANAGE) test

team-logs: $(ALL_ENVS) ## Follow one team's service logs (TEAM=3)
	$(TEAM_COMPOSE) logs -f

team-shell: $(ALL_ENVS) ## Open a shell in a running team backend (TEAM=3)
	$(TEAM_COMPOSE) exec $(EXEC_FLAGS) team$(TEAM) sh

team-migrate: $(ALL_ENVS) realm ## Apply one team's migrations (TEAM=3)
	$(TEAM_MANAGE) migrate --noinput

team-build: $(ALL_ENVS) ## Build one team's images (TEAM=3)
	$(TEAM_COMPOSE) build

team-check: $(ALL_ENVS) $(TOOLS_DEPS) ## Check a running team against Keycloak (TEAM=3)
	$(ROOT_TOOLS) python scripts/check_service.py --url http://team$(TEAM):$$((8000 + $(TEAM))) \
	    --group $(TEAM) --page-path /app --restricted-path /staff --allowed-roles professor,admin

format: $(TOOLS_DEPS) ## Apply ruff formatting and fixes (changes files)
	$(CORE_TOOLS) ruff format $(PY_PATHS)
	$(CORE_TOOLS) ruff check --fix $(PY_PATHS)

logs: $(CORE_ENV) ## Follow logs for Core, Keycloak, PostgreSQL, and frontend
	$(STACK_COMPOSE) logs -f

django-shell: up ## Open a Django shell in the core container
	$(STACK_COMPOSE) exec $(EXEC_FLAGS) $(CORE_SERVICE) python manage.py shell

shell: up ## Open a bash shell in the core container
	$(STACK_COMPOSE) exec $(EXEC_FLAGS) $(CORE_SERVICE) bash


manage: up ## Run manage.py in the core container: make manage CMD="sync_keycloak_users"
	$(STACK_COMPOSE) exec $(EXEC_FLAGS) $(CORE_SERVICE) python manage.py $(CMD)

env: $(ALL_ENVS) ## (step) Create every missing .env from its .env.example, with fresh secrets

network: ## (step) Create the shared Docker network
	@docker network inspect $(NET) >/dev/null 2>&1 || docker network create $(NET)

tools-image: $(TOOLS_STAMP) ## (step) Build the tools and core images, only when their inputs changed

$(TOOLS_STAMP): $(TOOLS_INPUTS) | $(CORE_ENV)
	@mkdir -p backend/build
	$(STACK_COMPOSE) build tools core
	@rm -f backend/build/.tools-image backend/build/.images-*
	@touch $@

seed: $(TOOLS_DEPS) ## (step) Generate the fixtures (users, services, landing, widgets) from seed/
	@./backend/scripts/refuse_production.sh seed
	$(ROOT_TOOLS) python scripts/seed_generate.py

realm: $(TOOLS_DEPS) ## (step) Render backend/build/realm-gradian.json, the Keycloak import file
	@./backend/scripts/refuse_production.sh realm
	@mkdir -p backend/build
	$(ROOT_TOOLS) python scripts/render_realm.py --team-env build/team-secrets

up: $(ALL_ENVS) realm ## (step) Start Core, Keycloak, PostgreSQL, frontend, and selected teams
	$(STACK_COMPOSE) --profile dev-frontend stop dev-frontend
	$(STACK_COMPOSE) up -d
	$(call team_each,$(SELECTED),up -d)

bootstrap: seed ## (step) Wait until healthy, migrate, load the fixture
	@./backend/scripts/refuse_production.sh bootstrap
	$(STACK_COMPOSE) exec $(EXEC_FLAGS) $(CORE_SERVICE) python manage.py migrate --noinput
	$(STACK_COMPOSE) exec $(EXEC_FLAGS) $(CORE_SERVICE) python manage.py loaddata $(FIXTURES)

lint: $(TOOLS_DEPS) ## (step) ruff, formatting, .env.example, missing migrations, requirement coverage
	$(ROOT_TOOLS) python scripts/check_env_example.py
	$(CORE_TOOLS) ruff check $(PY_PATHS)
	$(CORE_TOOLS) ruff format --check $(PY_PATHS)
	$(CORE_TOOLS) python manage.py makemigrations --check --dry-run
	$(ROOT_TOOLS) python scripts/req_coverage.py --strict

typecheck: $(TOOLS_DEPS) ## (step) mypy in strict mode
	$(CORE_TOOLS) mypy $(MYPY_PATHS)

test: $(TOOLS_DEPS) ## (step) Fast tests, no system needed
	$(CORE_TOOLS) python manage.py test --exclude-tag=integration
	$(CORE_TOOLS) python ../packages/run_tests.py
	$(RUN_TOOLS) -w /repo -e PYTHONPATH=scripts tools python -m unittest discover -s scripts/tests

schema: $(TOOLS_DEPS) ## (step) Export and validate the OpenAPI schema, and check it against the frozen baseline
	@mkdir -p backend/build
	$(CORE_TOOLS) python manage.py spectacular --validate --fail-on-warn --file ../build/openapi.yaml
	$(ROOT_TOOLS) python scripts/api_compat.py docs/openapi-baseline.yaml build/openapi.yaml

baseline: schema ## (step) Freeze the current OpenAPI schema as the baseline later changes are compared with
	cp backend/build/openapi.yaml backend/docs/openapi-baseline.yaml

packages: $(TOOLS_DEPS) ## (step) Build package wheels into backend/build/wheels/
	$(ROOT_TOOLS) python scripts/build_packages.py

migrations: $(TOOLS_DEPS) ## (step) Create migrations after a model change (changes files)
	$(CORE_TOOLS) python manage.py makemigrations

$(ALL_ENVS): %.env: | %.env.example
	@sed -e "s|^DJANGO_SECRET_KEY=.*|DJANGO_SECRET_KEY=$$(head -c 48 /dev/urandom | base64 | tr -d '=+/\n')|" \
	     -e "s|^KEYCLOAK_CORE_CLIENT_SECRET=.*|KEYCLOAK_CORE_CLIENT_SECRET=$$(head -c 32 /dev/urandom | base64 | tr -d '=+/\n')|" \
	     $*.env.example > $@
	@echo "Created $@ from $*.env.example"
