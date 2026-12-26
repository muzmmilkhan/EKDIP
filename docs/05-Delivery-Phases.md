# Delivery Phases & Project Plan
## Enterprise Knowledge & Decision Intelligence Platform (EKDIP)

| Field | Value |
|---|---|
| Document ID | EKDIP-PLAN-001 |
| Version | 1.0 |
| Date | 2026-12-26 |
| Owner | Programme / Delivery Manager |
| Related | [BRD](01-BRD.md) · [PRD](02-PRD.md) · [HLD](03-HLD.md) · [LLD](04-LLD.md) |

---

## 1. Phase Overview (~36 weeks)

| Phase | Name | Duration | Weeks | Release |
|---|---|---|---|---|
| 0 | Discovery & Foundations | 3 wks | 1–3 | — |
| 1 | Core Platform & Infrastructure (AWS dev) | 4 wks | 4–7 | — |
| 2 | Document Ingestion & Advanced RAG | 5 wks | 8–12 | **MVP / Alpha** |
| 3 | Knowledge Graph & Graph RAG | 5 wks | 13–17 | — |
| 4 | SQL Retrieval & Multi-Agent Orchestration | 5 wks | 18–22 | — |
| 5 | Verification, Memory & Dashboard | 4 wks | 23–26 | **Beta / Pilot** |
| 6 | Multi-Cloud Deployment (Azure + GCP) | 4 wks | 27–30 | — |
| 7 | Hardening, Evaluation & Security | 3 wks | 31–33 | — |
| 8 | Pilot Feedback, Launch & Hypercare | 3 wks | 34–36 | **GA v1.0** |

```
Week:      1   4   8   12  13  17  18  22  23  26  27  30  31  33  34  36
Phase 0  ███
Phase 1      ████
Phase 2          █████
Phase 3                 █████
Phase 4                       █████
Phase 5                             ████
Phase 6                                 ████        (IaC modules start in Ph1, run in parallel)
Phase 7                                     ███
Phase 8                                        ███
```

## 2. Phase Details

### Phase 0 — Discovery & Foundations (Weeks 1–3)
**Goals:** confirm scope, sources, security posture, success metrics.
- Stakeholder interviews; finalise BRD/PRD; sign-off.
- Source inventory: owners, APIs, volumes, ACL models, freshness SLA.
- Data classification & PII policy with Legal/InfoSec; DPA for LLM provider.
- Build **golden evaluation set v0** (≥ 100 questions, incl. the Service X example) with gold answers & evidence.
- Architecture decisions: ADR-02 (pgvector vs Qdrant), LLM provider per cloud, Neo4j edition.
- Cost model & budget; team onboarding.

**Deliverables:** signed BRD/PRD, HLD v1, ADRs, source inventory, eval set v0, cost model.
**Exit criteria:** sponsor + InfoSec sign-off; pilot BUs selected.

### Phase 1 — Core Platform & Infrastructure (Weeks 4–7)
- Monorepo, coding standards, CI (lint, test, scan).
- Terraform modules (network, k8s, postgres, redis, object storage, secrets, registry) — **AWS dev & staging**; module interface designed for Azure/GCP.
- Helm umbrella chart; ArgoCD; External Secrets; cert-manager; observability stack (OTel, Prometheus, Grafana, Langfuse).
- FastAPI core API skeleton: OIDC auth, RBAC, users/roles, audit log, health endpoints.
- PostgreSQL schema + Alembic migrations; Redis; Neo4j dev instance.
- LLM Gateway (provider abstraction, budgets, tracing).
- Next.js shell with SSO login and layout.

**Deliverables:** running dev/staging on AWS via Terraform + GitOps; authenticated "hello" end-to-end.
**Exit criteria:** `terraform apply` reproducible from clean state; CI green; SSO works.

### Phase 2 — Document Ingestion & Advanced RAG (Weeks 8–12) → **MVP**
- Connectors: file upload, S3, SharePoint/Confluence (one first), Google Drive.
- Parsing (PDF/Office/OCR), PII detection, **semantic chunking** (parent/child), contextual headers.
- **Embeddings** pipeline; pgvector HNSW; Postgres FTS.
- **Hybrid search** + RRF + **cross-encoder reranking**; **multi-query retrieval**.
- ACL capture and enforcement at retrieval.
- Basic RAG chain with inline **citations**; SSE streaming; Ask page v1 + Search page.
- Eval harness wired into CI (faithfulness, relevance, context precision).

