# Repair the Examples Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** All 24 examples build, run, pass CI, run as non-root on supported versions, and the READMEs say only what was measured.

**Architecture:** One smoke script is the test for every task; fixes stay inside each example. Five pull requests, each on its own branch from the previous one, merged by the owner.

**Tech Stack:** Docker 29 / BuildKit, bash, GitHub Actions; Node, Python, Java/Maven, Ruby/Bundler, .NET.

**Spec:** `docs/superpowers/specs/2026-12-27-repair-examples-design.md`

## Global Constraints

- No new frameworks or languages, no shared templates, no app redesign.
- Never weaken a check or remove an example to get a pass.
- A push to `main` publishes to the owner's Docker Hub: branches only, the owner merges.
- Must pass on arm64 (local) and amd64 (CI).
- Image tags stay `<name>-latest`, `<name>-<sha>`, `<name>-basic-latest`, `<name>-basic-<sha>`; `<name>` is the example folder's basename.
- `Dockerfile.basic` gets only what it needs to build and answer HTTP.
- Demo endpoints keep their behaviour.
- Healthchecks call `127.0.0.1`, not `localhost` (BusyBox may resolve `::1`).
- Commit at the end of each task. Ask the owner once, before the first commit, whether to include the Claude co-author line.

## Review Focus

1. `docker stop` on a running container: exits on SIGTERM, not killed after 10 s (Task 1).
2. A request with a real hostname (`Host: example.com`) to Angular or Django: served and rendered, not rejected (Tasks 3, 6).
3. Rails started without `SECRET_KEY_BASE`: fails with a message naming it (Task 7).
4. A restarted container (`docker restart`) becomes healthy again, including Django's `migrate` (Task 11).

---

## PR 1: `fix/repair-examples`

### Task 1: Smoke test

**Files:** Create `scripts/smoke.sh`, `ruby/rails/smoke.env` (`SECRET_KEY_BASE=smoke-test-only-not-a-secret`)

**Interfaces — Produces:**
`scripts/smoke.sh [--basic] [--probe "PATH..."] [example-dir...]`
- No dirs: every `git ls-files '*/Dockerfile' | xargs -n1 dirname`.
- Builds `smoke/<name>:opt` (`Dockerfile`) or `smoke/<name>:basic` (`Dockerfile.basic`).
- Runs on random `127.0.0.1` ports, with `--env-file <dir>/smoke.env` if present.
- opt: run with `--health-interval=2s --health-retries=60 --health-start-period=0s`; pass = `healthy` within 120 s. No HEALTHCHECK is a failure. Stop early if the container exits.
- basic: pass = `GET` of the path in the sibling `Dockerfile`'s HEALTHCHECK (`/` if none) returns 2xx on any exposed port within 120 s.
- opt: after passing, `docker stop -t 10`; exit code 137 is a failure.
- `--probe`: after passing, print `<path> <status> <body>` per path, digits of 9+ characters replaced by `N`.
- Prints `PASS|FAIL <dir> <opt|basic> [reason]`; on FAIL also the last 40 log lines; removes its containers on exit (trap); exit 1 if anything failed.
- Bash 3.2 compatible (macOS), no `timeout` command.

- [ ] Write the script.
- [ ] Run `scripts/smoke.sh dotnet/minimal-api`; expected `PASS dotnet/minimal-api opt`.
- [ ] Run `scripts/smoke.sh python/flask`; expected `FAIL`, log shows `No module named 'flask_demo'`, exit 1.
- [ ] Run `scripts/smoke.sh` and `scripts/smoke.sh --basic`; save both result lists to the PR description as the baseline.
- [ ] Commit.

### Task 2: React and Vue

**Files:** Modify `javascript/frontend/{react,vue}/nginx-config/app.conf`, `Dockerfile`, `Dockerfile.basic`

- [ ] `scripts/smoke.sh javascript/frontend/{react,vue}` fails.
- [ ] Delete the `brotli*` directives. Healthcheck `wget -qO- http://127.0.0.1/` (add it to Vue).
- [ ] Basic: `CMD ["npm","run","preview","--","--host","0.0.0.0"]`, `EXPOSE 4173`.
- [ ] Both variants pass. Commit.

### Task 3: Angular

**Files:** Modify `javascript/frontend/angular/{Dockerfile,Dockerfile.basic,src/server.ts}`; delete `nginx-config/app.conf`

