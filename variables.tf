# --------------------------------------------------------------------------
# Required inputs
# --------------------------------------------------------------------------

variable "kubeconfig_path" {
  description = "Path to the kubeconfig file for the target cluster. Typically wired from `module.<cluster>.kubeconfig_path` where <cluster> is `terraform-minikube-k8s`, `terraform-k3s-k8s`, or any other module exporting that output. The file is opened lazily at API-call time, so it may not exist yet when this module is planned — convenient for single-phase `terraform apply` against a cold cluster."
  type        = string
}

variable "cluster_name" {
  description = "Logical name of the target cluster. Propagates into `common_labels` and pins `random_password.grafana.keepers` so provider-version upgrades do not silently rotate the Grafana admin password. Should match the cluster module's `cluster_name`."
  type        = string
  default     = "tf-local"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,62}$", var.cluster_name))
    error_message = "cluster_name must be lowercase alphanumeric with hyphens, max 63 characters."
  }
}

# --------------------------------------------------------------------------
# Cluster distribution hint (labels + storage class defaults)
# --------------------------------------------------------------------------

variable "cluster_distribution" {
  description = "Distribution the target cluster runs. Consumed as a label and as context for human-readable outputs. Acceptable values are free-form strings; the sibling cluster modules emit `minikube` or `k3s` via their `cluster_distribution` output."
  type        = string
  default     = "unknown"
}

# --------------------------------------------------------------------------
# Namespaces
# --------------------------------------------------------------------------

variable "cert_manager_namespace" {
  description = "Namespace for the cert-manager Helm release. Helm creates it with `create_namespace = true` and deletes it on release destroy. Not labeled with Pod Security Standards by this module because the webhook/cainjector need host-access permissions that `baseline` denies."
  type        = string
  default     = "cert-manager"
}

variable "ingress_controller_namespace" {
  description = "Namespace for the Traefik Helm release. Named after the role (not the product) so downstream stacks can address it the same way across distributions."
  type        = string
  default     = "ingress-controller"
}

variable "monitoring_namespace" {
  description = "Namespace for the kube-prometheus-stack Helm release (Prometheus / Grafana / Alertmanager / node-exporter / kube-state-metrics / operator). The module does not publish Grafana on a public hostname — downstream stacks wire their own Ingress/IngressRoute at the `kube-prometheus-stack-grafana` Service in this namespace."
  type        = string
  default     = "monitoring"
}

variable "namespaces" {
  description = "Namespaces the module creates with PodSecurity labels, a default `ResourceQuota`, and a default `LimitRange`. Helm-managed namespaces (`cert_manager_namespace`, `ingress_controller_namespace`, `monitoring_namespace`) are NOT in this list because the charts create them — chart-managed namespaces intentionally skip our PodSecurity labels since some workloads need privileged pods (kube-prometheus-stack's node-exporter, cert-manager's webhook, …)."
  type        = list(string)
  default     = ["ops"]
}

variable "namespace_pod_security_level" {
  description = "Pod Security Standards level applied to module-managed namespaces (enforce + audit + warn). `baseline` is safe for most workloads. `restricted` is strictest and may break charts requiring privileged pods. `privileged` effectively disables enforcement."
  type        = string
  default     = "baseline"

  validation {
    condition     = contains(["privileged", "baseline", "restricted"], var.namespace_pod_security_level)
    error_message = "namespace_pod_security_level must be one of: privileged, baseline, restricted."
  }
}

variable "enable_namespace_limits" {
  description = "Apply a default `ResourceQuota` and `LimitRange` to each module-managed namespace. Disable only if quotas are enforced out-of-band."
  type        = bool
  default     = true
}

# --------------------------------------------------------------------------
# DNS
# --------------------------------------------------------------------------

variable "base_domain" {
  description = "Base domain used to derive the Traefik dashboard hostname (`traefik.<base>`) when `enable_traefik_dashboard = true`. Not used by monitoring — this module does not publish Grafana publicly. Defaults to `localhost` for local-only use; set to a real domain for remote access."
  type        = string
  default     = "localhost"

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$", var.base_domain))
    error_message = "base_domain must be a valid DNS label sequence (lowercase alphanumerics, dots, hyphens)."
  }
}

# --------------------------------------------------------------------------
# Traefik
# --------------------------------------------------------------------------

variable "enable_traefik" {
  description = "Deploy Traefik as the cluster ingress controller via Helm. Traefik lands in the `ingress-controller` namespace regardless of distribution."
  type        = bool
  default     = true
}

