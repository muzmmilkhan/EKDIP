# Product Requirements Document (PRD)
## Enterprise Knowledge & Decision Intelligence Platform (EKDIP)

| Field | Value |
|---|---|
| Document ID | EKDIP-PRD-001 |
| Version | 1.0 |
| Status | Draft for review |
| Date | 2026-12-26 |
| Owner | Product Manager |
| Related | [BRD](01-BRD.md) · [HLD](03-HLD.md) · [LLD](04-LLD.md) · [Delivery Phases](05-Delivery-Phases.md) |

---

## 1. Product Vision
> One place where any employee can ask a complex business question and get a **verified, cited answer** assembled from every relevant enterprise source — documents, databases and the relationships between people, services, customers, and decisions.

## 2. Personas

| Persona | Description | Key Jobs-to-be-Done |
|---|---|---|
| **Priya – Incident Manager (SRE)** | Runs incident response | "Which customers are hit by this outage? Who owns the dependent services? Has this happened before?" |
| **Marcus – Customer Success Manager** | Owns 40 enterprise accounts | "What incidents affected Acme last quarter and what did we promise them?" |
| **Elena – Business/Ops Analyst** | Builds reports for leadership | "Which projects are delayed, which teams own them, and what decisions led to the delay?" |
| **David – Engineering Manager** | Owns 6 services | "What decisions were made about Service X and why?" |
| **Sara – Compliance Officer** | Policy & audit | "Which policies apply to customer data in EU and who approved exceptions?" |
| **Admin – Platform Administrator** | Runs the platform | Connect sources, manage roles, monitor cost/quality |

## 3. User Stories & Acceptance Criteria

### Epic E1 — Ask & Answer
| ID | Story | Acceptance Criteria |
|---|---|---|
| US-1.1 | As a user, I ask a natural-language question and receive a synthesised answer. | Answer is streamed; first token/progress < 2 s; final answer in Markdown. |
| US-1.2 | As a user, I see citations for every claim. | Each claim has inline `[n]` markers; clicking opens source (doc page, SQL result table, graph path). |
| US-1.3 | As a user, I'm told when evidence is insufficient or conflicting. | Answer includes "Confidence" (High/Medium/Low) and an explicit "Gaps / Conflicts" section when applicable. |
| US-1.4 | As a user, I can view the research trace. | Expandable panel shows plan, sub-questions, agents invoked, sources, timings. |
| US-1.5 | As a user, I can ask follow-up questions that use prior context. | Pronouns/references ("those customers") resolve correctly using conversation memory. |
| US-1.6 | As a user, I can rate an answer and flag incorrect citations. | Thumbs up/down + reason; stored and visible to admins. |

### Epic E2 — Exploration
| ID | Story | Acceptance Criteria |
|---|---|---|
| US-2.1 | As a user, I can explore the knowledge graph around an entity. | Interactive graph view (1–3 hops), filter by entity/relationship type. |
| US-2.2 | As a user, I can open an entity profile (Service, Customer, Team, Person, Project, Decision). | Profile shows attributes, related entities, recent incidents/decisions, sources. |
| US-2.3 | As a user, I can search documents directly. | Hybrid search with filters (source, date, owner, type) and highlighted snippets. |

### Epic E3 — Dashboard & Insights
| ID | Story | Acceptance Criteria |
|---|---|---|
| US-3.1 | As a leader, I see an intelligence dashboard. | Widgets: recent incidents by service, top impacted customers, recent decisions, trending questions. |
| US-3.2 | As a user, I can save a research result as a report and share it. | Saved reports respect viewer permissions; export to PDF/Markdown. |
| US-3.3 | As a user, I can find and reuse previous research. | "Similar past research" suggested when a new question matches (similarity ≥ threshold). |

### Epic E4 — Memory & Personalisation
| ID | Story | Acceptance Criteria |
|---|---|---|
| US-4.1 | The system remembers my role, team, and preferences. | User memory visible/editable in settings; can be cleared. |
| US-4.2 | Org-wide facts (glossary, acronyms, canonical names) improve answers. | Admin-managed glossary used during query rewriting. |

