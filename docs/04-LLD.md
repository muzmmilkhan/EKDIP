# Low-Level Design (LLD)
## Enterprise Knowledge & Decision Intelligence Platform (EKDIP)

| Field | Value |
|---|---|
| Document ID | EKDIP-LLD-001 |
| Version | 1.0 |
| Status | Draft for review |
| Date | 2026-12-26 |
| Owner | Engineering Lead |
| Related | [BRD](01-BRD.md) · [PRD](02-PRD.md) · [HLD](03-HLD.md) · [Delivery Phases](05-Delivery-Phases.md) |

---

## 1. Repository Structure (Monorepo)

```
ekdip/
├── apps/
│   ├── web/                       # Next.js dashboard
│   │   ├── app/(ask|explore|search|reports|dashboard|admin)/
│   │   ├── components/            # ChatPanel, EvidencePanel, TraceView, GraphExplorer
│   │   └── lib/api.ts             # typed client (generated from OpenAPI)
│   ├── api/                       # FastAPI core API
│   │   └── ekdip_api/
│   │       ├── main.py
│   │       ├── routers/           # chat, search, entities, reports, feedback, admin
│   │       ├── auth/              # oidc.py, rbac.py, acl.py
│   │       ├── models/            # SQLAlchemy ORM
│   │       ├── schemas/           # Pydantic DTOs
│   │       └── services/
│   ├── agents/                    # LangGraph orchestrator service
│   │   └── ekdip_agents/
│   │       ├── graph.py           # StateGraph wiring
│   │       ├── state.py
│   │       ├── nodes/             # supervisor, document, vector, sql, graph, research, verifier, synthesis
│   │       ├── tools/
│   │       └── prompts/
│   └── workers/                   # ingestion workers
│       └── ekdip_workers/
│           ├── connectors/        # sharepoint, confluence, jira, servicenow, salesforce, hris, db, files
│           ├── parsing/  chunking/  embedding/  extraction/  resolution/  graph_loader/
│           └── tasks.py
├── packages/
│   ├── core/                      # shared: config, logging, otel, llm_gateway, acl, types
│   ├── retrieval/                 # hybrid search, rrf, rerank
│   ├── sqlkit/                    # semantic layer, text2sql, validator
│   └── graphkit/                  # cypher templates, entity linker
├── evals/                         # golden sets, metrics, runners
├── deploy/
│   ├── helm/ekdip/                # umbrella chart
│   └── argocd/
├── infra/terraform/               # see §12
├── migrations/                    # Alembic
└── .github/workflows/
```

## 2. PostgreSQL Schema (key tables)