variable "enable_traefik_dashboard" {
  description = "Expose the Traefik dashboard via `IngressRoute` at `traefik.<base_domain>`. Requires `enable_traefik = true`."
  type        = bool
  default     = true
}

variable "traefik_version" {
  description = "Traefik Helm chart version. The chart pins itself to a matching Traefik appVersion via `appVersion`, so chart-version bumps generally also bump the controller binary."
  type        = string
  default     = "43.4.0"
}

# --------------------------------------------------------------------------
# cert-manager
# --------------------------------------------------------------------------

variable "enable_cert_manager" {
  description = "Deploy cert-manager plus Let's Encrypt staging/production `ClusterIssuer`s. Requires `enable_traefik = true` because the HTTP-01 solver template hardcodes ingress class `traefik`."
  type        = bool
  default     = true
}

variable "cert_manager_version" {
  description = "cert-manager Helm chart version"
  type        = string
  default     = "v1.21.4"
}

variable "letsencrypt_email" {
  description = "Email registered with Let's Encrypt (required when `enable_cert_manager = true`). Must be a real mailbox — Let's Encrypt rate-limits RFC-2606 reserved domains (example.com, example.org, example.net, example.invalid, test, localhost)."
  type        = string
  default     = "admin@example.com"

  validation {
    condition     = can(regex("^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}$", var.letsencrypt_email))
    error_message = "letsencrypt_email must be a valid email address."
  }

  validation {
    condition     = !can(regex("@(example\\.(com|org|net|invalid)|test|localhost)$", var.letsencrypt_email))
    error_message = "letsencrypt_email must not use an RFC-2606 reserved domain — Let's Encrypt rejects those."
  }
}

variable "dns01_cloudflare_api_token_secret_name" {
  description = "Name of a Secret in `cert_manager_namespace` whose `api-token` data key carries a Cloudflare API token scoped to `Zone → DNS → Edit` on the zones in `dns01_cloudflare_dns_zones`. Operator-provisioned (the addons module does not create the Secret itself — keeps the upstream module out of the operator's CF credential pipeline). Empty string skips the dns01 solver entirely, leaving the LE ClusterIssuers HTTP-01-only as in v2.3.0."
  type        = string
  default     = ""
}

variable "dns01_cloudflare_dns_zones" {
  description = "DNS zones the Cloudflare DNS-01 solver applies to (cert-manager `selector.dnsZones` filter). HTTP-01 stays the default for hosts outside these zones — DNS-01 only kicks in when a Certificate's DNS name falls under one of these zones. Required when `dns01_cloudflare_api_token_secret_name` is set; ignored when empty."
  type        = list(string)
  default     = []
  validation {
    condition     = length(var.dns01_cloudflare_dns_zones) == 0 || alltrue([for z in var.dns01_cloudflare_dns_zones : can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$", z))])
    error_message = "dns01_cloudflare_dns_zones entries must be valid DNS apex names (lowercase, e.g. `example.com`)."
  }
}

# --------------------------------------------------------------------------
# Monitoring
# --------------------------------------------------------------------------

variable "enable_monitoring" {
  description = "Deploy kube-prometheus-stack (Prometheus + Grafana + Alertmanager + node-exporter + kube-state-metrics + operator). This module does NOT publish Grafana on any public hostname; its Service `kube-prometheus-stack-grafana.<monitoring_namespace>` is reachable cluster-internal, and consumers wire their own Ingress/IngressRoute at the domain of their choice."
  type        = bool
  default     = true
}

variable "kube_prometheus_stack_version" {
  description = "kube-prometheus-stack Helm chart version"
  type        = string
  default     = "96.11.1"
}

variable "monitoring_grafana_extra_values" {
  description = "Extra values merged into the kube-prometheus-stack chart's `grafana:` block. Use for operator-side overrides this module does not model directly — `envFromSecret` for OIDC env injection, `grafana.ini` config blocks (auth.generic_oauth, dashboards.default_home_dashboard_path), persistence, plugins. Module-side defaults (sidecar.dashboards.enabled = true) stay applied; operator override wins per top-level `grafana:` key. Empty map (default) preserves existing behaviour. Since Grafana chart 15 (kube-prometheus-stack 95), `REQ_USERNAME` / `REQ_PASSWORD` (and `_FILE`) in `sidecar.<type>.env` fail the render; use `GRAFANA_API_USERNAME` / `GRAFANA_API_PASSWORD`."
  type        = any
  default     = {}
}

variable "monitoring_alertmanager_extra_values" {
  description = "Extra values merged into the kube-prometheus-stack chart's `alertmanager:` block. Use for operator-side overrides this module does not model directly — most commonly `alertmanagerSpec.externalUrl` so notification links (the email \"View in Alertmanager\" button, generator URLs) resolve to a browser-reachable host instead of the in-cluster Service name. Helm deep-merges over the chart defaults, so unset keys keep chart behaviour. Empty map (default) preserves existing behaviour."
  type        = any
  default     = {}
}

variable "monitoring_prometheus_memory_request" {
  description = "Memory request for the Prometheus server container. Size it to the observed working set (it grows with series count and retention): an under-sized request lets the scheduler pack the node as if Prometheus were small. Set here rather than through `monitoring_prometheus_extra_values` because the module pins this key with a Helm `set`, which wins over values."
  type        = string
  default     = "512Mi"
}

variable "monitoring_kubelet_samples_alert_threshold" {
  description = "On k3s: samples per kubelet `/metrics` scrape (after relabeling) above which `KubeletMetricsIncludeControlPlane` fires. A kubelet's own metrics are about 3,000 samples; the control plane's families, which a k3s server's kubelet endpoint also serves, add tens of thousands."
  type        = number
  default     = 10000
}

variable "monitoring_apiserver_drop_metrics" {
  description = "Metric names the apiserver ServiceMonitor drops (exact names, e.g. `apiserver_watch_list_duration_seconds_bucket`). The apiserver's histograms carry a series per resource type, so every CRD adds to them; the ones no chart rule or dashboard reads can go. The chart's own default apiserver relabeling is kept. Empty (default) = chart behaviour."
  type        = list(string)
  default     = []
}

variable "monitoring_disabled_default_rules" {
  description = "Names of kube-prometheus-stack's built-in alert rules to switch off (`defaultRules.disabled`), e.g. `NodeBondingDegraded` on nodes whose bonds keep cable-less standby ports. The rule is not evaluated at all, unlike muting it in Alertmanager, where it still fires. Empty (default) = all chart rules on."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for a in var.monitoring_disabled_default_rules : can(regex("^[A-Za-z_:][A-Za-z0-9_:]*$", a))])
    error_message = "monitoring_disabled_default_rules must be Prometheus alert names (letters, digits, `_`, `:`)."
  }
}