### Epic E5 — Administration
| ID | Story | Acceptance Criteria |
|---|---|---|
| US-5.1 | As an admin, I connect and schedule data sources. | UI to add connector, credentials (via secret manager), schedule, status, last sync, error logs. |
| US-5.2 | As an admin, I manage users, roles and data access policies. | RBAC roles + ABAC attributes (department, region, classification). |
| US-5.3 | As an admin, I monitor usage, cost, latency, and quality. | Dashboards per tenant/BU; budget alerts. |
| US-5.4 | As an admin, I run evaluation suites. | Trigger eval run; compare scores between versions; block release if below gate. |
| US-5.5 | As compliance, I search the audit log. | Every query, retrieved sources, answer, and user are logged; exportable. |

## 4. Functional Requirements

### 4.1 Ingestion & Knowledge Processing
| ID | Requirement |
|---|---|
| FR-ING-01 | Connectors: File upload, S3/Blob/GCS, SharePoint, Confluence, Google Drive, Jira, ServiceNow, Salesforce, HRIS/IdP directory, PostgreSQL/MySQL read replicas, meeting transcripts (Teams/Zoom/Meet export). |
| FR-ING-02 | Incremental sync (change detection by hash/modified-time/webhooks); deletes propagate within freshness SLA. |
| FR-ING-03 | Parsing: PDF (incl. tables, OCR for scanned), DOCX, PPTX, HTML, Markdown, email, transcripts. |
| FR-ING-04 | **Semantic chunking**: structure-aware (headings/sections) + embedding-similarity breakpoints; target 300–800 tokens, overlap 10–15%; parent-child chunks. |
| FR-ING-05 | **Embeddings**: configurable model; batch embedding; model version stored per vector. |
| FR-ING-06 | **Entity extraction**: Customer, Service, Team, Person, Project, Incident, Decision, Policy, Product, Meeting, Document. |
| FR-ING-07 | **Relationship extraction**: e.g. `OWNS`, `DEPENDS_ON`, `USES`, `AFFECTED`, `DECIDED_IN`, `ATTENDED`, `MEMBER_OF`, `GOVERNS`, `MENTIONS`, `RESOLVED_BY`. |
| FR-ING-08 | **Entity resolution**: merge duplicates ("Svc-X", "Service X", "payments-api") using canonical IDs from systems of record + fuzzy/embedding matching. |
| FR-ING-09 | ACL capture: every chunk/node/row carries source permissions. |
| FR-ING-10 | PII detection and configurable redaction/masking. |

### 4.2 Retrieval
| ID | Requirement |
|---|---|
| FR-RET-01 | Vector search (cosine/HNSW) with metadata filters. |
| FR-RET-02 | **Hybrid search**: BM25/full-text + vector, fused with Reciprocal Rank Fusion (RRF). |
| FR-RET-03 | **Reranking** with cross-encoder (top 50 → top 8–12). |
| FR-RET-04 | **Multi-query retrieval**: generate 3–5 query reformulations. |
| FR-RET-05 | **Query decomposition** into sub-questions with dependencies (DAG). |
| FR-RET-06 | **Graph traversal**: Cypher generation from templates + LLM, bounded hops (≤ 4), path results as evidence. |
| FR-RET-07 | **Graph RAG**: community summaries for global/thematic questions; local entity-neighbourhood retrieval for specific ones. |
| FR-RET-08 | **SQL retrieval**: schema-aware text-to-SQL with semantic layer, validation (read-only, allow-listed schemas, LIMIT, timeout). |
| FR-RET-09 | **Multi-hop retrieval**: outputs of one step (e.g. service IDs) feed the next step (e.g. customers query). |
| FR-RET-10 | **Corrective retrieval (CRAG)**: grade retrieved evidence; if insufficient → rewrite query / switch source / broaden; max 2 correction loops. |
| FR-RET-11 | ACL filtering applied **before** results reach the LLM. |

### 4.3 Agents
| Agent | Responsibility |
|---|---|
| **Research Supervisor** | Classifies intent, decomposes query, plans, routes to agents, manages budget/loop limits, decides when evidence is sufficient. |
| **Document Agent** | Handles document-specific tasks: locate specific docs, read sections, extract tables, summarise long docs. |
| **Vector Retrieval Agent** | Multi-query + hybrid search + reranking over chunks. |
| **SQL Agent** | Text-to-SQL, validation, execution, result summarisation. |
| **Graph Agent** | Entity linking, Cypher generation, traversal, community summary lookup. |
| **Research Agent** | Iterative multi-hop investigation combining tools for open-ended sub-questions; previous-research memory lookup. |
| **Evidence Verification Agent** | Checks relevance, sufficiency, consistency, freshness; detects conflicts; triggers corrective retrieval. |
| **Answer Synthesis Agent** | Context engineering, writes final answer with citations; citation verification pass (claim ↔ evidence entailment). |

