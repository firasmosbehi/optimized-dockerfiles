# CI workflow

`.github/workflows/docker-build.yml` builds, smoke tests and publishes the examples.

## What gets built

| Event | Examples |
| --- | --- |
| Pull request | those changed since the PR base |
| Push to `main` | those changed by the push |
| Manual run | the `example` input (e.g. `python/flask`), or all if empty |

`scripts/changed-examples.sh` picks them. A change under `scripts/` or
`.github/workflows/` selects all of them; Markdown changes select none.
A new `<dir>/Dockerfile` is picked up without editing the workflow. Its folder
name must be unique, because it names the image tags.

Each example is one matrix job: `scripts/smoke.sh <dir>`, then
`scripts/smoke.sh --basic <dir>`. Both run locally too.

## Publishing

Only pushes to `main` and manual runs on `main` publish, and only after both
smoke tests pass. Pull requests never do. The tested images are pushed as:

```
<user>/optimized-dockerfiles:<name>-latest
<user>/optimized-dockerfiles:<name>-<sha>
<user>/optimized-dockerfiles:<name>-basic-latest
<user>/optimized-dockerfiles:<name>-basic-<sha>
```

Required repository secrets: `DOCKERHUB_USERNAME`, `DOCKERHUB_TOKEN`.

If a job fails on `main`, later pushes do not retry it unless they change the
same example. Run the workflow manually to publish it.

Do not re-run an old run on `main`: it rebuilds that run's commit and
republishes old code over `-latest`. Start a new manual run on `main` instead.