variable "monitoring_node_exporter_textfile_dir" {
  description = "Host directory the node-exporter textfile collector reads `*.prom` files from (e.g. `/var/lib/node_exporter/textfile`), so host-side scripts can publish metrics. The exporter sees the host root at `/host/root`, so no extra mount is needed. Empty (default) = collector off, chart behaviour."
  type        = string
  default     = ""

  validation {
    condition     = var.monitoring_node_exporter_textfile_dir == "" || can(regex("^/[A-Za-z0-9._/-]+$", var.monitoring_node_exporter_textfile_dir))
    error_message = "monitoring_node_exporter_textfile_dir must be an absolute host path (letters, digits, `.`, `_`, `-`, `/`)."
  }
}

variable "monitoring_head_series_budget" {
  description = "Series in a Prometheus head block above which `PrometheusHeadSeriesOverBudget` fires (for 1 h). Prometheus memory grows with it. 0 (default) = no alert."
  type        = number
  default     = 0

  validation {
    condition     = var.monitoring_head_series_budget >= 0
    error_message = "monitoring_head_series_budget must be 0 (off) or a positive number of series."
  }
}

variable "monitoring_prometheus_extra_values" {
  description = "Extra values merged into the kube-prometheus-stack chart's `prometheus:` block. Use for operator-side overrides this module does not model directly — most commonly `prometheusSpec.externalUrl` so an alert's `Source`/generator link resolves to a browser-reachable host instead of the in-cluster Service name. Helm deep-merges over the chart defaults (the module-set `prometheusSpec.resources` requests stay applied), so unset keys keep chart behaviour. Empty map (default) preserves existing behaviour."
  type        = any
  default     = {}
}

# --------------------------------------------------------------------------
# Demo ops workload
# --------------------------------------------------------------------------

variable "enable_ops_workload" {
  description = "Create a demo `ops` StatefulSet that exercises the cluster's default StorageClass. Used as a smoke test; safe to disable in production stacks."
  type        = bool
  default     = true
}

# --------------------------------------------------------------------------
# kured — Kubernetes Reboot Daemon
# --------------------------------------------------------------------------