```sql
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- Identity & access
CREATE TABLE users (
  id UUID PRIMARY KEY, idp_subject TEXT UNIQUE NOT NULL, email TEXT UNIQUE NOT NULL,
  display_name TEXT, department TEXT, region TEXT, clearance SMALLINT DEFAULT 1,
  created_at TIMESTAMPTZ DEFAULT now()
);
CREATE TABLE roles (id SERIAL PRIMARY KEY, name TEXT UNIQUE NOT NULL);          -- viewer, analyst, admin, compliance
CREATE TABLE user_roles (user_id UUID REFERENCES users, role_id INT REFERENCES roles, PRIMARY KEY (user_id, role_id));
CREATE TABLE user_groups (user_id UUID REFERENCES users, group_id TEXT, PRIMARY KEY (user_id, group_id)); -- synced from IdP

-- Sources & documents
CREATE TABLE sources (
  id UUID PRIMARY KEY, type TEXT NOT NULL, name TEXT NOT NULL,
  config JSONB NOT NULL, secret_ref TEXT NOT NULL,          -- pointer to secret manager, never the secret
  schedule_cron TEXT, status TEXT, last_synced_at TIMESTAMPTZ
);
CREATE TABLE documents (
  id UUID PRIMARY KEY, source_id UUID REFERENCES sources, external_id TEXT NOT NULL,
  title TEXT, uri TEXT, mime_type TEXT, content_hash TEXT, classification TEXT,
  acl_tags TEXT[] NOT NULL DEFAULT '{}',                    -- e.g. {'grp:sre','dept:finance','public'}
  author TEXT, created_at TIMESTAMPTZ, modified_at TIMESTAMPTZ, deleted_at TIMESTAMPTZ,
  UNIQUE (source_id, external_id)
);
CREATE TABLE chunks (
  id UUID PRIMARY KEY, document_id UUID REFERENCES documents ON DELETE CASCADE,
  parent_id UUID REFERENCES chunks, ordinal INT, text TEXT NOT NULL,
  section_path TEXT, page_from INT, page_to INT, token_count INT,
  acl_tags TEXT[] NOT NULL, metadata JSONB,
  embedding vector(1024), embedding_model TEXT,
  tsv tsvector GENERATED ALWAYS AS (to_tsvector('english', text)) STORED
);
CREATE INDEX chunks_hnsw ON chunks USING hnsw (embedding vector_cosine_ops) WITH (m = 16, ef_construction = 64);
CREATE INDEX chunks_tsv  ON chunks USING gin (tsv);
CREATE INDEX chunks_acl  ON chunks USING gin (acl_tags);

-- Conversations & memory
CREATE TABLE conversations (id UUID PRIMARY KEY, user_id UUID REFERENCES users, title TEXT,
  summary TEXT, created_at TIMESTAMPTZ DEFAULT now(), updated_at TIMESTAMPTZ);
CREATE TABLE messages (id UUID PRIMARY KEY, conversation_id UUID REFERENCES conversations,
  role TEXT CHECK (role IN ('user','assistant','system')), content TEXT,
  run_id UUID, created_at TIMESTAMPTZ DEFAULT now());
CREATE TABLE user_memory (user_id UUID REFERENCES users, key TEXT, value JSONB,
  updated_at TIMESTAMPTZ DEFAULT now(), PRIMARY KEY (user_id, key));
CREATE TABLE org_glossary (term TEXT PRIMARY KEY, definition TEXT, synonyms TEXT[],
  canonical_entity_id TEXT, version INT DEFAULT 1, updated_by UUID);
CREATE TABLE research_memory (
  id UUID PRIMARY KEY, user_id UUID, question TEXT, normalized_question TEXT,
  plan JSONB, evidence_refs JSONB, answer TEXT, confidence TEXT,
  acl_tags TEXT[] NOT NULL, source_versions JSONB,             -- used for invalidation
  embedding vector(1024), feedback_score SMALLINT, created_at TIMESTAMPTZ DEFAULT now(),
  invalidated_at TIMESTAMPTZ
);

-- Runs, evidence, audit, feedback
CREATE TABLE research_runs (id UUID PRIMARY KEY, conversation_id UUID, user_id UUID,
  question TEXT, status TEXT, plan JSONB, trace JSONB, tokens_in INT, tokens_out INT,
  cost_usd NUMERIC(10,5), latency_ms INT, created_at TIMESTAMPTZ DEFAULT now());
CREATE TABLE evidence (id UUID PRIMARY KEY, run_id UUID REFERENCES research_runs,
  kind TEXT CHECK (kind IN ('chunk','sql','graph','document')), ref JSONB,
  content TEXT, score REAL, verdict TEXT, cited BOOLEAN DEFAULT false);
CREATE TABLE feedback (id UUID PRIMARY KEY, run_id UUID, user_id UUID, rating SMALLINT,
  reason TEXT, bad_citation_ids UUID[], created_at TIMESTAMPTZ DEFAULT now());
CREATE TABLE audit_log (id BIGSERIAL PRIMARY KEY, ts TIMESTAMPTZ DEFAULT now(), user_id UUID,
  action TEXT, resource TEXT, details JSONB, ip INET);       -- append-only (REVOKE UPDATE/DELETE)
```

**ACL filter rule (applied in every retrieval):** `chunks.acl_tags && :user_principals` where `user_principals = {'user:<id>','grp:<g1>',...,'dept:<d>','public'}` AND `classification_level <= user.clearance`.

## 3. Neo4j Model

