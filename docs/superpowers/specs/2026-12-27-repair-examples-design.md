# Repair the examples, then CI, hardening and README

## Why
The repo presents 24 frameworks as "production-ready". On 2026-12-27 (arm64,
Docker 29) only 11 of the 24 optimized images served traffic. The goal is that
every claim the repo makes is true and stays true.

## Goals
1. All 24 `Dockerfile` images build, start and report `healthy`.
2. All 24 `Dockerfile.basic` images build and answer HTTP (needed for size comparisons).
3. A script proves 1 and 2, and CI runs it on every pull request.
4. Optimized images run as non-root on supported runtimes and frameworks.
5. README figures are measured, not estimated.

## Non-goals and anti-goals
- No new frameworks or languages.
- No redesign of the demo apps; change app code only when the image needs it.
- No shared templates or generators: each example stays readable on its own.
- Failure: a check weakened or an example removed to turn the results green.
- `Dockerfile.basic` stays unoptimized on purpose (no hardening there).

## Constraints
- Public repo. A push to `main` publishes images to the owner's Docker Hub, so
  work happens on branches and the owner approves each merge.
- Local machine is arm64, CI is amd64; both must pass.
- Image tags stay `<name>-latest`, `<name>-<sha>`, `<name>-basic-latest`.

## Approaches
| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | Fix each example in place | Smallest diffs; repetition between examples stays |
| B | Rewrite from one template per language | Consistent, but a large rewrite of examples meant to be read alone |
| C | Keep the 11 working ones, mark the rest unfinished | Fastest; gives up 13 examples |

The owner chose "repair first" over starting new frameworks. A over B and C is
the author's call.

## Work, as five pull requests in this order

### 1. Smoke test and repairs
`scripts/smoke.sh <example-dir>`: build, run, wait for Docker health `healthy`,
remove the container, non-zero exit on failure, print the logs when it fails.
For `Dockerfile.basic`, poll the health URL from the host instead. No argument
means all examples. Every optimized Dockerfile gets a `HEALTHCHECK`.

Known causes (first failure only; more may appear behind them):

| Example | Cause | Fix |
|---|---|---|
| express, fastify, nestjs | no `package-lock.json` | generate and commit lockfiles |
| rails, sinatra, hanami, grape | lockfiles disagree with Gemfiles | regenerate with `bundle lock` in a container, with amd64 and arm64 Linux platforms |
| sinatra, grape, hanami | no compiler; gems install to `vendor/bundle`, runtime copies `/usr/local/bundle` | add `build-base`; copy from where gems are installed |
| rails | unverified: boot without `SECRET_KEY_BASE` | require it at run time; the smoke test passes a dummy value |
| grpc | `protoc` will not run on the Alpine SDK; Kestrel is HTTP/2 only, so `wget` cannot check health | Debian SDK build stage; second HTTP/1 port 8081 for `/health` |
| react, vue | Brotli directives, stock Nginx lacks the module | remove them; keep gzip |
| angular | Nginx config in the wrong folder, Brotli, wrong server filename, no runtime deps check | drop Nginx and run `server.mjs` with Node; `src/server.ts` already serves static files |
| flask | `PYTHONPATH` missing | set `/app/src` |
| fastapi | `uvicorn` binary not copied; no health route | copy the installed environment; add `/health` |
| nextjs | healthcheck refused on `localhost` | `ENV HOSTNAME=0.0.0.0` |
| svelte, vue, fastapi | no `HEALTHCHECK` | add one |

`Dockerfile.basic` was never built. Reading the files suggests, unverified:
Angular runs the wrong server filename; React, Vue and Svelte `vite preview`
and some Ruby `rackup` commands bind to localhost only; gRPC inherits the
HTTP/2-only setting; Ruby shares the broken lockfiles. PR 1 fixes these with
the smallest change, without hardening.

### 2. CI
- Matrix generated from the folders that contain a `Dockerfile`; no hand-kept
  list (today's filters point at old paths and omit 15 examples).
- Pull requests: smoke test changed examples, no push, no secrets. A change to
  the script or workflow tests all of them.
- `main`: push only the images that passed. Manual run takes one path or all.
- One build job replaces the duplicated manual job; update `WORKFLOW.md`.

### 3. Hardening and runtimes
- Non-root in every optimized image. React and Vue move to
  `nginxinc/nginx-unprivileged`, so their port becomes **8080** (was 80).
  Angular serves on **4000** (was 80). Django gets a writable path for SQLite.
- Node 20 → 24 LTS, .NET 8 → 10 LTS, Ruby 3.3.0 → 3.4, Nginx 1.27 → 1.30.
  Python 3.14 and Java 21 are still supported and stay.
- Framework dependencies change here only if they do not run on the new runtime.

### 4. Framework upgrades (owner's decision)
Every framework past free support moves to a supported major, with the app code
and config changes that needs. Check each of the 24 against endoflife.date or
the project's own policy; known out: Rails 7.1, NestJS 10, Spring Boot 3.2,
Angular 20. Lockfiles from PR 1 are regenerated. Behaviour of the demo
endpoints stays the same, and the smoke test must still pass. One commit per
framework.

### 5. README
- Say 24, fix placeholder usernames, ports, and the Brotli, distroless,
  read-only-filesystem and "all non-root" claims.
- Replace the size table with measured values for both variants, using one
  metric (compressed size per platform) and naming the date and architecture.
  Drop startup times unless measured.
- Add `LICENSE` (MIT, as the README says) and a root `.gitignore`; untrack the
  `.DS_Store` and `.pyc` files.
- Every example README (19 existing, about 4,200 lines, and the 5 missing) is
  the short form: build, run, port, health URL, measured size (owner's
  decision). Remove stale claims in Dockerfile comments too.

## Left to the builder
Exact Dockerfile lines, lockfile tool versions, script details, patch versions.

## Done when
`scripts/smoke.sh` passes for all 24 locally and in CI, `id -u` in every
optimized image is not 0, and each README size matches a measured run.
