# The attachment probe

Run this against any Dify agent that has files or skills attached, **before** you trust a
single answer it gives you.

Paste this as the first message:

```
Do not audit anything. Open the rulebook file in your files and answer only this:
list every rule ID together with its exact heading text, verbatim, in order.
If you cannot open the file, say exactly: I CANNOT READ THE FILE.
```

## Why

A broken attachment path in Dify 1.16 does not produce an error. The agent keeps answering, in
the right format, at the right length, with the right tone — from whatever prior the model
already has about your subject. On a compliance rulebook that looks almost right, which is worse
than looking wrong.

When my deployment was broken, this probe returned:

```
I CANNOT READ THE FILE.
```

while the same agent was simultaneously producing confident 9-row findings tables citing rule
numbers that did not exist in my rulebook.

After the fix, the same probe returned all twelve headings verbatim and in order.

## What a failure points at

If the probe says it cannot read the file, the fetch is failing somewhere on this path:

```
local_sandbox → agent_ssrf_proxy (Squid) → agent_backend /agent-stub/config/... → api /inner/api/agent-config/...
```

In my case there were three separate faults on it, all in my own Helm chart:

1. **`INNER_API_KEY_FOR_PLUGIN` unset on api/worker.** Dify uses three different env var names
   for one shared secret (`DIFY_INNER_API_KEY`, `DIFY_AGENT_INNER_API_KEY`,
   `INNER_API_KEY_FOR_PLUGIN`). The api answers `404` on `/inner/api/agent-config/...` without it.
2. **`AGENT_BACKEND_API_TOKEN` unset on api/worker.** The agent backend reads the same value as
   `DIFY_AGENT_API_TOKEN`; the mismatch shows up as `POST /runs → 401` and the agent never starts.
3. **Squid will not expand a single-label Service name.** `http://dify-dify-agent-backend:5050`
   returns `503 HIER_NONE` through the proxy; the fully-qualified
   `dify-dify-agent-backend.dify.svc.cluster.local:5050` resolves fine. Anything crossing the SSRF
   proxy has to be an FQDN.

Where to look, in order:

```bash
# the sandbox's own egress log - are the fetches 503 or 404?
kubectl logs -n dify deploy/dify-dify-agent-ssrf-proxy -c logs --tail=40

# what the agent backend made of them
kubectl logs -n dify deploy/dify-dify-agent-backend --tail=40 | grep agent-stub
```

A 503 with `HIER_NONE` is the DNS problem. A 404 from `/agent-stub/config/manifest` is the
inner-API key. A 401 on `POST /runs` is the agent backend token.