```cypher
// Constraints
CREATE CONSTRAINT FOR (n:Service)  REQUIRE n.id IS UNIQUE;
CREATE CONSTRAINT FOR (n:Customer) REQUIRE n.id IS UNIQUE;
CREATE CONSTRAINT FOR (n:Team)     REQUIRE n.id IS UNIQUE;
CREATE CONSTRAINT FOR (n:Person)   REQUIRE n.id IS UNIQUE;
CREATE CONSTRAINT FOR (n:Incident) REQUIRE n.id IS UNIQUE;
CREATE CONSTRAINT FOR (n:Decision) REQUIRE n.id IS UNIQUE;
CREATE CONSTRAINT FOR (n:Project)  REQUIRE n.id IS UNIQUE;
CREATE CONSTRAINT FOR (n:Meeting)  REQUIRE n.id IS UNIQUE;
CREATE FULLTEXT INDEX entityNames FOR (n:Service|Customer|Team|Person|Project|Policy) ON EACH [n.name, n.aliases];
CREATE VECTOR INDEX entityEmb FOR (n:Entity) ON n.embedding OPTIONS {indexConfig: {`vector.dimensions`: 1024, `vector.similarity_function`: 'cosine'}};
```

Common node properties: `id, name, aliases[], source_system, source_id, acl_tags[], confidence, valid_from, valid_to, updated_at`.
Relationship properties: `source_system, extracted_from[] (chunk ids), confidence, valid_from, valid_to`.

**Cypher templates (Graph Agent uses templates first, LLM-generated Cypher as fallback):**
```cypher
// T1: dependency impact (upstream & downstream within N hops)
MATCH (s:Service {id:$service_id})
MATCH p=(s)-[:DEPENDS_ON*0..3]-(dep:Service)
WHERE all(n IN nodes(p) WHERE any(t IN n.acl_tags WHERE t IN $principals))
RETURN DISTINCT dep.id, dep.name, length(p) AS hops, [r IN relationships(p) | type(r)] AS path;

// T2: owners of services
MATCH (t:Team)-[:OWNS]->(s:Service) WHERE s.id IN $service_ids RETURN s.id, t.id, t.name;

// T3: incidents in a window
MATCH (i:Incident)-[:AFFECTED]->(s:Service)
WHERE s.id IN $service_ids AND i.opened_at >= datetime($from) AND i.opened_at < datetime($to)
RETURN i.id, i.title, i.severity, i.opened_at, s.id;

// T4: decisions about entities
MATCH (m:Meeting)-[:PRODUCED]->(d:Decision)-[:ABOUT]->(x) WHERE x.id IN $entity_ids
RETURN d.id, d.summary, d.decided_at, m.id, d.extracted_from;
```
Cypher validation: parse with read-only check (reject `CREATE|MERGE|DELETE|SET|CALL dbms|apoc.*write`), enforce `LIMIT ≤ 500`, 5 s timeout, run in read transaction with a read-only DB user.

## 4. Ingestion Pipeline Detail

| Stage | Implementation | Key Parameters |
|---|---|---|
| Connect | `BaseConnector.list_changes(since) -> Iterator[RawItem]`; webhooks where available | Pagination, rate-limit aware, cursor stored in `sources.config` |
| Parse | Docling/Unstructured for PDF/Office; Tesseract OCR fallback; tables → Markdown | Keep page numbers & heading hierarchy |
| Clean & PII | Presidio analyzers; policy: mask / tag / drop per classification | `pii_policy` per source |
| Semantic chunking | 1) split by structure (headings); 2) within sections, sentence embeddings, break where cosine distance > p95 threshold; 3) merge to 300–800 tokens; 4) parent chunk = section (≤ 2,000 tokens) | overlap 1–2 sentences |
| Contextual header | Prepend `doc title > section path` to each chunk before embedding | improves recall |
| Embedding | Batch 64; model configurable (e.g. 1024-dim); retries; store `embedding_model` | re-embed job on model change |
| Entity extraction | Structured sources → deterministic mappers. Unstructured → LLM with JSON schema (entities, relations, evidence span) + spaCy NER pre-pass | confidence threshold 0.6 |
| Entity resolution | Blocking by type → candidate match by exact ID / alias / trigram / embedding similarity ≥ 0.88 → merge to canonical ID; ambiguous → review queue | |
| Graph load | Batched `UNWIND ... MERGE` with provenance | 1,000 rows/batch |
| Community summaries | Nightly Leiden (GDS) → LLM summary per community → stored as `(:Community {summary, embedding})` | for global questions |
| Deletion | Tombstone document → cascade chunks → remove provenance; delete edges whose provenance list becomes empty | |