- [ ] Smoke test fails.
- [ ] Runtime stage: copy `dist/angular` to `/app`, `ENV PORT=4000 NODE_ENV=production`, `EXPOSE 4000`, `CMD ["node","server/server.mjs"]`, healthcheck on `/`. Use `npm ci`. If start fails on a missing module, also copy `npm ci --omit=dev` `node_modules`. If stop exits 137, run Node under `tini`.
- [ ] Basic: `dist/angular/server/server.mjs`.
- [ ] Both variants pass.
- [ ] With the container running, `curl -H 'Host: example.com'` returns 200 and server-rendered text from the home page (not an empty `<app-root>`). If Angular rejects the host, first use the env var the installed `@angular/ssr` already reads (e.g. `NG_ALLOWED_HOSTS`), else read `ALLOWED_HOSTS` in `server.ts`. The test sets the host explicitly; no `*` default.
- [ ] Commit.

### Task 4: Next.js and SvelteKit

**Files:** Modify `javascript/frontend/{nextjs,svelte}/{Dockerfile,Dockerfile.basic}`, `javascript/frontend/nextjs/{package.json,package-lock.json}`

- [ ] Smoke test fails for both.
- [ ] Security first: `next` 16.0.3 has critical remote-code-execution advisories (OSV, 2026-12-27). Move `next` and `eslint-config-next` to the latest 16.x (16.5.3; at least 16.4.1) and `react`/`react-dom` to the latest 19.x, then `npm audit --omit=dev` reports no high or critical. Run the same audit on the other JS examples (PR 1 and Task 5) and patch within the current major.
- [ ] Next: `ENV HOSTNAME=0.0.0.0`, `npm ci`, healthcheck on `127.0.0.1:3000`.
- [ ] Svelte: add healthcheck on `127.0.0.1:3000/`, `npm ci`.
- [ ] Svelte basic: preview with `--host 0.0.0.0`, `EXPOSE 4173`.
- [ ] Both variants pass (if stop exits 137, run Node under `tini` as Svelte does). Commit.

### Task 5: Express, Fastify, NestJS

**Files:** Create `javascript/backend/*/package-lock.json`; modify their `Dockerfile`

- [ ] Smoke test fails (`npm ci` without lockfile).
- [ ] In each folder: `docker run --rm -v "$PWD":/app -w /app node:20-alpine npm install --package-lock-only`.
- [ ] `npm ci --omit=dev` (NestJS builder keeps full `npm ci`). Healthchecks on `127.0.0.1`.
- [ ] Both variants pass. A new failure (e.g. a package imported but not declared) is fixed by declaring it. Stop code 137: add `tini`.
- [ ] Commit.

### Task 6: Flask, FastAPI, Django, Streamlit

**Files:** Modify `python/{flask,fastapi,django,streamlit}/{Dockerfile,Dockerfile.basic}`, `python/fastapi/src/fastapi_demo/api/routes.py`

**Interfaces — Produces:** FastAPI `GET /health` → `{"status": "healthy"}`.

- [ ] Flask and FastAPI smoke tests fail.
- [ ] Builder: `python -m venv /opt/venv`, install with `/opt/venv/bin/pip`; both stages set `PATH=/opt/venv/bin:$PATH`; runtime copies `/opt/venv` (replaces the site-packages and per-binary copies; Poetry stays out of the final image; same for Streamlit).
- [ ] `ENV PYTHONPATH=/app/src` for Flask and FastAPI, both variants.
- [ ] Add the FastAPI route and healthcheck.
- [ ] Django `CMD`: `exec gunicorn` after `migrate`, so SIGTERM reaches it.
- [ ] All four pass both variants; `curl -H 'Host: example.com' .../health/` on Django returns 200. Commit.

### Task 7: Ruby

**Files:** Modify `ruby/*/{Gemfile.lock,Gemfile,Dockerfile,Dockerfile.basic}`, `ruby/rails/config/*` as needed

