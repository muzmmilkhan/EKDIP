# High-Level Design (HLD)
## Enterprise Knowledge & Decision Intelligence Platform (EKDIP)

| Field | Value |
|---|---|
| Document ID | EKDIP-HLD-001 |
| Version | 1.0 |
| Status | Draft for review |
| Date | 2026-12-26 |
| Owner | Solution Architect |
| Related | [BRD](01-BRD.md) · [PRD](02-PRD.md) · [LLD](04-LLD.md) · [Delivery Phases](05-Delivery-Phases.md) |

---

## 1. Architecture Overview

```
                                   ┌──────────────────────────────────────────┐
                                   │        Enterprise Intelligence UI         │
                                   │  Next.js/React · Ask · Explore · Reports  │
                                   │  Dashboard · Admin   (SSE streaming)      │
                                   └───────────────────┬──────────────────────┘
                                                       │ HTTPS (OIDC JWT)
                                   ┌───────────────────▼──────────────────────┐
                                   │     API Gateway / Ingress + WAF          │
                                   └───────────────────┬──────────────────────┘
                     ┌─────────────────────────────────┼──────────────────────────────────┐
                     │                                 │                                  │
          ┌──────────▼─────────┐          ┌────────────▼────────────┐          ┌──────────▼─────────┐
          │  Core API (FastAPI)│          │ Agent Orchestrator       │          │ Admin/Ingestion API│
          │ auth, chat, search,│─────────▶│ (FastAPI + LangGraph)    │          │ (FastAPI)          │
          │ entities, reports  │          │ Supervisor + 7 agents    │          │ sources, jobs, eval│
          └───┬─────┬─────┬────┘          └──┬──────┬──────┬───────┬─┘          └─────────┬──────────┘
              │     │     │                  │      │      │       │                      │
              │     │     │        ┌─────────▼┐ ┌───▼────┐ │  ┌────▼───────┐     ┌────────▼─────────┐
              │     │     │        │Retrieval │ │ SQL    │ │  │ LLM Gateway│     │ Ingestion Workers│
              │     │     │        │Service   │ │ Service│ │  │ (routing,  │     │ (Celery/Arq)     │
              │     │     │        │hybrid+   │ │text2sql│ │  │ caching,   │     │ parse·chunk·embed│
              │     │     │        │rerank    │ │guard   │ │  │ budgets)   │     │ extract·resolve  │
              │     │     │        └──┬───────┘ └──┬─────┘ │  └────┬───────┘     └──┬─────┬─────┬───┘
              │     │     │           │            │       │       │                │     │     │
   ┌──────────▼┐ ┌──▼─────▼──┐  ┌─────▼──────┐ ┌──▼──────┐ ┌▼──────────┐   ┌──────▼─┐ ┌─▼───┐ │
   │ PostgreSQL│ │  Redis    │  │ pgvector / │ │Enterprise│ │  Neo4j    │   │ Object │ │Queue│ │
   │ app+memory│ │ cache,    │  │ Qdrant     │ │ SQL read │ │ knowledge │   │ Storage│ │Redis│ │
   │ +audit    │ │ sessions, │  │ vectors    │ │ replicas │ │ graph     │   │S3/Blob/│ │/SQS │ │
   │ +FTS      │ │ rate-limit│  └────────────┘ └──────────┘ └───────────┘   │ GCS    │ └─────┘ │
   └───────────┘ └───────────┘                                               └────────┘         │
                                                                                                │
                   ┌────────────────────────────────────────────────────────────────────────────▼──┐
                   │ Source Connectors: SharePoint · Confluence · GDrive · Jira · ServiceNow ·       │
                   │ Salesforce · HRIS/IdP · Meeting transcripts · Operational DB replicas · Files   │
                   └─────────────────────────────────────────────────────────────────────────────────┘

   Cross-cutting: OpenTelemetry · Prometheus/Grafana · Langfuse (LLM traces) · Secrets Manager/Key Vault/
                  Secret Manager · KMS · Terraform · ArgoCD/GitHub Actions
```

## 2. Architectural Principles
1. **Evidence before answer** — no answer is synthesised without a verified evidence set.
2. **Security trimming at retrieval** — permissions enforced before any content reaches an LLM.
3. **Cloud-agnostic core** — Kubernetes + containers; cloud specifics isolated in Terraform modules and adapter interfaces.
4. **Pluggable components** — LLM, embeddings, reranker, vector store behind interfaces.
5. **Observable by default** — every agent step is a traced span with cost and latency.
6. **Bounded autonomy** — agents have step, time, and token budgets; deterministic fallbacks.
7. **Read-only to source systems** in v1.