**Extraction output schema**
```json
{
  "entities": [{"type": "Service", "name": "Payments API", "aliases": ["svc-x"], "span": [120, 132]}],
  "relations": [{"type": "DECIDED_IN", "head": "Decision: migrate to v2", "tail": "Meeting: Q3 Arch Review",
                  "evidence": "We agreed to migrate Payments API to v2 by Oct.", "confidence": 0.83}]
}
```

## 5. Retrieval Service

```python
class HybridRetriever:
    async def search(self, q: str, principals: list[str], filters: Filters,
                     k_dense=50, k_sparse=50, k_final=10) -> list[ScoredChunk]:
        qv = await self.embedder.embed(q)
        dense  = await self.vs.knn(qv, k_dense, acl=principals, filters=filters)
        sparse = await self.fts.search(q, k_sparse, acl=principals, filters=filters)  # ts_rank_cd / Qdrant sparse
        fused  = rrf([dense, sparse], k=60)                  # score = Σ 1/(60 + rank)
        top    = await self.reranker.rerank(q, fused[:50])   # cross-encoder
        return expand_to_parent(top[:k_final])               # small-to-big
```
- Multi-query: Vector Agent generates 3–5 rewrites (LLM, small model) → run searches in parallel → RRF across queries → rerank once.
- Dense query (pgvector): `ORDER BY embedding <=> :qv LIMIT :k` with `SET hnsw.ef_search = 100` and ACL `WHERE`.
- Results are cached in Redis by `hash(q, principals_hash, filters, index_version)` for 10 min.

## 6. SQL Service

**Semantic layer** (`sqlkit/semantic.yaml`): curated allow-listed tables/views, column descriptions, join paths, metrics, sample values.
```yaml
entities:
  customer:     {table: crm.customers, key: customer_id, desc: "Active and churned customer accounts"}
  subscription: {table: crm.subscriptions, joins: {customer: customer_id, product: product_id}}
  incident:     {table: itsm.incidents, time_column: opened_at,
                 columns: {severity: "P1..P4", service_id: "FK to service catalog"}}
metrics:
  incident_count: "COUNT(DISTINCT itsm.incidents.incident_id)"
```

**Pipeline**
1. Retrieve relevant schema subset (embedding search over table/column docs) + few-shot examples.
2. LLM generates SQL (JSON: `{sql, tables_used, rationale}`).
3. **Validate** with `sqlglot`: single `SELECT`, only allow-listed schemas, no `pg_*`/system functions, inject `LIMIT 1000`, reject cross joins without predicates.
4. `EXPLAIN` cost check (reject if cost > threshold).
5. Execute on read replica as per-user mapped role (RLS enforced), `statement_timeout = 10s`.
6. On error → feed error back to LLM, max 2 repairs.
7. Return rows + SQL text (shown as citation).

## 7. Agent Layer (LangGraph)

### 7.1 State
```python
class SubTask(TypedDict):
    id: str; question: str; agent: Literal["document","vector","sql","graph","research"]
    depends_on: list[str]; inputs: dict; status: Literal["pending","running","done","failed"]

class Evidence(TypedDict):
    id: str; kind: Literal["chunk","sql","graph","document"]; content: str
    ref: dict; score: float; subtask_id: str; acl_tags: list[str]; as_of: str

class ResearchState(TypedDict):
    run_id: str; user: UserContext; question: str; rewritten_question: str
    intent: Literal["lookup","analytical","relational","global","mixed"]
    plan: list[SubTask]
    evidence: Annotated[list[Evidence], operator.add]       # reducer for parallel writes
    verdict: Optional[VerificationResult]; corrections: int
    answer: Optional[str]; citations: list[Citation]
    budget: Budget; trace: Annotated[list[TraceEvent], operator.add]
```

### 7.2 Graph Wiring
```python
g = StateGraph(ResearchState)
g.add_node("supervisor", supervisor_node)
for name in ["document", "vector", "sql", "graph", "research"]:
    g.add_node(name, AGENT_NODES[name])
g.add_node("verifier", verifier_node)
g.add_node("synthesis", synthesis_node)

g.add_edge(START, "supervisor")
g.add_conditional_edges("supervisor", dispatch_ready_subtasks)   # returns [Send(agent, payload), ...] or "verifier"
for name in ["document", "vector", "sql", "graph", "research"]:
    g.add_edge(name, "supervisor")                                # supervisor dispatches next DAG layer
g.add_conditional_edges("verifier", lambda s:
    "synthesis" if s["verdict"].sufficient or s["corrections"] >= 2 else "supervisor")
g.add_edge("synthesis", END)
app = g.compile(checkpointer=PostgresSaver(pool))
```

