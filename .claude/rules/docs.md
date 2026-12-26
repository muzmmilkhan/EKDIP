---
paths:
  - "docs/**/*.md"
---
# Design docs

- File names: `NN-Name.md` (01-BRD, 02-PRD, 03-HLD, 04-LLD, 05-Delivery-Phases). Plans go in `docs/plans/`.
- Every doc starts with the metadata table: Document ID, Version, Status, Date, Owner, Related.
- Bump `Version` and `Date` when content changes materially.
- Keep requirement IDs stable (BR-xx, US-x.x, FR-xxx-xx). Retire an ID instead of reusing it.
- Traceability: a BRD requirement change must be reflected in the PRD; a PRD change in the HLD/LLD.
- Architecture decisions go in the ADR table (`03-HLD.md` §10) with a rationale.
- Use tables and ASCII diagrams; no external image links.