## 3. Logical Components

| Component | Responsibility | Tech |
|---|---|---|
| Web UI | Ask/Explore/Search/Reports/Dashboard/Admin | Next.js 15, React, TypeScript, Tailwind, shadcn/ui, Cytoscape.js (graph), TanStack Query |
| API Gateway / Ingress | TLS, WAF, routing, rate limiting | Cloud LB + NGINX Ingress / Envoy |
| Core API | AuthN/Z, conversations, search, entities, reports, feedback | FastAPI, Pydantic v2, SQLAlchemy 2 |
| Agent Orchestrator | LangGraph state machine, agents, tools, streaming | LangGraph, LangChain core, FastAPI |
| Retrieval Service | Hybrid search, RRF fusion, rerank, ACL filter | FastAPI, pgvector/Qdrant client, cross-encoder |
| SQL Service | Semantic layer, text-to-SQL, validation, execution | sqlglot, SQLAlchemy, read-only roles |
| Graph Service | Entity linking, Cypher templates, traversal, community summaries | Neo4j 5, neo4j-python driver, GDS (Leiden) |
| LLM Gateway | Provider abstraction, model routing, semantic cache, budgets, PII guard | LiteLLM or in-house adapter |
| Ingestion Workers | Connectors, parsing, chunking, embedding, extraction, resolution | Celery/Arq workers, Unstructured/Docling, spaCy, LLM extraction |
| Memory Service | User/conversation/org/research memory | PostgreSQL, Redis, vector index |
| Eval Service | Golden set runs, metrics, regression gates | RAGAS-style metrics, pytest, LLM-as-judge |
| Observability | Traces, metrics, logs, LLM traces | OpenTelemetry, Prometheus, Grafana, Loki, Langfuse |

## 4. Data Architecture

### 4.1 Stores
| Store | Data | Notes |
|---|---|---|
| **PostgreSQL 16** | Users, roles, ACLs, sources, documents metadata, chunks text + FTS (`tsvector`), conversations, memory, reports, feedback, audit, eval results | Managed: RDS/Aurora · Azure Database for PostgreSQL Flexible · Cloud SQL / AlloyDB |
| **pgvector** (default) / **Qdrant** (scale option) | Chunk embeddings, research-memory embeddings, entity embeddings | ADR-02 |
| **Neo4j 5** | Knowledge graph: entities, relationships, provenance, community summaries | Neo4j AuraDB or self-managed on K8s (Helm) |
| **Redis 7** | Semantic/LLM cache, session & conversation hot memory, rate limits, job queue | ElastiCache · Azure Cache for Redis · Memorystore |
| **Object Storage** | Raw files, parsed artifacts, eval datasets, backups | S3 · Blob · GCS |
| **Enterprise SQL replicas** | Operational/business data queried by SQL Agent | Read-only service account, RLS |

### 4.2 Knowledge Graph Model (core ontology)
```
(:Customer)-[:SUBSCRIBES_TO]->(:Product)-[:RUNS_ON]->(:Service)
(:Service)-[:DEPENDS_ON]->(:Service)
(:Team)-[:OWNS]->(:Service)            (:Person)-[:MEMBER_OF]->(:Team)
(:Incident)-[:AFFECTED]->(:Service)    (:Incident)-[:IMPACTED]->(:Customer)
(:Incident)-[:RESOLVED_BY]->(:Person)  (:Meeting)-[:PRODUCED]->(:Decision)
(:Decision)-[:ABOUT]->(:Service|:Project|:Policy)
(:Person)-[:ATTENDED]->(:Meeting)      (:Project)-[:OWNED_BY]->(:Team)
(:Policy)-[:GOVERNS]->(:Service|:Product)
(:Document)-[:MENTIONS]->(any)         (:Chunk)-[:PART_OF]->(:Document)
```
Every node/edge carries: `source_system`, `source_id`, `extracted_from` (chunk ids), `confidence`, `valid_from/valid_to`, `acl_tags`.

### 4.3 Data Flow — Ingestion
```
Connector → Raw (object store) → Parse (layout/tables/OCR) → Clean + PII detect
  → Semantic chunking (parent/child) → Embeddings → Vector store + FTS
  → Entity & relationship extraction (LLM + NER + system-of-record mapping)
  → Entity resolution (canonical IDs) → Neo4j upsert (with provenance)
  → Community detection + summaries (scheduled) → Index ready event
```
Structured systems (CRM, ITSM, HRIS) map **directly** to graph nodes/edges via deterministic mappers (higher confidence than LLM extraction), and their tables are also exposed to the SQL Agent.

