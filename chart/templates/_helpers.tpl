{{/* Labels of every object. Call with (dict "root" $ "component" "api") */}}
{{- define "unleash.labels" -}}
{{ include "unleash.selectorLabels" . }}
app.kubernetes.io/version: {{ .root.Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .root.Release.Service }}
helm.sh/chart: {{ .root.Chart.Name }}-{{ .root.Chart.Version }}
{{- end }}

{{/* Labels that never change: used in selectors and Pods */}}
{{- define "unleash.selectorLabels" -}}
app.kubernetes.io/name: {{ .root.Chart.Name }}
app.kubernetes.io/instance: {{ .root.Release.Name }}
app.kubernetes.io/component: {{ .component }}
{{- end }}

{{/* Pod settings shared by all workloads. Call with the numeric user */}}
{{- define "unleash.podSecurity" -}}
automountServiceAccountToken: false
# Without this, Kubernetes adds variables such as UNLEASH_API_PORT for each Service,
# and Unleash reads its own settings from UNLEASH_*
enableServiceLinks: false
securityContext:
  runAsNonRoot: true
  runAsUser: {{ . }}
  runAsGroup: {{ . }}
  fsGroup: {{ . }}
  seccompProfile:
    type: RuntimeDefault
{{- end }}

{{- define "unleash.containerSecurity" -}}
securityContext:
  runAsNonRoot: true
  allowPrivilegeEscalation: false
  capabilities:
    drop: ["ALL"]
{{- end }}

{{/* Changes when the ConfigMap or the Secret change, so that the Pods restart */}}
{{- define "unleash.configChecksum" -}}
{{- $config := include (print .Template.BasePath "/configmap.yaml") . -}}
{{- $secret := include (print .Template.BasePath "/secret.yaml") . -}}
{{- print $config $secret | sha256sum -}}
{{- end }}