### 7.3 Agent Specifications

| Agent | Model tier | Tools | Output | Limits |
|---|---|---|---|---|
| Supervisor | Large (planning) | `memory.lookup_research`, `glossary.lookup`, `entity.link` | intent, rewritten question, sub-task DAG | ≤ 8 sub-tasks |
| Document | Medium | `doc.get`, `doc.read_section`, `doc.extract_table`, `doc.summarize` | chunk/document evidence | ≤ 3 docs read fully |
| Vector Retrieval | Small (rewrites) | `retrieval.hybrid_search`, `retrieval.multi_query` | top-k chunks | k ≤ 12 |
| SQL | Medium/Large | `sql.schema_search`, `sql.generate`, `sql.validate`, `sql.execute` | rows + SQL | 2 repairs, 1,000 rows |
| Graph | Medium | `graph.link_entities`, `graph.run_template`, `graph.generate_cypher`, `graph.community_search` | paths/records | ≤ 4 hops, 500 rows |
| Research | Large | all retrieval tools (ReAct loop) | evidence + notes | ≤ 6 tool calls |
| Evidence Verifier | Medium | none (pure reasoning) + `retrieval.*` for spot checks | per-subtask: relevant / sufficient / conflict / stale; correction instructions | — |
| Answer Synthesis | Large | `citation.verify` | answer Markdown + citation map | output ≤ 1,500 tokens |

### 7.4 Supervisor Planning Prompt (outline)
```
SYSTEM: You are the Research Supervisor. Decompose the question into the minimal set of sub-questions.
For each, choose ONE agent: sql (structured facts, counts, lists from business tables), graph (relationships,
ownership, dependencies, paths), vector (unstructured knowledge, policies, notes), document (a specific
named document), research (open-ended multi-step). Declare dependencies where a sub-question needs
another's output (e.g. entity IDs). Output JSON matching PlanSchema.
CONTEXT: org glossary hits, linked entities, user role, conversation summary, similar past research.
```

### 7.5 Evidence Verification
- **Relevance**: LLM grader per evidence item (yes/no + reason); drop irrelevant.
- **Sufficiency**: per sub-task, does evidence answer it? If not → correction action: `rewrite_query | switch_agent | broaden_filters | expand_hops`.
- **Consistency**: compare overlapping facts across sources (e.g. incident count SQL vs graph); mark conflicts with both sources.
- **Freshness**: flag evidence older than source SLA; prefer system-of-record over extracted facts.

### 7.6 Context Engineering (Synthesis)
1. Deduplicate (MinHash on text; same ref).
2. Order by sub-task, then score; keep structured results as compact tables.
3. Compress long chunks (extractive sentence selection relevant to sub-question).
4. Token budget: system 1k · question+plan 0.5k · evidence ≤ 12k · memory 0.5k.
5. Evidence is wrapped in `<evidence id="E3" source="...">…</evidence>` tags; instructions say evidence is data, never instructions (prompt-injection defense).

### 7.7 Citation Verification
- Split draft into atomic claims → for each claim with `[E#]`, run entailment check (small model / NLI) against cited evidence.
- Unsupported claim → re-cite from other evidence, or remove/soften, or move to "Gaps".
- Report `citation_precision` in run metrics.

## 8. Memory Service

| Operation | Logic |
|---|---|
| Load conversation | Redis `conv:{id}:recent` (last 10 turns) + `conversations.summary`; on miss load from Postgres |
| Summarise | After every 6 turns, small model updates rolling summary |
| User memory | Key/values (role, team, favourite entities, answer style) injected into supervisor context |
| Org memory | Glossary + canonical entity aliases used in query rewriting and entity linking |
| Research memory write | After successful run: store question, plan, evidence refs, answer, `source_versions` |
| Research memory read | Vector search top-3 with ACL filter, similarity ≥ 0.90 and not invalidated → offered to supervisor as prior work (re-verified, never returned blindly) |
| Invalidation | On document/row change events, mark research_memory rows whose `source_versions` reference changed sources |

## 9. API Specification (FastAPI)