variable "enable_kured" {
  description = "Deploy kured — a DaemonSet that drains and reboots a node when it observes `/var/run/reboot-required` (the sentinel Ubuntu's unattended-upgrades drops when a kernel/glibc/systemd update needs a reboot to take effect). Without it the operator has to notice the file by hand and reboot manually, or accept that nodes silently run on a stale kernel until the next planned reboot. Default off so existing operators don't get a surprise extra workload until they opt in."
  type        = bool
  default     = false
}

variable "kured_version" {
  description = "Helm chart version for kubereboot/kured. Pinned so an upstream re-tag doesn't silently change behavior across applies."
  type        = string
  default     = "6.1.0"
}

variable "kured_namespace" {
  description = "Namespace kured runs in. Defaults to `kube-system` so the DaemonSet's host-level reboot work doesn't compete with tenant ResourceQuotas."
  type        = string
  default     = "kube-system"
}

variable "kured_reboot_days" {
  description = "Days of week (lowercase) on which kured is allowed to reboot a node. Default = every day; tighten to `[\"sat\", \"sun\"]` if your operator wants kernel reboots to land in the weekend window."
  type        = list(string)
  default     = ["su", "mo", "tu", "we", "th", "fr", "sa"]
}

variable "kured_start_time" {
  description = "Earliest time-of-day (24h, node-local) kured will start considering nodes for reboot. Pairs with `kured_end_time` to define a maintenance window."
  type        = string
  default     = "00:00"
}

variable "kured_end_time" {
  description = "Latest time-of-day kured will start a reboot. Set both start and end to `00:00` to allow rebooting around the clock."
  type        = string
  default     = "23:59"
}

variable "kured_tolerations" {
  description = "Tolerations for the kured DaemonSet. kured only reboots nodes it runs on, so a node taint it doesn't tolerate silently exempts that node from coordinated (drain + cluster-wide lock) reboots — leaving it to reboot on its own schedule, possibly alongside another node. Default mirrors the chart's own (control-plane / master NoSchedule); pass `[{ operator = \"Exists\" }]` to run on every node regardless of taints."
  type = list(object({
    key      = optional(string)
    operator = optional(string)
    value    = optional(string)
    effect   = optional(string)
  }))
  default = [
    { key = "node-role.kubernetes.io/control-plane", effect = "NoSchedule" },
    { key = "node-role.kubernetes.io/master", effect = "NoSchedule" },
  ]
}

variable "kured_prometheus_url" {
  description = "Base URL of the Prometheus (or Prometheus-compatible query API, e.g. Thanos, VictoriaMetrics) kured asks for active (pending or firing) alerts before each reboot, e.g. `http://prometheus.monitoring.svc:9090`. Not Alertmanager. If the query fails, kured treats the reboot as blocked, so an unreachable Prometheus pauses reboots. Set together with `kured_blocking_alerts`; empty disables the check."
  type        = string
  default     = ""

  validation {
    condition     = (var.kured_prometheus_url == "") == (length(var.kured_blocking_alerts) == 0)
    error_message = "Set kured_prometheus_url and kured_blocking_alerts together (both empty disables the reboot check)."
  }
}

variable "kured_blocking_alerts" {
  description = "Alert names that hold kured's reboots while any of them is pending or firing, so a node is not rebooted while the cluster has not recovered from the previous one (storage resyncing, a database replica down, a node still NotReady). Matched exactly; other alerts do not block. Keep the list to alerts with a meaningful `for:` that resolve on recovery: one that flaps in and out of pending holds reboots indefinitely. Empty (default) or an empty `kured_prometheus_url` turns the check off."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for a in var.kured_blocking_alerts : can(regex("^[A-Za-z_:][A-Za-z0-9_:]*$", a))])
    error_message = "kured_blocking_alerts must be Prometheus alert names (letters, digits, `_`, `:`)."
  }
}

variable "kured_time_zone" {
  description = "Timezone used to interpret `kured_start_time` / `kured_end_time` / `kured_reboot_days`. Defaults to UTC; override with the operator-local zone (e.g. `America/Denver`) to make the maintenance window match wall-clock expectations."
  type        = string
  default     = "UTC"
}

variable "namespace" {
  description = "Namespace for the demo ops StatefulSet. Must appear in `var.namespaces` or be created out-of-band — the StatefulSet depends on the namespace existing."
  type        = string
  default     = "ops"
}

variable "ops_image" {
  description = "Container image for the ops demo workload"
  type        = string
  default     = "alpine:3.24"
}