**Deliverables:** MVP: ask questions over documents with citations.
**Exit criteria:** faithfulness ≥ 0.85 on doc-only questions; 0 ACL leaks; P95 < 5 s.

### Phase 3 — Knowledge Graph & Graph RAG (Weeks 13–17)
- Ontology finalised; Neo4j constraints/indexes.
- Deterministic mappers: HRIS/IdP (people, teams), service catalog/CMDB (services, dependencies), CRM (customers, products), ITSM (incidents).
- LLM **entity & relationship extraction** from documents & meeting notes (decisions, attendees).
- **Entity resolution** & canonical IDs; review queue UI (admin).
- **Graph traversal** service: Cypher templates + guarded LLM Cypher.
- **Graph RAG**: local neighbourhood retrieval + community detection & summaries.
- Explore page: graph explorer + entity profiles.

**Deliverables:** populated knowledge graph with provenance; Graph Agent prototype.
**Exit criteria:** entity resolution precision ≥ 0.90 on sample; graph path accuracy ≥ 0.80.

### Phase 4 — SQL Retrieval & Multi-Agent Orchestration (Weeks 18–22)
- Semantic layer for allow-listed business tables; read-only roles + RLS.
- **SQL Agent**: schema retrieval, text-to-SQL, sqlglot validation, EXPLAIN check, repair loop.
- **LangGraph** orchestrator with Postgres checkpointer.
- **Research Supervisor**: intent classification, query rewriting, **query decomposition** (DAG), routing, budgets.
- Document, Vector Retrieval, Graph, Research agents as nodes; parallel fan-out; **multi-hop** passing of entity IDs.
- Trace streaming to UI (plan & step events).

**Deliverables:** end-to-end multi-source answer for the Service X example question.
**Exit criteria:** SQL execution accuracy ≥ 0.80; multi-hop eval subset faithfulness ≥ 0.85; P95 complex < 60 s.

### Phase 5 — Verification, Memory & Dashboard (Weeks 23–26) → **Beta / Pilot**
- **Evidence Verification Agent**: relevance, sufficiency, conflict, freshness; **corrective retrieval** loop.
- **Answer Synthesis Agent**: context engineering, structured answer format, confidence, gaps.
- **Citation verification** (claim-level entailment).
- **Memory**: conversation (Redis+PG, rolling summary), user memory, org glossary, previous-research memory with invalidation.
- Semantic cache.
- Dashboard page, Reports (save/share/export), feedback capture.
- Admin: sources, jobs, glossary, usage/cost.
- Pilot launch with 1–2 BUs (~100 users) on AWS staging/prod.

**Deliverables:** Beta in pilot users' hands.
**Exit criteria:** citation precision ≥ 0.93; faithfulness ≥ 0.88; pilot CSAT baseline collected.

### Phase 6 — Multi-Cloud Deployment (Weeks 27–30)
- Implement Terraform modules for **Azure** (AKS, PG Flexible, Azure Cache, Blob, Key Vault, ACR) and **GCP** (GKE, Cloud SQL/AlloyDB, Memorystore, GCS, Secret Manager, Artifact Registry).
- Stacks for `dev/staging/prod` on each cloud; per-cloud LLM provider config in gateway.
- Neo4j (AuraDB or Helm) per cloud; backup/restore jobs.
- Global DNS/traffic routing; data-residency tagging by BU.
- ArgoCD app-of-apps across 9 clusters (3 clouds × 3 envs); policy-as-code (checkov, OPA).
- DR runbook and failover drill.

**Deliverables:** identical platform running on AWS, Azure, GCP.
**Exit criteria:** full eval suite passes on all three clouds; DR drill meets RPO 1 h / RTO 4 h.