### 4.4 Memory
| Type | Content | Store | Retention |
|---|---|---|---|
| User memory | Role, team, preferences, frequently-used entities | PostgreSQL | Until user/admin clears |
| Conversation memory | Turns, resolved entities, rolling summary | Redis (hot) + PostgreSQL (durable) | 90 days (configurable) |
| Organisational memory | Glossary, acronyms, canonical entity names, curated facts | PostgreSQL + Neo4j | Indefinite, versioned |
| Previous research memory | Question, plan, evidence refs, answer, feedback, embedding | PostgreSQL + vector index | 1 year; invalidated when sources change |

### 4.5 Dashboard (Frontend)
- Pages: **Ask** (chat + research trace + evidence panel), **Explore** (graph explorer, entity profiles), **Search**, **Reports**, **Dashboard**, **Admin** (sources, users/roles, evals, usage/cost, audit).
- Streaming via Server-Sent Events (SSE).
- Accessibility: WCAG 2.1 AA.

## 5. Non-Functional Requirements

| Category | Requirement |
|---|---|
| Performance | P95: simple Q&A < 5 s; multi-agent research < 45 s; search < 800 ms; graph explore < 1.5 s. |
| Scalability | 500 concurrent users (pilot) → 5,000 (GA); 10M chunks; 50M graph edges. |
| Availability | 99.5% pilot, 99.9% GA; RPO ≤ 1 h, RTO ≤ 4 h. |
| Security | SSO (OIDC/SAML), MFA via IdP, RBAC+ABAC, TLS 1.2+, encryption at rest (KMS/Key Vault/Cloud KMS), secrets in cloud secret managers, OWASP ASVS L2, prompt-injection defenses. |
| Privacy | PII detection/redaction, data residency tagging, right-to-erasure workflow. |
| Observability | OpenTelemetry traces for every agent step; LLM tracing (LangSmith/Langfuse); metrics (Prometheus) & logs. |
| Quality | Offline eval (RAGAS-style metrics) on golden set as CI gate; online feedback monitoring. |
| Cost | Per-query token budget; semantic cache; model routing; cost per BU dashboards. |
| Portability | Runs on EKS, AKS, GKE; all infra via Terraform; no cloud-proprietary dependencies in app code (adapters only). |
| Maintainability | 80% unit test coverage on core services; typed Python (mypy) and TypeScript. |

## 6. Answer Format Specification
```
## Answer
<concise synthesised answer with inline citations [1][2]>

## Details
<structured sections / tables, e.g. Affected customers, Incidents, Owners, Decisions>

## Confidence: High | Medium | Low
## Gaps / Conflicts (if any)
## Sources
[1] Incident INC-2041 (ServiceNow) – 2026-08-14
[2] SQL: customers ⋈ subscriptions WHERE service_id='svc-x' (42 rows)
[3] Graph: (Service X)-[:DEPENDS_ON]->(Auth Svc)<-[:OWNS]-(Team Identity)
[4] "Q3 Architecture Review – minutes.pdf", p.4
```

## 7. Release Plan (Product View)
| Release | Content |
|---|---|
| **MVP (Alpha)** | Doc ingestion, hybrid search + rerank, single-agent RAG with citations, SSO, AWS dev/staging |
| **Beta (Pilot)** | SQL + Graph agents, supervisor, verification, memory, dashboard v1, pilot BUs |
| **GA v1.0** | All agents, corrective retrieval, admin/evals, multi-cloud prod (AWS+Azure+GCP), hardened security |
| **v1.x** | Slack/Teams bot, reports sharing, more connectors, data residency enforcement |

## 8. Success Metrics
- North-star: **# verified multi-source answers per week**.
- Quality: faithfulness, citation precision/recall, answer relevance, thumbs-up rate ≥ 80%.
- Efficiency: median time-to-answer, cost per query, cache hit rate ≥ 25%.
- Adoption: WAU, retention (W4), questions per user.

## 9. Open Questions
1. Final choice of primary vector store: pgvector (simplicity) vs Qdrant (scale) — see HLD decision ADR-02.
2. Which LLM provider(s) per cloud (data-residency driven)?
3. Neo4j Enterprise vs AuraDB managed per cloud?
4. Which BUs/sources are in the pilot?
