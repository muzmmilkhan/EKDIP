# EKDIP — Enterprise Knowledge & Decision Intelligence Platform

## Stack
Design phase: the repo currently holds only design docs in `docs/` (BRD, PRD, HLD, LLD, delivery phases). No application code yet.
Planned stack (see `docs/03-HLD.md` §3 and `docs/04-LLD.md` §1):
- Backend: Python, FastAPI, LangGraph (apps/api, apps/agents, apps/workers, packages/*)
- Frontend: Next.js + TypeScript (apps/web)
- Data: PostgreSQL + pgvector (Qdrant optional), Neo4j, Redis
- Infra: Terraform per cloud (infra/terraform), Helm + ArgoCD (deploy/)
- Monorepo layout as in `docs/04-LLD.md` §1.

## Commands
No manifests exist yet. Replace each TODO when the code lands (planned tools from `docs/04-LLD.md` §13):
- Python lint/format: `<TODO: e.g. ruff check . / ruff format --check .>`
- Python types: `<TODO: e.g. mypy .>`
- Python tests: `<TODO: e.g. pytest>`
- Web lint/types/tests: `<TODO: e.g. pnpm -C apps/web lint / typecheck / test>`
- Terraform: `<TODO: terraform fmt -check -recursive infra/terraform && terraform validate>`

## Conventions
- Design docs live in `docs/` as `NN-Name.md`, starting with a metadata table (Document ID, Version, Status, Date, Owner, Related links).
- Keep docs consistent with each other: a change to a requirement or design goes in the doc that owns it (BRD → PRD → HLD → LLD) and the docs that depend on it are updated to match.
- Architecture decisions are recorded as ADRs (table in `docs/03-HLD.md` §10); add an ADR rather than changing a design silently.
- Implementation follows the phases in `docs/05-Delivery-Phases.md`; don't build ahead of the current phase without a plan.

## Cost and delegation
- Finish one task before starting another; keep a session to one topic.
- Do not edit CLAUDE.md, `.claude/rules`, agents, skills or settings during a working session (it breaks the prompt cache). Change them between sessions.
- Batch questions to the user instead of asking one at a time.
- Use the skills: `/plan` (Opus planner), `/implement`, `/review`, `/consult-opus` (one narrow question), `/cost-report`.
- Send long command output (builds, test runs, logs) to the `log-triage` agent; don't paste it into the main context.
- Parallelise only independent work with separate file scopes, at most 3 agents, one worktree each (needs git).
- Commit only after review and green tests.