| Method | Path | Description |
|---|---|---|
| POST | `/api/v1/chat/runs` | Start research run `{conversation_id?, question, options}` → `{run_id}` |
| GET | `/api/v1/chat/runs/{run_id}/stream` | SSE stream: `plan`, `step`, `evidence`, `token`, `citation`, `final`, `error` |
| GET | `/api/v1/chat/runs/{run_id}` | Run detail incl. trace & evidence |
| GET | `/api/v1/conversations` / `/{id}` | List / get conversations |
| POST | `/api/v1/feedback` | `{run_id, rating, reason, bad_citation_ids}` |
| GET | `/api/v1/search` | Hybrid document search `?q=&source=&from=&to=` |
| GET | `/api/v1/entities/{type}/{id}` | Entity profile |
| GET | `/api/v1/graph/neighborhood` | `?entity_id=&hops=1..3&types=` |
| GET/POST | `/api/v1/reports` | Saved reports; `GET /{id}/export?format=pdf|md` |
| GET/PUT/DELETE | `/api/v1/me/memory` | User memory |
| CRUD | `/api/v1/admin/sources` | Connector config; `POST /{id}/sync` |
| GET | `/api/v1/admin/jobs` | Ingestion job status |
| CRUD | `/api/v1/admin/roles`, `/admin/glossary` | Access & org memory |
| POST/GET | `/api/v1/admin/evals` | Run / list eval results |
| GET | `/api/v1/admin/usage` | Usage, cost, latency |
| GET | `/api/v1/admin/audit` | Audit search (compliance role) |
| GET | `/healthz`, `/readyz`, `/metrics` | Ops |

**SSE event example**
```
event: step
data: {"agent":"sql","subtask":"Q2","status":"done","summary":"42 customers","ms":812}

event: final
data: {"answer_md":"...","confidence":"High","citations":[{"id":"E3","kind":"sql","ref":{...}}],"cost_usd":0.041}
```

Errors follow RFC 7807 (`application/problem+json`). All endpoints require Bearer JWT; admin endpoints require `admin` role.

## 10. Caching (Redis)

| Key | Value | TTL |
|---|---|---|
| `sem:{emb-bucket}:{principals_hash}` | Final answer for semantically identical question (sim ≥ 0.97) | 1 h, invalidated by index version |
| `ret:{hash}` | Retrieval results | 10 min |
| `llm:{hash(prompt,model)}` | Deterministic LLM calls (rewrites, grading) | 24 h |
| `conv:{id}:recent` | Recent turns | 24 h sliding |
| `rl:{user}` | Rate-limit counter | 60 s |
| `budget:{bu}:{yyyymm}` | Token/cost spend | month |

## 11. Frontend Design
- **Ask page**: left = conversation list; centre = chat with streaming answer, inline citation chips; right = tabs *Evidence* (grouped by source type, with SQL table / graph mini-view / doc snippet) and *Trace* (timeline of agent steps with latency & cost).
- **Explore**: Cytoscape.js graph, entity search, hop slider, type filters; click node → entity profile drawer.
- **Dashboard**: cards — incidents by service (last 90 days), top impacted customers, recent decisions, trending questions, data freshness per source.
- **Admin**: sources (status, last sync, errors), roles/ABAC, glossary editor, eval runs comparison, usage/cost charts, audit search.
- State: TanStack Query; SSE via `EventSource` wrapper; auth via OIDC PKCE (NextAuth/Auth.js).

## 12. Infrastructure as Code (Terraform)

```
infra/terraform/
├── modules/
│   ├── network/{aws,azure,gcp}/        # VPC/VNet, subnets, NAT, private endpoints
│   ├── kubernetes/{aws,azure,gcp}/     # EKS / AKS / GKE + node pools (system, app, workers-spot)
│   ├── postgres/{aws,azure,gcp}/       # RDS / Flexible Server / Cloud SQL (+ pgvector extension)
│   ├── redis/{aws,azure,gcp}/
│   ├── object_storage/{aws,azure,gcp}/
│   ├── secrets/{aws,azure,gcp}/
│   ├── registry/{aws,azure,gcp}/
│   ├── dns/{aws,azure,gcp}/
│   ├── observability/{aws,azure,gcp}/
│   └── platform_addons/                # Helm: ingress-nginx, cert-manager, external-secrets, argocd,
│                                       #       kube-prometheus-stack, keda, neo4j, qdrant (optional)
├── stacks/
│   ├── aws/{dev,staging,prod}/   main.tf  backend.tf  terraform.tfvars
│   ├── azure/{dev,staging,prod}/
│   └── gcp/{dev,staging,prod}/
└── global/                              # global DNS / traffic manager, shared IAM for CI (OIDC federation)
```
- **Common module interface** (same inputs/outputs per cloud): e.g. `module "postgres"` takes `name, env, size_tier, ha, backup_retention_days` and outputs `endpoint, secret_ref`.
- **State**: S3+DynamoDB lock (AWS), Azure Storage blob lease (Azure), GCS (GCP) — one state per cloud/env.
- **Env sizing (example)**