variable "ops_storage_class_name" {
  description = "StorageClass used by the ops StatefulSet's PVC. Leave as `null` to pick the distribution-appropriate built-in: `local-path` on k3s, `standard` on minikube, otherwise the cluster's default StorageClass. Override with any explicit StorageClass name when the operator wants a specific provisioner."
  type        = string
  default     = null
}

variable "traefik_service_type" {
  description = "Kubernetes Service type for the Traefik ingress-controller Service. Leave as `null` to pick the distribution-appropriate default: `LoadBalancer` on k3s (klipper-lb assigns the node IP, so `helm --wait` passes), `ClusterIP` on minikube (no built-in LB; External-IP would stay `<pending>` forever and block the release). Override with `NodePort` when an operator wants host-bound ports without klipper-lb or tunnel-style ingress."
  type        = string
  default     = null

  validation {
    # Two null-fragility gotchas in one line:
    #   1. `coalesce(var.x, "")` errors when `var.x` is null AND the
    #      fallback is empty — `coalesce` rejects empty strings too.
    #   2. `contains(list, null)` errors with "argument must not be
    #      null" — Terraform's `contains()` does not treat null as a
    #      plain miss.
    # Terraform's validate-time evaluator walks both sides of the `||`
    # regardless of short-circuit semantics, so any null flowing into
    # either `coalesce` or `contains` fails validation before the
    # left-hand null check can spare us.
    #
    # Fix: `coalesce(var.x, "__unset__")` never errors (fallback is
    # non-null non-empty), and `"__unset__"` is present in the list so
    # the null-default case passes. Real invalid values fall through
    # to the contains-false branch and fail the condition as intended.
    condition     = contains(["LoadBalancer", "ClusterIP", "NodePort", "__unset__"], coalesce(var.traefik_service_type, "__unset__"))
    error_message = "traefik_service_type must be one of LoadBalancer / ClusterIP / NodePort, or null to auto-pick by cluster_distribution."
  }
}

variable "traefik_external_traffic_policy" {
  description = "`externalTrafficPolicy` on the Traefik ingress-controller Service. `Cluster` (default) routes packets through any node and SNATs to the node IP — load is balanced cluster-wide, but client source IPs are lost. `Local` routes only to nodes hosting a Traefik pod and preserves source IPs — at the cost of cluster-wide LB. Set to `Local` when an L2 MetalLB VIP is shared with another `externalTrafficPolicy: Local` Service: MetalLB rejects sharing across mismatched policies (documented constraint), so both Services on a shared VIP must agree. `null` leaves the field unset and Kubernetes defaults to `Cluster`."
  type        = string
  default     = null

  validation {
    condition     = contains(["Cluster", "Local", "__unset__"], coalesce(var.traefik_external_traffic_policy, "__unset__"))
    error_message = "traefik_external_traffic_policy must be one of Cluster / Local, or null to leave unset."
  }
}

variable "traefik_deployment_kind" {
  description = "Workload kind for the Traefik chart. `Deployment` (default) is the chart default — N replicas in `Deployment.spec.replicas`, scheduled freely by the kube-scheduler with optional anti-affinity. `DaemonSet` runs one Traefik pod per eligible node — useful when the cluster has a per-node `LoadBalancer` Service (or `NodePort`) per region/edge and each node needs a local Traefik to terminate the path with `externalTrafficPolicy: Local`. `null` leaves the chart default in place. Note: `DaemonSet` ignores any `replicas` setting and respects pod-level tolerations/nodeSelector to determine eligible nodes."
  type        = string
  default     = null

  validation {
    condition     = contains(["Deployment", "DaemonSet", "__unset__"], coalesce(var.traefik_deployment_kind, "__unset__"))
    error_message = "traefik_deployment_kind must be one of Deployment / DaemonSet, or null to leave unset."
  }
}

variable "traefik_tolerations" {
  description = "Tolerations applied to Traefik pods. Required for the pod to land on tainted nodes (e.g. dedicated edge / app-specific tier nodes that the `DaemonSet` should also cover). Standard k8s toleration shape. Empty list (default) leaves the chart default in place — Traefik lands only on un-tainted nodes."
  type = list(object({
    key                = optional(string)
    operator           = optional(string, "Exists")
    value              = optional(string)
    effect             = optional(string)
    toleration_seconds = optional(number)
  }))
  default = []
}

variable "traefik_node_selector" {
  description = "Node selector applied to Traefik pods. Restricts where Traefik schedules — set when only a subset of nodes should run Traefik (e.g. label `workload-tier: edge` on nodes that handle external ingress). Empty map (default) leaves the chart default in place — no restriction."
  type        = map(string)
  default     = {}
}