### 4.4 Data Flow — Query (Agentic RAG)
```
User question
  → Core API (auth, ACL context, conversation memory load)
  → Semantic cache check (Redis) ──hit──▶ verify freshness → return
  → Research Supervisor
       1. Intent classification (lookup / analytical / relational / global)
       2. Query rewriting with org glossary + conversation context
       3. Decomposition into sub-question DAG
       4. Check previous-research memory
  → Parallel/sequential agent execution per DAG:
       Vector Retrieval Agent · Document Agent · SQL Agent · Graph Agent · Research Agent
  → Evidence Verification Agent (grade relevance/sufficiency/conflict)
       └─ insufficient → corrective retrieval (rewrite / alternate source), max 2 loops
  → Answer Synthesis Agent (context engineering → draft → citation verification)
  → Stream answer + citations + trace → store research memory, audit log
```

### 4.5 Worked Example
*"Which customers are affected by Service X, what incidents occurred during the last quarter, which teams own the services, and what decisions were made?"*

| Step | Agent | Action | Output |
|---|---|---|---|
| 1 | Supervisor | Decompose into Q1 (dependent services), Q2 (affected customers), Q3 (incidents last quarter), Q4 (owners), Q5 (decisions) | DAG: Q1 → {Q2, Q3, Q4} → Q5 |
| 2 | Graph | Resolve "Service X" → `svc:payments-api`; traverse `DEPENDS_ON*1..3` upstream/downstream | 4 services |
| 3 | SQL | `customers ⋈ subscriptions ⋈ product_services WHERE service_id IN (...)` | 42 customers |
| 4 | SQL + Graph | Incidents in ITSM tables for those services, Q3 date range | 7 incidents |
| 5 | Graph | `(Team)-[:OWNS]->(Service)` | 3 teams |
| 6 | Vector + Document | Meeting notes/decision records mentioning services/incidents | 5 decisions with doc refs |
| 7 | Verification | Cross-check incident counts (SQL vs graph), freshness, conflicts | Sufficient; 1 conflict flagged |
| 8 | Synthesis | Structured answer with tables + citations | Final answer |

## 5. Agent Architecture (LangGraph)

```
              ┌──────────────┐
   START ───▶ │  Supervisor  │◀──────────────────────────────┐
              └──────┬───────┘                               │
          plan/route │ (Send API for parallel fan-out)       │
   ┌──────────┬──────┼─────────┬──────────┬───────────┐      │
   ▼          ▼      ▼         ▼          ▼           │      │
 Document  Vector   SQL      Graph     Research       │      │
  Agent    Agent    Agent    Agent      Agent         │      │
   └──────────┴──────┴─────────┴──────────┘           │      │
                     ▼                                │      │
            ┌──────────────────┐   insufficient       │      │
            │Evidence Verifier │──────────────────────┘──────┘ (corrective loop ≤ 2)
            └────────┬─────────┘
                     │ sufficient
            ┌────────▼─────────┐
            │ Answer Synthesis │ → citation verification → END
            └──────────────────┘
```
- **State**: shared typed state (question, plan, sub-tasks, evidence list, verdicts, budget, trace).
- **Checkpointing**: LangGraph Postgres checkpointer — enables resume, human-in-the-loop, and replay.
- **Parallelism**: independent sub-questions dispatched concurrently.
- **Guards**: max 12 agent steps, 60 s wall-clock, token budget per query; fallback to "partial answer + gaps".

## 6. RAG Techniques Mapping

| Technique | Where implemented |
|---|---|
| Modern / Advanced RAG | Query rewriting, parent-child chunks, reranking, context compression |
| Hybrid RAG | BM25 (Postgres FTS / Qdrant sparse) + dense vectors with RRF |
| Graph RAG | Local (entity neighbourhood) + global (community summaries) retrieval |
| Agentic RAG | LangGraph supervisor with tool-using agents |
| Multi-query retrieval | Vector Agent generates N reformulations |
| Query decomposition | Supervisor planner → sub-question DAG |
| Multi-hop retrieval | DAG dependencies pass entity IDs between steps |
| Corrective retrieval | Verifier grades → rewrite/switch source loop |
| Context engineering | Synthesis: dedupe, rank, compress, order evidence, token-budgeted prompt |
| Citation verification | Claim-level entailment check against cited evidence |

