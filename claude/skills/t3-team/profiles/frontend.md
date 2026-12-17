# Profile: frontend (TypeScript / JavaScript)

- Split tasks by route, page or component. Shared UI primitives belong to one task or to the orchestrator.
- Hot files the orchestrator owns: `package.json`, the lockfile, router config, global styles and theme, shared types, API client, build config (vite/next/tsconfig).
- Setup in a new worktree: the repo's package manager install (`npm ci`, `pnpm install --frozen-lockfile`, `yarn install --frozen-lockfile` or `bun install`; pick from the lockfile).
- Checks (use the repo's scripts in `package.json`): type-check (`tsc --noEmit` or the script), lint, unit tests (vitest/jest), build. Playwright/Cypress only if already set up.
- Reviewer focus: type safety (no `any` escapes), accessibility (labels, roles, keyboard), loading/error/empty states, effects and stale closures, unnecessary re-renders, XSS (`dangerouslySetInnerHTML`, unescaped HTML), secrets in client code.
- QA: test behaviour through the UI (Testing Library), not implementation details. Do not start long-running dev servers unless needed; stop them when done.
