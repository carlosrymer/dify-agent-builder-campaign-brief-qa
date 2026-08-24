# PRD — Dify 1.16 Agent Builder / Campaign Brief QA

## Problem statement

Dify 1.16 (July 2026) shipped an Agent builder in the console, in open beta: set a base prompt,
upload Skills and files, connect tools and knowledge, and the agent runs in a Linux sandbox. The
pitch is that a competent non-engineer can build a working agent without writing agent code.

Two things about that are worth testing rather than assuming. First, whether an agent assembled
from those four primitives actually performs on a task where a vague answer is obviously wrong.
Second, whether it can be *operated* — Dify 1.16 self-hosted on Kubernetes with a managed
database, which is how anyone would run it past a laptop, and which no published Helm chart
supported at the time.

## Target user

A marketing-ops or RevOps lead at a B2B SaaS company who owns campaign compliance, has a written
rulebook, and reviews briefs by hand before creative kickoff. Secondarily, the platform engineer
who has to run the thing.

## Goals

- Build the agent **through Dify's UI**, using all four builder primitives — base prompt, uploaded
  Skill package, uploaded file, connected tool — and no agent code.
- Run Dify 1.16.1 on real Kubernetes against a real PostgreSQL, with the 1.16 agent services.
- Measure the agent against an answer key written **before** any run, scoring false positives as
  seriously as misses.
- Ship the Kubernetes and AWS path as something reviewable, and be explicit about which parts I
  actually ran.

## Non-goals

- A hosted public Dify instance. The console holds every model API key in the workspace and its
  first-run page creates the admin account.
- A model comparison. One model, one platform; nothing here separates their contributions.
- A benchmark. Three briefs, one run each, n=1.
- Production hardening: HA, failover, restore drills, cost tuning.

## Scope (MVP)

1. A Helm chart for Dify 1.16.1 covering the core services plus `agent_backend` and
   `local_sandbox`, with NetworkPolicies restating the isolation compose gets from internal bridge
   networks, and one Postgres serving the app schema, the plugin schema and a pgvector index.
2. A 12-rule brand-and-compliance rulebook, three campaign briefs, and a JSON answer key.
3. The agent, built in the UI: base prompt, `brief-audit` skill package, the rulebook as a file,
   the CurrentTime tool. Published, with its own web app URL.
4. Terraform for the EKS + RDS + ElastiCache + S3/IRSA shape.
5. A written record: measured results, the failure I hit, and screenshots plus a recording.

## User stories

- As a marketing-ops lead, I want to paste a campaign brief and get a per-rule verdict with the
  offending phrase quoted, so that I can fix the brief instead of guessing what legal will object to.
- As a marketing-ops lead, I want a clean brief to come back **clean**, so that the reviewer is
  worth using — every finding routes a brief to legal, so a false positive costs more than a miss.
- As a platform engineer, I want `helm install` to produce a working Dify 1.16 with a managed
  database, so that the agent builder is usable past one laptop.
- As a platform engineer, I want to know whether the agent can actually read its attachments,
  so that I am not shipping a reviewer that improvises the rulebook.

## Success criteria

**Did Dify 1.16's Agent builder deliver on its claim? Substantially yes, with one real caveat.**

| Criterion | Result |
|---|---|
| Agent built entirely in the UI, no agent code | **Met.** All four primitives used. |
| Precision ≥ 90% (a clean brief comes back clean) | **Met — 92.3%.** brief-01 CLEARED with zero findings; one FP on brief-03. |
| Recall ≥ 90% | **Met — 92.3%.** 12 of 13 expected findings; missed R12 on brief-02. |
| Both planted traps avoided | **Met.** Neither the analyst-report trap nor the permitted-exception trap fired. |
| Runs on Kubernetes with real Postgres | **Met.** 12/12 pods, 136 tables, pgvector 0.8.6. |
| Live on AWS | **Not met, by choice.** Terraform written and validated, never applied. |

**Where it fell short, plainly:**

- It **missed R12 on brief-02** — an unreleased feature described as "available today" — while
  claiming to have checked R12. A rule-walk contract stated in both the prompt and the skill did
  not reliably produce a complete rule walk.
- It produced **one false positive** on brief-03, calling a sponsored newsletter placement an
  email channel needing a sending domain and unsubscribe, despite the brief saying no email would
  be sent from company domains. Arguable, and scored against me.
- **The thing I would actually warn people about:** when the attachment path was broken, the agent
  did not error. It produced three confident, well-formatted audits citing rule numbers that did
  not exist in my rulebook, burning 27× the tokens silently retrying the fetch. Only a direct probe
  ("say exactly: I CANNOT READ THE FILE") revealed it. The three faults were mine — env var name
  mismatches and a Squid DNS quirk, all in my chart — but the degradation mode is the product's.

**On the builder's ergonomics:** the PROMPT field and the "build your agent by chatting" box are
similar enough that I typed my system prompt into the wrong one and only caught it from a
screenshot. The PREVIEW tab stayed disabled for the whole build, so I tested through the published
web app instead.

## Risks / open questions

- **n=1.** One run per brief, one model, one rulebook. The 92/92 numbers are a data point, not an
  estimate; I have no variance and cannot say how much is the model versus the platform.
- **My answer key is a judgement**, and brief-03's R4 disagreement is the honest evidence of that
  — a reasonable reviewer could score it my way or the agent's.
- **The AWS path is unproven.** Validation catches syntax and schema, not IAM trust policies, ALB
  annotations, or a parameter group that won't attach.
- **Open question:** does the incomplete rule walk improve with an explicit per-rule loop
  (one tool call per rule) instead of a prose instruction? That is the next thing I would test.
- **Open question:** how many self-hosted Dify agents are quietly in the broken-attachment state
  right now? Nothing in the console surfaces it.

## Timeline

One sitting. Roughly: chart authoring and getting Kubernetes running in a constrained sandbox
(the largest slice, including a runc/`oom_score_adj` fight that had nothing to do with Dify),
then building the agent in the UI, then the debugging detour that produced the main finding, then
Terraform and the write-up.
