# Dify 1.16 Agent Builder — Campaign Brief QA

**Try it live: [https://carlosrymer.github.io/dify-agent-builder-campaign-brief-qa/](https://carlosrymer.github.io/dify-agent-builder-campaign-brief-qa/)**

I built a marketing-compliance agent entirely through Dify 1.16's new in-UI Agent builder — no
agent code — and ran it on Kubernetes against a real Postgres. It scored 92% precision and 92%
recall against a hand-written answer key. It also spent three runs confidently auditing a
rulebook it could not actually open, because of three faults in *my* deployment that nothing in
the product surfaced.

> **On the live link:** the page above is the write-up, screenshots and the walkthrough recording.
> It is not a hosted Dify instance. A Dify console holds every model API key in the workspace and
> its first-run page creates the admin account, so I am not putting one on the public internet.
> Everything here is reproducible from this repo in about ten minutes.

## What this showcases

**Technology:** Dify 1.16.1 — the open-source LLM app platform whose 1.16 release put an **Agent
builder in the UI**, in open beta: you set a base prompt, upload Skills and files, connect tools
and knowledge, and the agent runs in a Linux sandbox.

The claim I wanted to test is the one from Dify's own release notes — that you can construct a
working agent through the UI by setting a base prompt, uploading Skills and files, and connecting
tools. So I picked a task where a vague answer is obviously wrong, wrote the answer key **before**
running anything, and measured.

**The headline result is not about the model.** With everything wired correctly, the agent is good:
92.3% precision, 92.3% recall over 13 expected findings across three briefs, and it did not fall for
either trap I planted. The interesting part is what happened before that.

### The silent-failure finding

Dify 1.16 splits one shared secret across **three different environment variable names** — the
plugin daemon reads `DIFY_INNER_API_KEY`, the agent backend reads `DIFY_AGENT_INNER_API_KEY`, and
the api/worker read `INNER_API_KEY_FOR_PLUGIN`. My chart set the first two and missed the third.
Separately, the api authenticates to the agent backend with `AGENT_BACKEND_API_TOKEN` while the
backend reads the same value as `DIFY_AGENT_API_TOKEN`. And the agent's sandbox fetches its files
through a Squid proxy that will not expand a single-label Kubernetes Service name.

Each of those breaks the path by which an agent pulls its own attached files and skills. None of
them stops the agent from answering. So it answered — three times, confidently, in the right output
format — against a generic marketing-compliance prior instead of my actual rulebook:

| | Before the fix | After the fix |
|---|---|---|
| Verdict on the **clean control** brief | BLOCKED (false positive) | CLEARED ✅ |
| Rule IDs | invented; an R1-type argument filed under R3 | correct |
| Rules actually walked | 11, then 10, then 12 | 12, 12, 12 |
| Tokens across 3 briefs | 655,831 | **24,289** (27× fewer) |
| Wall clock across 3 briefs | 310.9s | **46.7s** (6.7× faster) |

The 27× token difference is the tell: the agent was silently retrying a file fetch that was 503-ing
at the proxy and 404-ing at the inner API, then answering anyway. The only reason I caught it is
that I asked it directly:

> *"Open the rulebook file in your files and list every rule ID with its exact heading, verbatim.
> If you cannot open the file, say exactly: I CANNOT READ THE FILE."*

It said **I CANNOT READ THE FILE**. Nothing in the console had said so — not the builder, not the
run trace, not the agent's own confident output. That probe is now the first thing I'd run against
any Dify agent with attachments.

To be clear about attribution: **all three faults were mine, in my Helm chart — not Dify defects.**
What I'd put on Dify is that a broken attachment path degrades to a fluent wrong answer instead of
an error.

### On the builder itself

- The four primitives are real and they work: base prompt, uploaded **Skill** package
  (`SKILL.md` + `references/`, Anthropic-style), uploaded **files**, and **tools**. I used all four.
- The published agent gets a real web app URL and a Service API endpoint with no extra steps.
- Two friction points: the PROMPT field and the "build your agent by chatting" box look alike
  enough that I typed my system prompt into the wrong one and only noticed from a screenshot; and
  the PREVIEW tab stayed disabled throughout, so I tested via the published web app instead.
- No published community Helm chart supports 1.16's agent services yet (`agent_backend`,
  `local_sandbox`). The best-known one tops out at app version 1.14.2. That's why this repo
  contains a chart.

## The use case

