# Business Requirements Document (BRD)
## Enterprise Knowledge & Decision Intelligence Platform (EKDIP)

| Field | Value |
|---|---|
| Document ID | EKDIP-BRD-001 |
| Version | 1.0 |
| Status | Draft for review |
| Date | 2026-12-26 |
| Owner | Product / Business Sponsor |
| Related | [PRD](02-PRD.md) · [HLD](03-HLD.md) · [LLD](04-LLD.md) · [Delivery Phases](05-Delivery-Phases.md) |

---

## 1. Executive Summary

Enterprise knowledge is fragmented across PDFs, policy documents, relational databases, meeting notes, project trackers, ticketing systems, HR/employee directories, and CRM customer records. Employees spend a large share of their time searching for information, and leaders make decisions with incomplete evidence.

Basic vector-search RAG ("chat with your documents") answers simple lookup questions but fails on questions that require **relationships** and **multi-step reasoning**, for example:

> *"Which customers are affected by Service X, what incidents occurred during the last quarter, which teams own the services, and what decisions were made?"*

Answering this requires joining a service dependency graph (Graph), customer contracts (SQL), incident tickets (SQL/documents), team ownership (Graph/HR), and meeting decisions (documents) — then verifying and citing every claim.

EKDIP is a unified intelligence platform that combines **Vector RAG + Graph RAG + SQL retrieval + multi-agent orchestration + memory** to collect evidence from multiple sources before generating a cited, verifiable answer.

## 2. Business Problem

| # | Problem | Business Impact |
|---|---|---|
| P1 | Knowledge siloed across 8+ systems | Slow decisions; duplicated work |
| P2 | Keyword/vector search can't answer relational questions | Analysts manually stitch data across tools (hours per question) |
| P3 | No traceability of answers to sources | Low trust in AI output; compliance risk |
| P4 | Institutional knowledge lost when people leave | Repeated mistakes; re-litigated decisions |
| P5 | Incident impact analysis is manual | Longer MTTR, late customer communication, SLA penalties |
| P6 | Point AI tools per team | Inconsistent access control, cost sprawl |

## 3. Business Objectives

| ID | Objective | KPI | Target (12 months post-GA) |
|---|---|---|---|
| BO-1 | Reduce time to find cross-source answers | Median time-to-answer for multi-source questions | From ~2 hrs to < 2 min |
| BO-2 | Increase trust in AI answers | % answers with verified citations | ≥ 95% |
| BO-3 | Improve answer quality | Groundedness / faithfulness score (eval set) | ≥ 0.90 |
| BO-4 | Speed up incident impact analysis | Time to produce "affected customers" list | -70% |
| BO-5 | Adoption | Weekly active users / eligible employees | ≥ 40% |
| BO-6 | Preserve organisational knowledge | Decisions captured and searchable | ≥ 90% of recorded meetings |
| BO-7 | Secure by design | Access-control violations in answers | 0 |
| BO-8 | Cost control | Avg LLM+infra cost per answered query | ≤ target set in Phase 0 (e.g. $0.05) |

## 4. Scope

### 4.1 In Scope
- Ingestion from: PDFs/Office docs, policy repositories (SharePoint/Confluence/Google Drive), relational DBs (PostgreSQL and read replicas of operational DBs), meeting notes/transcripts, project tools (Jira), ticketing/ITSM (ServiceNow/Jira Service Management), employee directory (HRIS/Azure AD/Okta), CRM (Salesforce/HubSpot).
- Knowledge processing: semantic chunking, embeddings, entity and relationship extraction, knowledge-graph construction.
- Retrieval: vector, hybrid (BM25 + vector), reranking, graph traversal, text-to-SQL.
- Multi-agent research workflow (LangGraph) with evidence verification and citations.
- Memory: user, conversation, organisational, previous-research.
- Enterprise intelligence dashboard (web).
- Backend APIs (FastAPI), PostgreSQL + pgvector/Qdrant, Neo4j, Redis.
- Multi-cloud deployment on AWS, Azure, GCP using Terraform with dev/staging/prod environments.
- SSO, RBAC/ABAC, audit logging, observability, evaluation harness.

### 4.2 Out of Scope (v1)
- Writing back to source systems (e.g. auto-creating tickets) — read-only in v1.
- Mobile native apps.
- Real-time streaming analytics / BI replacement.
- Fine-tuning foundation models (prompting + retrieval only in v1).
- Customer-facing (external) access.

## 5. Stakeholders

