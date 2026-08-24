# Architecture — Dify 1.16 Agent Builder / Campaign Brief QA

## Overview

Two things live in this repo: a Helm chart that runs Dify 1.16.1 on Kubernetes including the
services its Agent feature added, and the agent itself — prompt, skill package, rulebook, briefs
and answer key — as files you can rebuild it from.

I wrote the chart because no published one covers 1.16. The best-known community chart
(`BorisPolonsky/dify-helm`) tops out at app version **1.14.2**, which predates `agent_backend` and
`local_sandbox`. Without those two services the Agent builder is present in the console and
non-functional at runtime.

## System diagram

```mermaid
flowchart TB
  User([Browser]) --> ING[Ingress<br/>replaces the compose nginx]

  ING -->|"/, /explore"| WEB[web<br/>:3000]
  ING -->|"/console/api, /api, /v1,<br/>/files, /mcp, /triggers"| API[api<br/>:5001]
  ING -->|"/e/"| PD[plugin_daemon<br/>:5002]

  API --> PG[(PostgreSQL 16 + pgvector<br/>dify · dify_plugin · dify_vector)]
  API --> RD[(Redis<br/>broker · cache · agent state)]
  WRK[worker + beat<br/>Celery] --> PG
  WRK --> RD
  PD --> PG

  API -->|POST /runs<br/>AGENT_BACKEND_API_TOKEN| AB[agent_backend :5050<br/>NEW in 1.16]
  AB --> RD
  AB -->|model calls| PD
  AB -->|shellctl :5004| LS[local_sandbox<br/>NEW in 1.16]

  LS -.->|"all egress"| ASP[agent_ssrf_proxy<br/>Squid]
  ASP -->|"/agent-stub/* only"| AB
  AB -->|"/inner/api/agent-config/*<br/>INNER_API_KEY_FOR_PLUGIN"| API

  API --> SB[sandbox :8194<br/>code execution]
  SB -.->|"all egress"| SP[ssrf_proxy<br/>Squid]

  subgraph iso [NetworkPolicy-isolated]
    LS
    SB
  end
```

The dotted edges are the ones that matter. `local_sandbox` runs the agent's shell workspace, so
it is the one container in the stack executing model-directed commands. Compose keeps it off the
default network entirely; on Kubernetes that has to be re-stated as NetworkPolicy, or the
isolation is decorative.

## Components

| Component | Responsibility | Tech |
|---|---|---|
| `api` | Console + service API, migrations, agent run orchestration | Dify 1.16.1, Flask/gunicorn |
| `worker` / `worker_beat` | Async jobs and scheduled tasks | Celery on Redis |
| `web` | Console and the published agent web app | Next.js (SSR — needs its own egress) |
| `plugin_daemon` | Installs and runs plugins; all model calls go through it | Dify plugin daemon 0.6.3 |
| `sandbox` | Code-execution tool for workflows | dify-sandbox 0.2.15 |
| **`agent_backend`** | **1.16 Agent runtime: runs, SSE event stream, agent-stub config** | **Dify 1.16.1** |
| **`local_sandbox`** | **1.16 agent Linux shell workspace** | **Dify 1.16.1** |
| `ssrf_proxy` / `agent_ssrf_proxy` | Forced egress path for the two sandboxes | Squid |
| PostgreSQL | App schema, plugin schema, pgvector index — one instance, three databases | Postgres 16 + pgvector 0.8.6 |
| Redis | Celery broker, cache, agent run state (db 2) | Redis 6 / ElastiCache |

## Data flow

An audit run:

1. The browser posts to the published agent's web app, which reaches `api` through the Ingress.
2. `api` creates a run: `POST agent_backend:5050/runs`, authenticating with
   `AGENT_BACKEND_API_TOKEN`. It then holds an SSE stream of run events.
3. `agent_backend` starts the agent in `local_sandbox` over the shellctl channel on `:5004`.
4. The agent pulls its own configuration — **the uploaded rulebook and the skill package** —
   through `agent_ssrf_proxy` to `agent_backend`'s `/agent-stub/config/...`, which proxies to
   `api`'s `/inner/api/agent-config/...` using `INNER_API_KEY_FOR_PLUGIN`.
5. Model calls go `agent_backend → plugin_daemon → OpenAI`.
6. Events stream back to the browser; the run's tokens and wall clock are shown in the UI footer.

**Step 4 is the fragile one.** It crosses three services, two auth secrets under different env var
names, and a forward proxy — and when it fails, the agent still answers. See
[`agent/probe.md`](agent/probe.md).

## Deployment

### Local (verified)

k3s 1.31.5, single node, ingress-nginx, in-cluster Postgres and Redis, `storage.type=fs`.
`helm upgrade --install` → 12 pods running, 136 tables migrated, pgvector 0.8.6 active.

### AWS (written, not applied)