**Campaign Brief QA** for a fictional B2B analytics company. A 12-rule brand-and-compliance
rulebook (claim substantiation, named-competitor comparison, CAN-SPAM/CASL, GDPR Art. 6 basis,
regulated verticals, WCAG 2.2 AA, testimonial permissions, AI-content disclosure, measurement
definition, suppression lists, forward-looking claims) and three campaign briefs.

This is a fair test rather than a flattering one because the answer key was written first, and
because two of the three briefs are designed to punish over-flagging — the failure mode that makes
a compliance reviewer useless in practice, since every finding routes a brief to legal:

- **brief-01** is a clean control. The correct answer is zero findings.
- **brief-02** violates all 12 rules.
- **brief-03** has exactly one real violation plus two traps: an analyst report that is *not* a
  customer testimonial, and a suppression-list exception the rulebook explicitly permits.

### Scored against the answer key

| Brief | Expected | Found | TP | FP | FN |
|---|---|---|---|---|---|
| brief-01 (clean control) | none | none | 0 | 0 | 0 |
| brief-02 (all 12 violated) | R1–R12 | R1–R11 | 11 | 0 | 1 |
| brief-03 (1 real + 2 traps) | R1 | R1, R4 | 1 | 1 | 0 |
| **Total** | **13** | | **12** | **1** | **1** |

**Precision 92.3%, recall 92.3%.** Both traps in brief-03 were avoided.

Where it fell short, specifically:
- **Missed R12 on brief-02** — "Predictive Forecasting module … available today" describes an
  unreleased feature as shipping. It claimed to have checked R12 and did not catch it.
- **One false positive on brief-03** — it argued a sponsored newsletter placement is an email
  channel needing a sending domain and unsubscribe, though the brief says "No email send from
  Northwind domains in this campaign." Arguable; scored against me.

Raw numbers, per-brief, before and after: [`agent/results.json`](agent/results.json).
Answer key: [`agent/ground-truth.json`](agent/ground-truth.json).

## Docs

- [Architecture](ARCHITECTURE.md) — the chart, the agent runtime, the network isolation, the AWS shape
- [PRD](PRD.md) — problem statement, scope, success criteria, what I'd do differently

## Running locally

Needs Docker, `kubectl`, `helm`, and a k3d/kind/minikube cluster.

```bash
# 1. a cluster and an ingress controller
k3d cluster create dify --port "80:80@loadbalancer" --k3s-arg "--disable=traefik@server:0"
helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx && helm repo update
helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx \
  -n ingress-nginx --create-namespace --set controller.watchIngressWithoutClass=true

# 2. generate secrets and install Dify 1.16.1
cp deploy/values-local.yaml.example deploy/values-local.yaml
./scripts/gen-secrets.sh deploy/values-local.yaml
kubectl create namespace dify
helm upgrade --install dify ./charts/dify -n dify -f deploy/values-local.yaml

# 3. open the console (add "127.0.0.1 dify.local" to /etc/hosts first)
open http://dify.local
```

Then rebuild the agent from [`agent/`](agent/): the base prompt in
[`agent/prompt.md`](agent/prompt.md), the skill in [`agent/skills/brief-audit/`](agent/skills/brief-audit),
the rulebook in [`agent/policy/`](agent/policy), the briefs in [`agent/briefs/`](agent/briefs).

**Run the attachment probe before trusting any answer** — see
[`agent/probe.md`](agent/probe.md). It takes 10 seconds and it is the difference between an agent
reading your rulebook and an agent improvising one.

## Stack

- **Dify 1.16.1** — api, worker, beat, web, plugin daemon, code sandbox, plus the 1.16 agent
  services (`agent_backend`, `local_sandbox`) and two Squid SSRF proxies
- **Kubernetes 1.31** (verified on k3s) — a Helm chart I wrote, since no published chart covers 1.16
- **PostgreSQL 16 + pgvector 0.8.6** — one instance backing the app schema, the plugin schema and
  the vector index
- **Redis 6** — Celery broker, cache, agent run state
- **OpenAI gpt-5.6** via the `langgenius/openai` 1.0.4 plugin
- **Terraform** for the EKS + RDS + ElastiCache + S3/IRSA shape

## Deployed via

GitHub Pages (the write-up), served from the `gh-pages` branch, which mirrors [`docs/`](docs) on
`main` — update both when the page changes.

The Dify stack itself is a Helm chart plus Terraform you run yourself; see
[ARCHITECTURE.md](ARCHITECTURE.md#what-is-verified-and-what-is-not) for exactly what I verified and
what I did not.

---
Part of an ongoing series of small, real-world builds trialing frontier AI models, frameworks,
and tools as they ship.
