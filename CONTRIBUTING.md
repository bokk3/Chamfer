# Contributing to Chamfer

Thank you for helping improve **Chamfer**! This repository is **Docker-first** and follows strict engineering invariants so workshop geometry and CNC code remain deterministic and safe.

---

## 1. Quick Start (Docker-First)

```bash
cp .env.example .env
# Set DEEPSEEK_MOCK=true for offline testing, or add DEEPSEEK_API_KEY
docker compose -f docker-compose.yml -f docker-compose.dev.yml up --build
```

The app runs on **http://127.0.0.1:8620** with live backend reload and persistent storage in `./data`.

### Optional Bare-Metal Dev Setup
- **Backend (Python 3.12 + `uv`):**
  ```bash
  cd backend
  uv sync --locked --extra dev --no-install-project
  uv run --locked --extra dev --no-install-project pytest -q
  ```
- **Frontend (Node 22.24 or newer in the Node 22 series):**
  ```bash
  cd frontend
  npm ci
  npm run typecheck && npm run build
  ```
  > **Important:** Never run `npm run build` concurrently with `pytest` - Vite empties `frontend/dist/` during a build, which breaks FastAPI SPA tests. Always run `pytest` first, then `npm run build`.

---

## 2. Architecture Compass

Before adding a new CAD feature, CAM operation, or UI panel, read:
1. [ARCHITECTURE.md](ARCHITECTURE.md) - Core B-Rep, schema-first, and security contracts.
2. [docs/ARCHITECTUUR_FILOSOFIE_V6.md](docs/ARCHITECTUUR_FILOSOFIE_V6.md) - The 8 design principles and 5-Layer decision tree (Layer 0 PMI → Layer 1 primitives → Layer 2 `ProfileGroove` → Layer 3 product families → Layer 4 Dual-Input).

### Non-Negotiable Rules
- **No mesh-to-STEP shortcuts:** All subtractive CAD output must be native `build123d` / OCCT B-Rep.
- **Deterministic first, AI second:** Vision/LLM proposes `PartSpec`; deterministic Python compiles geometry, enforces DFM, and generates NC/SOPs.
- **Hard CNC safety gates:** Never bypass `F = S × pitch` rigid-tap locking, `G50 Smax` before `G96`, `READY_FOR_CAM_REVIEW`, or the mandatory NC safety header.
- **Never commit secrets or workshop drawings:** Keep `.env`, `data/`, `wrangler.local.toml`, and `docs/Examples/` out of git.

---

## 3. Versioning & Releases (Strict SemVer 2.0.0)

Chamfer follows **Semantic Versioning 2.0.0** and is currently in pre-1.0 (`0.MINOR.PATCH`) while converging toward `1.0.0`:
- **`PATCH` (`0.7.x`):** bug fixes, CI/docs fixes, minor non-breaking tweaks.
- **`MINOR` (`0.x.0`):** new features, templates, CAM/3D-print capabilities, or schema additions.
- **`MAJOR` (`1.0.0`):** reserved for the first frozen production API & schema milestone.

Use Conventional Commits for merge titles so GitVersion can read the changes on `main`. While Chamfer is pre-1.0, `feat:` and breaking commits increment the minor version. Fixes and maintenance commits increment the patch version. The version rule for 1.0 is a separate project decision.

From the **Release Chamfer** workflow, select `main` and leave **publish** off to run the checks and preview the next version and notes. To publish, the owner runs the workflow again with **publish** on. Green checks are required for that run's commit. The workflow uploads the image by digest, scans and smoke-tests it, then signs and attests that digest. Only then does it publish the version and `latest` tags and create the Git tag and GitHub Release. The release includes the image digest. The repository's `VERSION` file is the fallback for local builds. Released images report the GitVersion result.

For deployments, use the digest from the completed GitHub Release. If the image job succeeds and the GitHub Release job fails, the owner can rerun the failed job in the same workflow run. If a security check fails, the candidate digest remains untagged. Fix the issue and rerun before releasing. If registry promotion stops after the exact version tag is written, verify the digest from the failed run and finish publishing that digest without rebuilding or replacing the version.

---

## 4. Pull Request Workflow

1. Create a topic branch from `main` (`feat/<topic>` or `fix/<topic>`).
2. Add focused unit/integration tests under `backend/tests/`.
3. Verify `pytest`, `frontend` build, and (if docs changed) `website` build.
4. Run `bash scripts/check-no-em-dashes.sh` from the repository root. See [AGENTS.md](AGENTS.md) for the punctuation rule.
5. Open a PR using the repository PR template. GitHub Actions checks the backend, frontend, website, Cloudflare gateway, and Docker image.

## 5. Dependency Updates

Commit dependency manifests and lockfiles together. For Python, run `uv lock --upgrade-package <package>` in `backend/` to update one package. For JavaScript, run `npm update <package>` in the affected package directory, then run its checks with a clean `npm ci`.

The website overrides SVGO's selector dependencies to use patched releases. Remove the overrides when SVGO accepts those versions directly and the website audit stays clear.

Dependabot covers the repository while hosted Renovate is being set up. To switch, grant the [Mend Renovate app](https://github.com/apps/renovate) access to Chamfer, then open a PR that enables `renovate.json` and removes `.github/dependabot.yml` together. Keep Dependabot alerts enabled and confirm the switch when Renovate creates its Dependency Dashboard or opens an update PR. Review and merge update PRs manually.
