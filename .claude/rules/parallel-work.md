# Parallel work

- Run in parallel only independent work: different packages (`apps/api`, `apps/agents`, `apps/workers`, `apps/web`, `packages/*`, `infra/terraform/<cloud>`), separate test files, reviews of separate PRs, searches in different directories.
- Run in sequence anything that touches the same file, an Alembic migration, a lock file (`pnpm-lock.yaml`, `uv.lock`/`poetry.lock`), shared config, generated code (OpenAPI client), the Postgres/Neo4j schema, or a shared Terraform module. Plan with `/plan`, then implement.
- Before starting, compare the file scopes of the tasks; if any overlap, run them in sequence.
- At most 3 agents at once unless the user approves more.
- One git worktree per parallel agent (`isolation: "worktree"`). Without a git repo, run in sequence.
- Give each agent an explicit file scope and forbid edits outside it.
- Use the cheapest tier that can do the task: haiku for search/logs, sonnet for code/tests/review, opus only for plans/architecture/one narrow question.
- Keep agent prompts short and stable so their prefixes cache well.