| Stakeholder | Role | Interest |
|---|---|---|
| Executive Sponsor (CIO/CDO) | Funding, priorities | ROI, risk |
| Business Analysts / Ops Leaders | Primary users | Fast cross-source answers |
| SRE / Incident Managers | Primary users | Impact analysis, ownership |
| Customer Success / Account Mgrs | Users | Affected customers, history |
| Engineering Managers | Users | Service ownership, decisions |
| Legal / Compliance | Approver | Data protection, audit, retention |
| Information Security | Approver | Access control, data residency |
| Data Platform Team | Builder / owner | Connectors, pipelines |
| AI/ML Platform Team | Builder / owner | Agents, RAG, evals |
| Cloud/Platform Engineering | Builder / owner | Terraform, multi-cloud ops |

## 6. Business Requirements

| ID | Requirement | Priority |
|---|---|---|
| BR-01 | Users can ask natural-language questions spanning documents, databases and relationships, and receive a single synthesised answer. | Must |
| BR-02 | Every factual claim in an answer must cite its source (document/page, SQL query+rows, graph path). | Must |
| BR-03 | The system must verify evidence and state when evidence is insufficient or conflicting rather than guess. | Must |
| BR-04 | Answers must respect the user's existing permissions in source systems. | Must |
| BR-05 | The platform must ingest and keep current the in-scope sources (freshness SLA defined per source). | Must |
| BR-06 | Users can see the research steps (plan, sources consulted) behind an answer. | Should |
| BR-07 | The system remembers user preferences and conversation context, and reuses prior research. | Should |
| BR-08 | Decisions from meetings are extracted and linked to projects, services, and people. | Should |
| BR-09 | Administrators can manage sources, users, roles, and view usage/cost dashboards. | Must |
| BR-10 | The platform runs on AWS, Azure and GCP with reproducible, environment-specific infrastructure. | Must |
| BR-11 | All queries and answers are audit-logged with retention per policy. | Must |
| BR-12 | Users can give feedback on answers; feedback improves quality over time. | Should |
| BR-13 | Data residency: data may be pinned to a region/cloud per business unit. | Could (v1) / Must (v2) |
| BR-14 | Export answers/reports (PDF/Markdown) for sharing. | Could |

## 7. Assumptions
- Source systems expose APIs or read replicas with service accounts.
- An approved LLM provider (e.g. Anthropic Claude via direct API / AWS Bedrock / GCP Vertex AI; Azure OpenAI as alternate) is available under enterprise terms with no training on customer data.
- Identity is federated through a corporate IdP (Okta / Azure AD / Google Workspace) supporting OIDC/SAML.
- Initial pilot scope: 2–3 business units, ~500 users, ~1M documents, ~50 DB tables.

## 8. Constraints
- Must comply with internal data classification policy, GDPR/CCPA where applicable, SOC 2 controls.
- PII must not be sent to external services without an approved DPA; PII redaction where required.
- Budget and headcount as approved in Phase 0.
- Read-only access to source systems in v1.

## 9. Risks

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Hallucinated or wrong answers erode trust | Med | High | Evidence verification agent, mandatory citations, "insufficient evidence" responses, eval gates |
| Permission leakage via retrieval | Med | Very High | Document-level ACLs enforced at retrieval time, row-level security in SQL, security tests |
| Poor source data quality | High | Med | Data quality checks, entity resolution, source-owner feedback loop |
| LLM cost overrun | Med | Med | Caching, model routing (small vs large models), budgets & alerts |
| Multi-cloud complexity | High | Med | Cloud-agnostic Kubernetes core, Terraform modules per cloud, phased cloud rollout |
| Text-to-SQL produces harmful/expensive queries | Med | High | Read-only roles, query allow-list/validation, timeouts, row limits |
| Vendor lock-in | Med | Med | Abstraction layers for LLM, vector store, cloud |
| Low adoption | Med | High | Pilot champions, embed in existing workflows (Slack/Teams later), training |

## 10. Success Criteria for Go-Live
1. Golden evaluation set (≥ 300 questions incl. ≥ 100 multi-hop) achieves faithfulness ≥ 0.90, citation accuracy ≥ 95%, answer relevance ≥ 0.85.
2. Zero critical findings in security review and penetration test; zero ACL leakage in permission test suite.
3. P95 latency: simple queries < 5 s, complex multi-agent research < 45 s (streamed progress within 2 s).
4. 99.5% availability in pilot; 99.9% target for GA.
5. Pilot user satisfaction (CSAT) ≥ 4.0/5.

## 11. Cost–Benefit (Indicative)
- **Benefits:** analyst hours saved (questions/week × hours saved × loaded rate), reduced MTTR, reduced SLA penalties, faster onboarding.
- **Costs:** LLM/API usage, cloud infrastructure across 3 clouds, Neo4j/Qdrant licensing (if enterprise editions), build team, ongoing operations.
- A detailed model is a Phase 0 deliverable.

## 12. Approvals

| Name | Role | Signature | Date |
|---|---|---|---|
| | Executive Sponsor | | |
| | Head of Information Security | | |
| | Legal / Compliance | | |
| | Engineering Lead | | |
