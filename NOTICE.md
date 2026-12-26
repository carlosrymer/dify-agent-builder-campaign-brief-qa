# Third-party notices

This project deploys **Dify** 1.16.1 (https://github.com/langgenius/dify), © 2025 LangGenius,
Inc. It runs from published container images; no Dify application code is in this repo.

One file contains material derived from Dify's source:
`charts/dify/templates/ssrf-proxy.yaml` holds Squid proxy configuration ported from Dify's
`docker/ssrf_proxy/squid*.conf.template`. I modified it to run on Kubernetes, and the comments
in the file say what changed. That configuration stays under Dify's license, not MIT: a modified
Apache License 2.0 with additional conditions, including limits on multi-tenant use. It is
reproduced at [`LICENSES/dify-LICENSE.txt`](LICENSES/dify-LICENSE.txt), with the Apache text
it refers to at [`LICENSES/Apache-2.0.txt`](LICENSES/Apache-2.0.txt).

If you use this chart to run Dify, Dify's license applies to that deployment.

Everything else in this repo is my own work, under the MIT license in [`LICENSE`](LICENSE).