### Phase 7 — Hardening, Evaluation & Security (Weeks 31–33)
- Golden set expanded to ≥ 300 Qs (≥ 100 multi-hop, unanswerable, adversarial).
- Penetration test; prompt-injection red-teaming; ACL leakage suite.
- Load testing (k6) to 5,000 users; autoscaling tuning (HPA/KEDA).
- Cost optimisation: model routing, cache hit rate, spot nodes.
- Runbooks, SLOs, on-call rotation, alert tuning.
- Compliance evidence pack (audit logging, retention, encryption, access reviews).

**Exit criteria:** all BRD go-live criteria (§10 of BRD) met; zero critical/high security findings open.

### Phase 8 — Pilot Feedback, Launch & Hypercare (Weeks 34–36) → **GA v1.0**
- Incorporate pilot feedback; fix top issues.
- Training material, user guides, admin guide, champions network.
- Production cut-over on all clouds; staged rollout by BU.
- 2-week hypercare; daily quality/cost review; v1.x backlog (Slack/Teams bot, more connectors, write-back actions).

**Exit criteria:** GA sign-off; handover to BAU operations.

## 3. Team Structure (indicative)

| Role | FTE |
|---|---|
| Product Manager | 1 |
| Solution Architect | 1 |
| Tech Lead / Engineering Manager | 1 |
| Backend Engineers (FastAPI, ingestion) | 3 |
| AI/ML Engineers (RAG, agents, evals) | 3 |
| Data / Knowledge Graph Engineer | 2 |
| Frontend Engineers | 2 |
| Platform / DevOps (Terraform, K8s, multi-cloud) | 2 |
| QA / Test Automation | 1 |
| Security Engineer (part-time) | 0.5 |
| UX Designer | 0.5 |
| **Total** | **~17** |

## 4. RACI (key activities)

| Activity | Sponsor | PM | Architect | Eng Lead | AI/ML | Platform | InfoSec | Legal |
|---|---|---|---|---|---|---|---|---|
| BRD/PRD sign-off | A | R | C | C | C | I | C | C |
| Architecture (HLD/LLD) | I | C | A/R | R | C | C | C | I |
| Data access & PII policy | A | C | C | I | I | I | R | R |
| RAG/agent quality & evals | I | C | C | A | R | I | I | I |
| Multi-cloud infra | I | I | C | A | I | R | C | I |
| Security testing | I | I | C | C | C | C | A/R | I |
| Go-live decision | A | R | C | C | C | C | C | C |

R = Responsible, A = Accountable, C = Consulted, I = Informed

## 5. Milestones & Gates

| Milestone | Week | Gate Criteria |
|---|---|---|
| M0 – Scope sign-off | 3 | BRD/PRD/HLD approved |
| M1 – Platform foundation | 7 | IaC + CI/CD + SSO working on AWS |
| M2 – MVP | 12 | Doc RAG with citations, eval ≥ 0.85 |
| M3 – Graph live | 17 | KG populated, graph accuracy ≥ 0.80 |
| M4 – Agentic multi-source | 22 | Service X example answered end-to-end |
| M5 – Pilot | 26 | Beta live with pilot users |
| M6 – Multi-cloud | 30 | All 3 clouds passing eval suite |
| M7 – Production readiness | 33 | Security + load + eval gates passed |
| M8 – GA | 36 | Launch sign-off |

## 6. Key Dependencies
- Service accounts & API access for each source system (owners engaged in Phase 0).
- IdP app registration (OIDC) and group sync.
- Cloud accounts/subscriptions/projects for 3 clouds × 3 environments.
- LLM provider contracts per cloud region.
- Service catalog/CMDB quality (critical for dependency graph).

## 7. Top Delivery Risks

| Risk | Mitigation |
|---|---|
| Source access delays | Start access requests in Phase 0; mock/synthetic data to unblock dev |
| Graph quality depends on CMDB accuracy | Data-quality report to owners; confidence scores; human review queue |
| Multi-cloud doubles ops load | Common module interfaces; build AWS first, then port; GitOps everywhere |
| Agent latency too high | Parallel fan-out, small models for routing/grading, caching, streaming |
| Scope creep | Strict MoSCoW; v1.x backlog; change control via PM |
