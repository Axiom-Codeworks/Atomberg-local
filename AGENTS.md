# AGENTS.md — atomberg-local

## What this is
Small Python scripts and a guide for Atomberg fans over local LAN (UDP) and cloud API. Identify fans by MAC to IP via beacons, read state broadcasts, and send speed/power/LED commands.
`README.md` is the source of truth, based on the Atomberg OpenAPI spec and overview docs.

## Layout
- `atomberg_*.py` — root scripts: beacons, state, discovery, send-command; `tests/` — offline `unittest` smoke tests.
- `ci/` — `affected.sh`, `tests.map` (protected); `.github/` — `workflows/graph-freshness.yml` and its read-only gate.
- `Documentation/architecture/codebase-graph.json` — generated graph; `generator/` — `project_graph.py` plus extractors/manifest/diagnostics.
- `.cache-docs/` — cached `openapi.yaml`; root config: `graph.config.json`, `manifest.schema.json`, `graph-template-VERSION`.

## Test
- No build or install step is documented (no `package.json`, `Makefile`, or `pyproject` in `README.md`); scripts run directly with Python 3.
- Selected tests: `ci/affected.sh --lint`, `ci/affected.sh --all`, `ci/affected.sh <range>` (map: `ci/tests.map`); list with `--list <range>`.
- Smoke test: `python3 -B -m unittest discover -s tests` — every script compiles, imports with no network, and `--help` exits 0.
- Runtime only (per `README.md`): `python3 atomberg_listen_beacons.py --seconds 6`; `python3 atomberg_listen_state.py --seconds 8`; `python3 atomberg_send_command.py --ip <fan-ip> --speed 3`.
- Graph gate (not a build): `bash .github/tests/test-graph-freshness.sh`.

## Graph
- Rebuild and commit with the change: `python3 generator/project_graph.py build --root . --project atomberg-local --config graph.config.json --out Documentation/architecture/codebase-graph.json`.

## Rules
- Commit only: land work as a commit on the task branch for review.
- No secret values: secret names only; never print values, env, keys, or tokens.
- Stop and ask before touching a file not listed for the task or deleting any file.

## Release
- No package step: land changes by pull request to `main`; do not commit directly to `main`.

## Protected paths
- `.github/` and `ci/` — change only when the task explicitly names them, and keep changes minimal and reviewable.