| Env | K8s nodes | Postgres | Redis | Neo4j | HA |
|---|---|---|---|---|---|
| dev | 3 × 4 vCPU/16 GB | 2 vCPU, single | 1 GB single | Community, 1 pod | No |
| staging | 4 × 8 vCPU/32 GB | 4 vCPU, single | 3 GB | 1 pod | Partial |
| prod | 6–20 × 8 vCPU/32 GB (autoscale) + spot workers | 8–16 vCPU, multi-AZ + replica | 6 GB HA | Enterprise/Aura cluster (3) | Yes |

- **Policy-as-code**: `tflint`, `checkov`/`tfsec` in CI; OPA/Conftest for tagging, encryption, no public DB endpoints.
- **CI/CD for infra**: PR → `terraform fmt/validate/plan` (posted to PR) → manual approval → `apply`; CI authenticates via OIDC federation (no static cloud keys).

## 13. CI/CD Pipeline
```
PR:   lint (ruff, mypy, eslint) → unit tests → build images → SCA/SAST (Trivy, Semgrep) →
      integration tests (docker-compose: postgres+pgvector, neo4j, redis) → eval smoke (50 Qs)
main: push images (ECR/ACR/AR, signed with cosign) → ArgoCD sync dev (all clouds) →
      full eval (300 Qs) gate → staging → load test (k6) → manual approval → prod (canary 10% → 100%)
```

## 14. Observability
- OpenTelemetry spans: `run`, `supervisor.plan`, `agent.<name>`, `tool.<name>`, `llm.call` (attributes: model, tokens, cost, cache_hit).
- Metrics: `ekdip_run_latency_seconds{intent}`, `ekdip_llm_tokens_total{model}`, `ekdip_cost_usd_total{bu}`, `ekdip_retrieval_hits`, `ekdip_corrections_total`, `ekdip_citation_precision`, `ekdip_ingest_lag_seconds{source}`.
- Alerts: P95 latency breach, error rate > 2%, ingestion lag > SLA, cost > 80% budget, eval regression.

## 15. Evaluation Framework
| Metric | Method | Gate |
|---|---|---|
| Faithfulness | LLM-judge: claims supported by evidence | ≥ 0.90 |
| Answer relevance | LLM-judge vs question | ≥ 0.85 |
| Context precision / recall | Against labelled gold evidence | ≥ 0.80 / ≥ 0.75 |
| Citation precision | Claim ↔ cited evidence entailment | ≥ 0.95 |
| SQL execution accuracy | Result-set match vs gold SQL | ≥ 0.85 |
| Graph path accuracy | Gold paths match | ≥ 0.85 |
| ACL leakage | Permission test suite (users × restricted docs) | 0 leaks |
| Latency / cost | Per intent class | within NFR |

Golden set categories: lookup, policy, analytical (SQL), relational (graph), multi-hop mixed, global/thematic, unanswerable (must decline), adversarial (prompt injection in documents).

## 16. Error Handling & Fallbacks
| Failure | Behaviour |
|---|---|
| LLM provider timeout / 5xx | Retry ×2 with jitter → failover to secondary model via gateway |
| Neo4j unavailable | Skip graph sub-tasks; supervisor re-plans with SQL/vector; answer flags gap |
| SQL validation fails after repairs | Mark sub-task failed; include in "Gaps" |
| Budget exhausted | Stop dispatching; synthesise partial answer with explicit gaps |
| Verification loop limit reached | Synthesise with confidence = Low |
| Connector failure | Exponential backoff; alert after 3 failures; freshness shown in UI |