Terraform in [`infra/terraform/`](infra/terraform) for VPC (2 AZs, single NAT), EKS 1.31 with a
managed node group, RDS Postgres 16, ElastiCache Redis 7.1 with TLS and auth token, an S3 bucket,
and an IRSA role bound to the chart's ServiceAccount. `terraform validate` passes; the chart
renders and schema-validates against the AWS values.

The two shapes are the same chart:

| | Local | AWS |
|---|---|---|
| Postgres | StatefulSet, `pgvector/pgvector:pg16` | `postgresql.enabled=false` + RDS |
| Redis | StatefulSet | `redis.enabled=false` + ElastiCache, TLS on |
| Files | one RWO PVC shared by api+worker | `storage.type=s3` + IRSA |
| Scheduling | podAffinity pins worker to api's node (RWO) | constraint disappears |
| Ingress | ingress-nginx | ALB + ACM |
| Objects rendered | 33 | 26 |

RDS has no `initdb` hook, so the extra databases and the `vector` extension are a one-time manual
step: [`deploy/rds-bootstrap.sql`](deploy/rds-bootstrap.sql).

## What is verified, and what is not

Being precise about this, because "runs on Kubernetes" is easy to overclaim.

**Verified, by running it:**
- The chart deploys Dify 1.16.1 on real Kubernetes (k3s 1.31.5): 12/12 pods healthy.
- Real PostgreSQL 16: 136 tables migrated in `dify`, 13 in `dify_plugin`, pgvector 0.8.6 in
  `dify_vector`.
- The NetworkPolicies enforce. Measured from inside the agent sandbox:
  `local_sandbox → api:5001` fails to connect; `local_sandbox → agent_backend:5050` succeeds.
- The full agent path works end to end: an agent built in the UI, published, reachable at its own
  web app URL, running real audits against a real model, reading its uploaded rulebook.

**Not verified:**
- **Nothing was applied to AWS.** No EKS cluster, no RDS instance, no ALB. The Terraform passes
  `terraform validate` and the chart renders cleanly against the AWS values — that catches syntax
  and schema errors, not IAM trust-policy mistakes, ALB annotation drift, or an RDS parameter group
  that won't attach. Treat the AWS path as reviewed, not proven.
- Single-node, single-replica. No HA, no failover, no restore drill.
- One model (gpt-5.6), three briefs, one run each. Nothing here separates the platform's
  contribution from the model's, and n=1 per brief means no variance estimate.

## Tech choices & rationale

**Why my own Helm chart.** Not preference — necessity. The published charts predate 1.16's agent
services, and those services are the thing being trialed.

**Why pgvector rather than Weaviate.** Dify defaults to Weaviate. Consolidating on Postgres means
one stateful system instead of two, and on AWS it collapses to a single RDS instance serving the
app schema, the plugin schema and the vector index. Fewer moving parts, and it matches how someone
would actually run this.

**Why NetworkPolicies are in the chart, not left to the reader.** Compose expresses the agent
sandbox's isolation with `internal: true` bridge networks. Kubernetes pod networking is flat, so a
straight port of the compose file silently drops the guarantee — the container running
model-directed shell commands gets a direct route to the API. The policies restate it, and the
README shows the test that proves they hold.

**Why an `egress` block exists.** It started as a workaround for this build environment, which has
no direct internet egress and re-terminates TLS with its own CA. It stayed because a locked-down
VPC needs exactly the same thing. It taught me something worth keeping: with a proxy set, Node's
SSR fetches in the `web` container tried to reach the in-cluster `api` Service *through* the proxy
and got 502s, so the chart now appends its own Service names to `NO_PROXY` automatically.

**How the technology was actually used.** The agent was built in Dify's UI — prompt typed into the
PROMPT field, skill uploaded as a zip, rulebook uploaded as a file, tool added from the picker,
then published. I did not hand-write agent code and attribute it to the builder. The files in
[`agent/`](agent) are the source material I uploaded, not a reimplementation.

## Known limitations / tradeoffs

- **Single NAT gateway** in the Terraform: ~$32/month saved, an AZ-failure blast radius accepted.
  Wrong for production.
- **`admin_cidrs` defaults to empty** and the AWS ingress example pins `inbound-cidrs`. A Dify
  console open to the internet holds every model API key in the workspace, and its first-run page
  creates the admin account.
- **`db_multi_az = false`** by default — it roughly doubles the database bill.
- **RWO storage locally** forces api and worker onto one node via podAffinity. Fine for one node,
  wrong at scale; `storage.type=s3` is the answer and removes the affinity.
- **Squid logs via a sidecar.** Squid drops to the unprivileged `proxy` user and cannot open
  `/dev/stdout`, so it writes to an emptyDir that a busybox sidecar tails. Slightly ugly, and the
  reason `fsGroup: 13` is on those pods.
- **The upstream image tags are pinned** (`langgenius/dify-api:1.16.1` and friends) except
  `ubuntu/squid:latest` and `nginx`, which upstream also leaves floating.