- [ ] Four smoke tests fail.
- [ ] Regenerate each lockfile: `docker run --rm -v "$PWD":/app -w /app ruby:3.3.0 sh -c 'rm Gemfile.lock && bundle lock --add-platform x86_64-linux aarch64-linux x86_64-linux-musl aarch64-linux-musl'`.
- [ ] Hanami: check the lock resolves a 2.x `hanami-router` that accepts rack 3; if not, change the `rack` pin.
- [ ] Rails builder: add `yaml-dev` if `psych` fails to compile.
- [ ] Sinatra, Grape, Hanami builders: `apk add --no-cache build-base`. Runtime copies `/usr/local/bundle` **and** `/app/vendor/bundle`.
- [ ] Grape: delete the `add_swagger_documentation` line (its gem was never declared).
- [ ] Basic `CMD`s without `rackup` or `bin/rails`: `bundle exec puma -p <port> config.ru` (Grape 9292, Hanami 2300); `bundle exec puma -C config/puma.rb` (Sinatra, Rails).
- [ ] All pass both variants.
- [ ] `docker run --rm smoke/rails:opt` exits non-zero and the output names `secret_key_base` or `SECRET_KEY_BASE`. If it boots, add a check in `config/environment.rb` that aborts when the variable is unset.
- [ ] Commit.

### Task 8: gRPC, then everything

**Files:** Modify `dotnet/grpc/{Dockerfile,Dockerfile.basic,appsettings.json}`

**Interfaces — Produces:** gRPC on 8080 (HTTP/2), `/health` on 8081 (HTTP/1).

- [ ] Smoke test fails at `protoc`.
- [ ] Build stage `mcr.microsoft.com/dotnet/sdk:8.0`; runtime stays Alpine.
- [ ] `Kestrel:Endpoints`: `Grpc` `http://+:8080` `Http2`; `Health` `http://+:8081` `Http1`; drop `EndpointDefaults` and `ASPNETCORE_URLS`. `EXPOSE 8080 8081`; healthcheck `127.0.0.1:8081/health`.
- [ ] Both variants pass.
- [ ] `scripts/smoke.sh && scripts/smoke.sh --basic`: 48 `PASS`. Fix anything left (Java and .NET basic images were never built before).
- [ ] Commit, push, open PR 1. Tell the owner that merging it runs the old workflow, which pushes the four Python images.

## PR 2: `ci/smoke-and-publish`

### Task 9: Changed-example list

**Files:** Create `scripts/changed-examples.sh`

**Interfaces — Produces:** `scripts/changed-examples.sh <base-ref|all>` prints a JSON array of example dirs. All 24 if `all`, if the base is missing or all zeros, or if `scripts/` or `.github/workflows/` changed. `.md`-only changes do not select an example.

- [ ] Write it; check: `scripts/changed-examples.sh all | jq length` is `24`; after a throwaway edit of `python/flask/Dockerfile`, `... HEAD` gives `["python/flask"]` (compare against the working tree), then revert the edit.
- [ ] Commit.

### Task 10: Workflow

**Files:** Rewrite `.github/workflows/docker-build.yml`, `.github/WORKFLOW.md`

**Interfaces — Consumes:** `smoke.sh`, its `smoke/<name>:opt|basic` tags, `changed-examples.sh`.

- Triggers: `pull_request`; `push` to `main`; `workflow_dispatch` with input `example` (path, empty = all).
- Job `list` (checkout with `fetch-depth: 0`; base is the PR base SHA, on push `github.event.before`, on dispatch with empty input `all`; with an input, check it is in the example list and emit `["<path>"]` without calling the script) → job `test` (`if:` the list is not `[]`) (matrix, `fail-fast: false`): `smoke.sh` then `smoke.sh --basic`.
- Login and `docker tag`/`push` of the tested images only when the event is not `pull_request` and the ref is `refs/heads/main`. Secrets `DOCKERHUB_USERNAME`, `DOCKERHUB_TOKEN`, repository `optimized-dockerfiles`. `permissions: contents: read`.
- Pass the dispatch input through `env:`, never into `run:` text.

- [ ] Write workflow and doc. Run `actionlint` (`docker run --rm -v "$PWD":/repo -w /repo rhysd/actionlint`): no output.
- [ ] Push, open PR 2. All 24 matrix jobs pass on amd64 and no push step ran.
- [ ] Commit. Tell the owner that merging publishes all 48 images.

## PR 3: `harden/non-root-and-runtimes`

### Task 11: Non-root

**Files:** Modify `scripts/smoke.sh`, the Dockerfiles of react, vue, angular, nextjs and the four Python examples, `react`/`vue` `app.conf`

