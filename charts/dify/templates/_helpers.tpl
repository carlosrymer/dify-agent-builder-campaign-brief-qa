{{- define "dify.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "dify.fullname" -}}
{{- printf "%s-%s" .Release.Name (include "dify.name" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "dify.labels" -}}
app.kubernetes.io/name: {{ include "dify.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
{{- end -}}

{{- define "dify.selectorLabels" -}}
app.kubernetes.io/name: {{ include "dify.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "dify.secretName" -}}
{{- if .Values.secrets.existingSecret -}}
{{ .Values.secrets.existingSecret }}
{{- else -}}
{{ include "dify.fullname" . }}-secrets
{{- end -}}
{{- end -}}

{{- define "dify.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{ default (include "dify.fullname" .) .Values.serviceAccount.name }}
{{- else -}}
{{ default "default" .Values.serviceAccount.name }}
{{- end -}}
{{- end -}}

{{/* ---- data store coordinates: in-cluster vs external (RDS / ElastiCache) ---- */}}
{{- define "dify.postgres.host" -}}
{{- if .Values.postgresql.enabled -}}
{{ include "dify.fullname" . }}-postgres
{{- else -}}
{{ required "externalPostgres.host is required when postgresql.enabled=false" .Values.externalPostgres.host }}
{{- end -}}
{{- end -}}

{{- define "dify.postgres.port" -}}
{{- if .Values.postgresql.enabled -}}5432{{- else -}}{{ .Values.externalPostgres.port }}{{- end -}}
{{- end -}}

{{- define "dify.postgres.user" -}}
{{- if .Values.postgresql.enabled -}}{{ .Values.postgresql.auth.username }}{{- else -}}{{ .Values.externalPostgres.username }}{{- end -}}
{{- end -}}

{{- define "dify.postgres.database" -}}
{{- if .Values.postgresql.enabled -}}{{ .Values.postgresql.auth.database }}{{- else -}}{{ .Values.externalPostgres.database }}{{- end -}}
{{- end -}}

{{- define "dify.postgres.pluginDatabase" -}}
{{- if .Values.postgresql.enabled -}}{{ .Values.postgresql.auth.pluginDatabase }}{{- else -}}{{ .Values.externalPostgres.pluginDatabase }}{{- end -}}
{{- end -}}

{{- define "dify.postgres.vectorDatabase" -}}
{{- if .Values.postgresql.enabled -}}{{ .Values.postgresql.auth.vectorDatabase }}{{- else -}}{{ .Values.externalPostgres.vectorDatabase }}{{- end -}}
{{- end -}}

{{- define "dify.postgres.sslMode" -}}
{{- if .Values.postgresql.enabled -}}disable{{- else -}}{{ .Values.externalPostgres.sslMode }}{{- end -}}
{{- end -}}

{{- define "dify.redis.host" -}}
{{- if .Values.redis.enabled -}}
{{ include "dify.fullname" . }}-redis
{{- else -}}
{{ required "externalRedis.host is required when redis.enabled=false" .Values.externalRedis.host }}
{{- end -}}
{{- end -}}

{{- define "dify.redis.port" -}}
{{- if .Values.redis.enabled -}}6379{{- else -}}{{ .Values.externalRedis.port }}{{- end -}}
{{- end -}}

{{- define "dify.redis.useSsl" -}}
{{- if .Values.redis.enabled -}}false{{- else -}}{{ .Values.externalRedis.useSsl }}{{- end -}}
{{- end -}}

{{/* Service DNS names used for intra-cluster wiring. */}}
{{- define "dify.svc.api" -}}{{ include "dify.fullname" . }}-api{{- end -}}
{{- define "dify.svc.web" -}}{{ include "dify.fullname" . }}-web{{- end -}}
{{- define "dify.svc.sandbox" -}}{{ include "dify.fullname" . }}-sandbox{{- end -}}
{{- define "dify.svc.pluginDaemon" -}}{{ include "dify.fullname" . }}-plugin-daemon{{- end -}}
{{- define "dify.svc.agentBackend" -}}{{ include "dify.fullname" . }}-agent-backend{{- end -}}
{{- define "dify.svc.localSandbox" -}}{{ include "dify.fullname" . }}-local-sandbox{{- end -}}
{{- define "dify.svc.ssrfProxy" -}}{{ include "dify.fullname" . }}-ssrf-proxy{{- end -}}
{{- define "dify.svc.agentSsrfProxy" -}}{{ include "dify.fullname" . }}-agent-ssrf-proxy{{- end -}}

{{- define "dify.image" -}}
{{- printf "%s/%s" .registry .repo -}}
{{- end -}}

{{/* Outbound proxy + private-CA env, applied to every pod that egresses. */}}
{{- define "dify.egressEnv" -}}
{{- if .Values.egress.httpProxy }}
- name: HTTP_PROXY
  value: {{ .Values.egress.httpProxy | quote }}
- name: http_proxy
  value: {{ .Values.egress.httpProxy | quote }}
{{- end }}
{{- if .Values.egress.httpsProxy }}
- name: HTTPS_PROXY
  value: {{ .Values.egress.httpsProxy | quote }}
- name: https_proxy
  value: {{ .Values.egress.httpsProxy | quote }}
{{- end }}
{{- if or .Values.egress.httpProxy .Values.egress.httpsProxy }}
{{- $internal := list
      (include "dify.svc.api" .) (include "dify.svc.web" .) (include "dify.svc.sandbox" .)
      (include "dify.svc.pluginDaemon" .) (include "dify.svc.agentBackend" .)
      (include "dify.svc.localSandbox" .) (include "dify.svc.ssrfProxy" .)
      (include "dify.svc.agentSsrfProxy" .)
      (include "dify.postgres.host" .) (include "dify.redis.host" .) }}
{{- $noProxy := printf "%s,%s" .Values.egress.noProxy (join "," $internal) }}
- name: NO_PROXY
  value: {{ $noProxy | quote }}
- name: no_proxy
  value: {{ $noProxy | quote }}
{{- end }}
{{- if .Values.egress.caBundleConfigMap }}
- name: SSL_CERT_FILE
  value: /etc/dify/ca/ca-bundle.crt
- name: REQUESTS_CA_BUNDLE
  value: /etc/dify/ca/ca-bundle.crt
- name: CURL_CA_BUNDLE
  value: /etc/dify/ca/ca-bundle.crt
- name: NODE_EXTRA_CA_CERTS
  value: /etc/dify/ca/ca-bundle.crt
- name: GRPC_DEFAULT_SSL_ROOTS_FILE_PATH
  value: /etc/dify/ca/ca-bundle.crt
{{- end }}
{{- end -}}

{{- define "dify.egressVolumeMount" -}}
{{- if .Values.egress.caBundleConfigMap }}
- name: egress-ca
  mountPath: /etc/dify/ca
  readOnly: true
{{- end }}
{{- end -}}

{{- define "dify.egressVolume" -}}
{{- if .Values.egress.caBundleConfigMap }}
- name: egress-ca
  configMap:
    name: {{ .Values.egress.caBundleConfigMap }}
{{- end }}
{{- end -}}

{{/* Fully-qualified in-cluster DNS name. Squid does not apply /etc/resolv.conf
     search domains to single-label hosts, so every URL that crosses the SSRF
     proxy has to be fully qualified or the proxy answers 503. */}}
{{- define "dify.fqdn" -}}
{{- printf "%s.%s.svc.cluster.local" .name .ns -}}
{{- end -}}