## 7. Security Architecture
- **Identity**: OIDC with corporate IdP; JWT validated at gateway and services; service-to-service mTLS (service mesh optional: Istio/Linkerd).
- **Authorisation**: RBAC (Viewer, Analyst, Admin, Compliance) + ABAC attributes (department, region, clearance). ACL tags propagated from sources onto chunks/nodes; filters injected into vector, FTS, Cypher, and SQL (Postgres RLS / per-user views).
- **LLM safety**: prompt-injection detection on retrieved content (content treated as data, delimited), output PII filter, tool allow-list, SQL read-only enforcement.
- **Data protection**: TLS 1.2+, encryption at rest with cloud KMS, customer-managed keys for prod, secrets in AWS Secrets Manager / Azure Key Vault / GCP Secret Manager via External Secrets Operator.
- **Audit**: immutable audit table + export to SIEM.
- **Network**: private subnets for data stores, private endpoints, egress allow-list to LLM providers.

## 8. Deployment Architecture (Multi-Cloud)

| Layer | AWS | Azure | GCP |
|---|---|---|---|
| Kubernetes | EKS | AKS | GKE |
| PostgreSQL + pgvector | RDS/Aurora PostgreSQL | Azure DB for PostgreSQL Flexible | Cloud SQL / AlloyDB |
| Redis | ElastiCache | Azure Cache for Redis | Memorystore |
| Neo4j | AuraDB (AWS) or EKS Helm | AuraDB (Azure) or AKS Helm | AuraDB (GCP) or GKE Helm |
| Qdrant (optional) | Qdrant Cloud / Helm | Qdrant Cloud / Helm | Qdrant Cloud / Helm |
| Object storage | S3 | Blob Storage | GCS |
| Secrets | Secrets Manager | Key Vault | Secret Manager |
| Registry | ECR | ACR | Artifact Registry |
| LLM (example) | Bedrock (Claude) | Azure OpenAI / Azure AI Foundry | Vertex AI (Claude/Gemini) |
| DNS / CDN | Route 53 / CloudFront | Azure DNS / Front Door | Cloud DNS / Cloud CDN |

**Topology options**
- *Active-active per region/BU* (recommended): each cloud runs a full stack serving its BUs/regions (data residency); a global DNS/traffic manager routes users. Shared Git-managed config; no cross-cloud synchronous DB replication.
- *Active-passive DR*: primary on one cloud, warm standby on another with async backups.

**Environments**: `dev`, `staging`, `prod` per cloud — separate accounts/subscriptions/projects, separate Terraform state, workspace-specific `tfvars`.

**Delivery**: GitHub Actions (build, test, scan, eval gate) → container registry → ArgoCD (GitOps) per cluster; Helm charts for services.

## 9. Non-Functional Design

| Concern | Approach |
|---|---|
| Latency | Parallel agents, streaming, semantic cache, small models for routing/grading, large model only for synthesis |
| Scale | HPA on API/agents/workers (KEDA on queue depth); read replicas; Qdrant sharding when > 20M vectors |
| Resilience | Retries with backoff, circuit breakers on LLM/source calls, multi-AZ data stores, PDBs |
| Backup/DR | PITR for Postgres, Neo4j daily backups to object store, Terraform-reproducible infra; RPO 1h / RTO 4h |
| Cost | Token budgets, caching, model routing, spot/preemptible nodes for workers, per-BU cost tags |

## 10. Key Architecture Decisions (ADRs)

| ADR | Decision | Rationale |
|---|---|---|
| ADR-01 | LangGraph for orchestration | Explicit state machines, checkpointing, parallel fan-out, human-in-loop |
| ADR-02 | pgvector default, Qdrant optional | pgvector minimises moving parts and allows SQL+vector joins with ACLs; Qdrant when scale/latency needs exceed pgvector |
| ADR-03 | Neo4j for graph | Mature Cypher, GDS algorithms (community detection), managed AuraDB on all three clouds |
| ADR-04 | Kubernetes as common runtime | Portability across EKS/AKS/GKE |
| ADR-05 | LLM gateway abstraction | Provider/model swap per cloud; central budgets & caching |
| ADR-06 | Deterministic mappers for structured sources | Higher accuracy than LLM extraction for CRM/ITSM/HRIS |
| ADR-07 | SSE for streaming | Simpler than WebSockets through enterprise proxies |
| ADR-08 | Terraform with per-cloud modules + shared interface | One workflow, cloud-specific implementations |
