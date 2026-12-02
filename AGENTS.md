# AGENTS.md

## Status (read first)
- **Archived on 2026-09-01**. No further releases, bug fixes, security fixes, or accepted PRs. Keep changes small/surgical only when explicitly requested.
- Security-sensitive/unfixed-by-design areas: command execution/runner/hooks (disabled by default; treat as shell access if enabled) and session/JWT handling (tokens not server-revocable). See `README.md` and `SECURITY.md`.

## Repo layout
- Go backend module `github.com/filebrowser/filebrowser/v2` (`go.mod`: Go 1.26.0; CI uses Go 1.26.x).
- Vue 3 + TypeScript frontend in `frontend/` (Node >=24, pnpm >=10; `packageManager` pinned in `frontend/package.json`).
- Frontend assets are embedded into the Go binary: `frontend/assets.go` has `//go:embed dist/*` behind `//go:build !dev`. Build frontend before backend when UI/assets change.

## Key commands
- Task runner: [Taskfile](https://taskfile.dev/) (`Taskfile.yml`).
  - `task build` — build frontend then backend.
  - `task build:frontend` — `pnpm install --frozen-lockfile && pnpm run build` in `frontend/`.
  - `task build:backend` — `go build` with version ldflags.
  - `task docs:cli:generate` — regenerates `docs/cli` via `go run . docs`; release flow depends on it.
- Backend:
  - `go mod download`
  - `go build ./...` / `go run .`
  - `go test --race ./...` (CI test command)
  - Single package/test: `go test ./http -run TestName` (use `./...` or specific package path).
  - Lint: `golangci-lint run` (`.golangci.yml`, v2, default standard + `gocritic`, `govet`, `revive`; `frontend/` excluded).
- Frontend (run in `frontend/`):
  - `pnpm install --frozen-lockfile`
  - `pnpm run dev` — Vite dev server; proxies `/api` to `http://127.0.0.1:8080` and `/api/command` WS to `ws://127.0.0.1:8080`.
  - `pnpm run build` — runs `typecheck` then `vite build`.
  - `pnpm run lint` / `pnpm run lint:fix`
  - `pnpm run format`
  - `pnpm run typecheck`
  - `pnpm run test` — `vitest run`; single file: `pnpm run test -- src/utils/__tests__/upload.test.ts`.

## Repo-specific gotchas
- `frontend/tsconfig.app.json` intentionally excludes several legacy Options API Vue files from typecheck; don't assume typecheck covers all `.vue` files.
- Vite production build uses custom asset URL handling (`window.__prependStaticUrl(...)` for JS, `[{[ .StaticURL ]}]` for HTML). Changes to asset loading/build output must stay compatible with Go static serving.
- Generated CLI docs live in `docs/cli`; update with `task docs:cli:generate` when command flags/help change.
- Translations are local files in `frontend/src/i18n`; Transifex integration is dead.
- Auth provider extension points are documented in `CONTRIBUTING.md` (`auth.Auther`, `cmd/config.go`, `storage/bolt/auth.go`).

## Testing conventions
- Reuse existing Go test harnesses before adding new ones (examples in HTTP tests: `signToken`, `scopedUserStorage`, `handle`, `customFSUser`, `mockUserStore`).
- Match surrounding style; prefer focused regression tests for bug/security fixes.

## Existing instruction files
- `.claude/CLAUDE.md` contains Claude-specific guidance, including a detailed security-advisory handling playbook. Read it when working on advisories/security reports.