- [ ] Add to `smoke.sh` (opt only): fail if `docker run --rm --entrypoint id <image> -u` prints `0`; after healthy, `docker restart` and wait for healthy again. Run all: exactly those 8 fail.
- [ ] React, Vue: `nginxinc/nginx-unprivileged:1.27-alpine`, `listen 8080`, `EXPOSE 8080`.
- [ ] Angular, Next: `USER node`. Python: `useradd -m -u 10001 app`, `USER app`.
- [ ] Django: its source dir (SQLite) is owned by `app`.
- [ ] All 24 pass. Commit.

### Task 12: Runtime versions

**Files:** All `Dockerfile*`, `dotnet/*/*.csproj`, `ruby/*/Gemfile*`, `javascript/*/*/package.json` (`engines`, `@types/node`)

| From | To |
|---|---|
| `node:20*` | `node:24*` |
| `dotnet/sdk:8.0*`, `aspnet:8.0*`, `net8.0` | `10.0*`, `net10.0` (OpenApi 10.x, Swashbuckle 11.x, Grpc 2.85.0) |
| `ruby:3.3.0*`, `ruby '3.3.0'` | `ruby:3.4*`, `ruby '~> 3.4'`, lockfiles regenerated |
| `nginx-unprivileged:1.27-alpine` | `1.30-alpine` |

- [ ] One commit per language; `smoke.sh` for that language, both variants, passes after each. Open PR 3.

## PR 4: `upgrade/frameworks`

### Task 13: Upgrade the unsupported frameworks

**Files:** each affected example's manifest, lockfile, app and config code

Known targets (registry, 2026-12-27):

| Example | Now | Target |
|---|---|---|
| spring-boot | 3.2.1 | 4.2.x |
| quarkus | 3.6.4 | 3.40.x LTS (4.0 support ends 2027-01-01) |
| micronaut | 4.2.3 | 5.2.x |
| vertx | 4.5.1 | 5.2.x |
| express / fastify | 4.x | 5.x (with matching `@fastify/*`) |
| nestjs | 10 | 12 |
| angular | 20 | 22 |
| rails | 7.1 | 8.1 |
| hanami | 2.1 | 3.1 |
| grape | 2.0 | 4.3 |

For the other 14 (nextjs, svelte, react, vue, four Python, sinatra, four .NET packages), check the project's support policy. Every example ends on a supported line at its current patch; a major upgrade happens only if the installed line is unsupported. Record the finding with its URL in the PR description.

For each affected example, one commit:
- [ ] Before: `scripts/smoke.sh --probe "<its GET routes>" <dir> > "$TMPDIR/before.txt"`.
- [ ] If the current line is still supported per its project, only take its current patch; record why.
- [ ] Bump, regenerate the lockfile, follow the official migration guide.
- [ ] After: same probe; `diff` shows only version strings. Both variants pass. Commit.
- [ ] After the last one, open PR 4.

## PR 5: `docs/true-readme`

### Task 14: Measured sizes

**Files:** Create `scripts/sizes.sh`

**Interfaces — Produces:** `scripts/sizes.sh` prints a Markdown table `Framework | Optimized (MB) | Basic (MB) | Savings`, where size is the sum of compressed layer sizes in the image manifest (`docker buildx build --provenance=false --output type=oci,dest=…`), MB = 10^6 bytes, preceded by the date and platform.

- [ ] Write it; for `python/flask` both sizes are non-zero and smaller than `docker image inspect` `.Size`.
- [ ] Run for all 24. Commit.

### Task 15: READMEs and housekeeping

**Files:** `README.md`, 24 `*/README.md`, `LICENSE`, `.gitignore`, Dockerfile comments

- [ ] Root: 24 frameworks; real GitHub URL `firasmosbehi/optimized-dockerfiles`; table from `sizes.sh`; remove startup times; make Brotli, distroless, read-only filesystem, non-root, ports and probe examples match the images.
- [ ] Each example README: title, build, run (with required env), port, health URL, size. Nothing else.
- [ ] Add MIT `LICENSE` (copyright "Firas Mosbahi"); `.gitignore` (`.DS_Store`, `__pycache__/`, `*.pyc`, `node_modules/`); `git rm --cached` the tracked junk.
- [ ] Remove stale claims in Dockerfile comments.
- [ ] Check: `git grep -niE 'yourusername|brotli|distroless' -- ':!docs' ':!*lock*'` prints nothing; `git ls-files | grep -cE 'pyc|DS_Store'` is 0; each README run command works for its port. Commit, open PR 5.
