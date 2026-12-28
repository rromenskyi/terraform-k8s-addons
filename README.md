# terraform-k8s-addons

Opinionated platform layer for a local Kubernetes cluster: **Traefik** (ingress
controller + IngressClass, optional dashboard via `IngressRoute`), **cert-manager**
(plus Let's Encrypt staging + production ClusterIssuers), **kube-prometheus-stack**
(Prometheus + Grafana + Alertmanager + exporters — services stay cluster-internal,
downstream stacks wire their own public route), PodSecurity-labeled namespaces
with default `ResourceQuota` / `LimitRange`, and a demo `ops` StatefulSet that
exercises persistent storage.

The module is **distribution-agnostic**: it consumes a `kubeconfig_path`
input and deploys everything via the `kubernetes` and `helm` providers.
Swap the cluster module underneath without touching the addons stack.

## Composition

Designed to sit on top of either of the sibling cluster modules:

```hcl
module "k8s" {
  source = "git::https://github.com/rromenskyi/terraform-k3s-k8s.git?ref=vX.Y.Z"
  # ...cluster-shape inputs...
}

module "addons" {
  source = "git::https://github.com/rromenskyi/terraform-k8s-addons.git?ref=vX.Y.Z"

  kubeconfig_path      = module.k8s.kubeconfig_path
  cluster_name         = module.k8s.cluster_name
  cluster_distribution = module.k8s.cluster_distribution
  letsencrypt_email    = "you@example.com"
  base_domain          = "localhost"

  # optional toggles (all default `true`)
  enable_traefik      = true
  enable_cert_manager = true
  enable_monitoring   = true
  enable_ops_workload = true
}
```

Any cluster module that exports `kubeconfig_path`, `cluster_name`, and
`cluster_distribution` outputs is a drop-in producer. Both
`terraform-minikube-k8s` and `terraform-k3s-k8s` satisfy that contract.

## Why a separate module

The same Helm releases and Kubernetes primitives used to live copy-pasted
inside both cluster modules. A single typo (Traefik namespace drift, a
chart-schema bump, a missing `global.` prefix) had to be patched twice, and
routinely wasn't. Lifting the addons out collapses the duplication, makes
the cluster modules truly single-responsibility (just bootstrap), and lets
the platform root stack compose cluster + addons + tenant workloads in a
clean three-layer stack.

## What this module creates

| Resource | Namespace | Controlled by |
|---|---|---|
| Traefik Helm release + IngressClass `traefik` | `ingress-controller` | `enable_traefik` |
| cert-manager Helm release | `cert-manager` | `enable_cert_manager` |
| Let's Encrypt staging + production `ClusterIssuer`s (via local Helm chart) | `cert-manager` | `enable_cert_manager` |
| kube-prometheus-stack (Prometheus + Grafana + Alertmanager + exporters) | `monitoring` | `enable_monitoring` |
| PodSecurity-labeled namespaces (`ops` by default; chart-managed ones stay unlabeled) | per `var.namespaces` | always |
| Default `ResourceQuota` + `LimitRange` on each namespace | per `var.namespaces` | `enable_namespace_limits` |
| Demo `ops` StatefulSet (hardened `restricted`-compatible security context) | `var.namespace` | `enable_ops_workload` |

### Reaching Grafana

The chart-side Grafana `Ingress` stays disabled on purpose. This module
ships no public route for Grafana — the Service
`kube-prometheus-stack-grafana` in `var.monitoring_namespace` is
cluster-internal only. Downstream stacks attach their own route (
`IngressRoute`, `Ingress`, Gateway API, whatever) at the domain of their
choice. The `grafana_credentials` output returns the admin username,
password, and Service coordinates to wire up.

Quick local access without an ingress:

```bash
kubectl port-forward -n monitoring svc/kube-prometheus-stack-grafana 3000:80
# → http://localhost:3000  (admin / <password from terraform output>)
```

## Distribution-aware defaults

Two inputs default to `null` and pick their effective value from
`var.cluster_distribution`:

| Input | `cluster_distribution = "k3s"` | `cluster_distribution = "minikube"` | Why |
|---|---|---|---|
| `ops_storage_class_name` | `local-path` | `standard` | `local-path-provisioner` is the built-in StorageClass on k3s; `k8s.io/minikube-hostpath` ships under the name `standard` on minikube and is its only default. |
| `traefik_service_type` | `LoadBalancer` | `ClusterIP` | klipper-lb assigns an external IP on k3s so `helm_release`'s default `wait = true` passes; minikube has no built-in LB so a `LoadBalancer` Service sits in `EXTERNAL-IP: <pending>` until the 5-minute helm timeout. `ClusterIP` is correct when an edge tunnel (cloudflared, Tailscale funnel, ngrok) terminates traffic at the cluster service. |

Consumers who want a specific value (for example, `NodePort` on minikube
with `minikube tunnel` running out of band) set the input explicitly and
their value wins unchanged.

### Metrics on k3s

k3s runs the control plane in one process. Its kubelet `/metrics` and its
apiserver `/metrics` serve the same registry, so the kubelet job of every
k3s server would store all apiserver, etcd and scheduler series a second
time. On `cluster_distribution = "k3s"` the kubelet job drops those families
(`k3s_control_plane_metrics_regex` in `monitoring.tf`); the apiserver job
keeps them. If a later k3s or Kubernetes version adds a family the list does
not cover, `KubeletMetricsIncludeControlPlane` fires (a kubelet scrape over
`monitoring_kubelet_samples_alert_threshold` samples). Extend the regex then.

## Provider wiring

The module configures its own `kubernetes` and `helm` providers from
`var.kubeconfig_path`. `config_path` is opened lazily at API-call time, so
the file does not have to exist at plan — convenient when the cluster
module that produces the kubeconfig has not run yet and you want a single-
phase `terraform apply` against a cold state.

## License

MIT — see [LICENSE](LICENSE).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.5.0 |
| <a name="requirement_helm"></a> [helm](#requirement\_helm) | ~> 3.0 |
| <a name="requirement_kubectl"></a> [kubectl](#requirement\_kubectl) | ~> 1.14 |
| <a name="requirement_kubernetes"></a> [kubernetes](#requirement\_kubernetes) | ~> 2.0 |
| <a name="requirement_random"></a> [random](#requirement\_random) | ~> 3.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_helm"></a> [helm](#provider\_helm) | 3.1.1 |
| <a name="provider_kubectl"></a> [kubectl](#provider\_kubectl) | 1.19.0 |
| <a name="provider_kubernetes"></a> [kubernetes](#provider\_kubernetes) | 2.38.0 |
| <a name="provider_random"></a> [random](#provider\_random) | 3.8.1 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [helm_release.cert_manager](https://registry.terraform.io/providers/hashicorp/helm/latest/docs/resources/release) | resource |
| [helm_release.cluster_issuers](https://registry.terraform.io/providers/hashicorp/helm/latest/docs/resources/release) | resource |
| [helm_release.kured](https://registry.terraform.io/providers/hashicorp/helm/latest/docs/resources/release) | resource |
| [helm_release.monitoring](https://registry.terraform.io/providers/hashicorp/helm/latest/docs/resources/release) | resource |
| [helm_release.traefik](https://registry.terraform.io/providers/hashicorp/helm/latest/docs/resources/release) | resource |
| [kubectl_manifest.traefik_crds](https://registry.terraform.io/providers/gavinbunney/kubectl/latest/docs/resources/manifest) | resource |
| [kubernetes_limit_range_v1.namespaces](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs/resources/limit_range_v1) | resource |
| [kubernetes_namespace_v1.namespaces](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs/resources/namespace_v1) | resource |
| [kubernetes_resource_quota_v1.namespaces](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs/resources/resource_quota_v1) | resource |
| [kubernetes_stateful_set_v1.ops](https://registry.terraform.io/providers/hashicorp/kubernetes/latest/docs/resources/stateful_set_v1) | resource |
| [random_password.grafana](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password) | resource |
| [helm_template.traefik_crds](https://registry.terraform.io/providers/hashicorp/helm/latest/docs/data-sources/template) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_base_domain"></a> [base\_domain](#input\_base\_domain) | Base domain used to derive the Traefik dashboard hostname (`traefik.<base>`) when `enable_traefik_dashboard = true`. Not used by monitoring — this module does not publish Grafana publicly. Defaults to `localhost` for local-only use; set to a real domain for remote access. | `string` | `"localhost"` | no |
| <a name="input_cert_manager_namespace"></a> [cert\_manager\_namespace](#input\_cert\_manager\_namespace) | Namespace for the cert-manager Helm release. Helm creates it with `create_namespace = true` and deletes it on release destroy. Not labeled with Pod Security Standards by this module because the webhook/cainjector need host-access permissions that `baseline` denies. | `string` | `"cert-manager"` | no |
| <a name="input_cert_manager_version"></a> [cert\_manager\_version](#input\_cert\_manager\_version) | cert-manager Helm chart version | `string` | `"v1.21.4"` | no |
| <a name="input_cluster_distribution"></a> [cluster\_distribution](#input\_cluster\_distribution) | Distribution the target cluster runs. Consumed as a label and as context for human-readable outputs. Acceptable values are free-form strings; the sibling cluster modules emit `minikube` or `k3s` via their `cluster_distribution` output. | `string` | `"unknown"` | no |
| <a name="input_cluster_name"></a> [cluster\_name](#input\_cluster\_name) | Logical name of the target cluster. Propagates into `common_labels` and pins `random_password.grafana.keepers` so provider-version upgrades do not silently rotate the Grafana admin password. Should match the cluster module's `cluster_name`. | `string` | `"tf-local"` | no |
| <a name="input_dns01_cloudflare_api_token_secret_name"></a> [dns01\_cloudflare\_api\_token\_secret\_name](#input\_dns01\_cloudflare\_api\_token\_secret\_name) | Name of a Secret in `cert_manager_namespace` whose `api-token` data key carries a Cloudflare API token scoped to `Zone → DNS → Edit` on the zones in `dns01_cloudflare_dns_zones`. Operator-provisioned (the addons module does not create the Secret itself — keeps the upstream module out of the operator's CF credential pipeline). Empty string skips the dns01 solver entirely, leaving the LE ClusterIssuers HTTP-01-only as in v2.3.0. | `string` | `""` | no |
| <a name="input_dns01_cloudflare_dns_zones"></a> [dns01\_cloudflare\_dns\_zones](#input\_dns01\_cloudflare\_dns\_zones) | DNS zones the Cloudflare DNS-01 solver applies to (cert-manager `selector.dnsZones` filter). HTTP-01 stays the default for hosts outside these zones — DNS-01 only kicks in when a Certificate's DNS name falls under one of these zones. Required when `dns01_cloudflare_api_token_secret_name` is set; ignored when empty. | `list(string)` | `[]` | no |
| <a name="input_enable_cert_manager"></a> [enable\_cert\_manager](#input\_enable\_cert\_manager) | Deploy cert-manager plus Let's Encrypt staging/production `ClusterIssuer`s. Requires `enable_traefik = true` because the HTTP-01 solver template hardcodes ingress class `traefik`. | `bool` | `true` | no |
| <a name="input_enable_kured"></a> [enable\_kured](#input\_enable\_kured) | Deploy kured — a DaemonSet that drains and reboots a node when it observes `/var/run/reboot-required` (the sentinel Ubuntu's unattended-upgrades drops when a kernel/glibc/systemd update needs a reboot to take effect). Without it the operator has to notice the file by hand and reboot manually, or accept that nodes silently run on a stale kernel until the next planned reboot. Default off so existing operators don't get a surprise extra workload until they opt in. | `bool` | `false` | no |
| <a name="input_enable_monitoring"></a> [enable\_monitoring](#input\_enable\_monitoring) | Deploy kube-prometheus-stack (Prometheus + Grafana + Alertmanager + node-exporter + kube-state-metrics + operator). This module does NOT publish Grafana on any public hostname; its Service `kube-prometheus-stack-grafana.<monitoring_namespace>` is reachable cluster-internal, and consumers wire their own Ingress/IngressRoute at the domain of their choice. | `bool` | `true` | no |
| <a name="input_enable_namespace_limits"></a> [enable\_namespace\_limits](#input\_enable\_namespace\_limits) | Apply a default `ResourceQuota` and `LimitRange` to each module-managed namespace. Disable only if quotas are enforced out-of-band. | `bool` | `true` | no |
| <a name="input_enable_ops_workload"></a> [enable\_ops\_workload](#input\_enable\_ops\_workload) | Create a demo `ops` StatefulSet that exercises the cluster's default StorageClass. Used as a smoke test; safe to disable in production stacks. | `bool` | `true` | no |
| <a name="input_enable_traefik"></a> [enable\_traefik](#input\_enable\_traefik) | Deploy Traefik as the cluster ingress controller via Helm. Traefik lands in the `ingress-controller` namespace regardless of distribution. | `bool` | `true` | no |
| <a name="input_enable_traefik_dashboard"></a> [enable\_traefik\_dashboard](#input\_enable\_traefik\_dashboard) | Expose the Traefik dashboard via `IngressRoute` at `traefik.<base_domain>`. Requires `enable_traefik = true`. | `bool` | `true` | no |
| <a name="input_ingress_controller_namespace"></a> [ingress\_controller\_namespace](#input\_ingress\_controller\_namespace) | Namespace for the Traefik Helm release. Named after the role (not the product) so downstream stacks can address it the same way across distributions. | `string` | `"ingress-controller"` | no |
| <a name="input_kube_prometheus_stack_version"></a> [kube\_prometheus\_stack\_version](#input\_kube\_prometheus\_stack\_version) | kube-prometheus-stack Helm chart version | `string` | `"96.11.1"` | no |
| <a name="input_kubeconfig_path"></a> [kubeconfig\_path](#input\_kubeconfig\_path) | Path to the kubeconfig file for the target cluster. Typically wired from `module.<cluster>.kubeconfig_path` where <cluster> is `terraform-minikube-k8s`, `terraform-k3s-k8s`, or any other module exporting that output. The file is opened lazily at API-call time, so it may not exist yet when this module is planned — convenient for single-phase `terraform apply` against a cold cluster. | `string` | n/a | yes |
| <a name="input_kured_blocking_alerts"></a> [kured\_blocking\_alerts](#input\_kured\_blocking\_alerts) | Alert names that hold kured's reboots while any of them is pending or firing, so a node is not rebooted while the cluster has not recovered from the previous one (storage resyncing, a database replica down, a node still NotReady). Matched exactly; other alerts do not block. Keep the list to alerts with a meaningful `for:` that resolve on recovery: one that flaps in and out of pending holds reboots indefinitely. Empty (default) or an empty `kured_prometheus_url` turns the check off. | `list(string)` | `[]` | no |
| <a name="input_kured_end_time"></a> [kured\_end\_time](#input\_kured\_end\_time) | Latest time-of-day kured will start a reboot. Set both start and end to `00:00` to allow rebooting around the clock. | `string` | `"23:59"` | no |
| <a name="input_kured_namespace"></a> [kured\_namespace](#input\_kured\_namespace) | Namespace kured runs in. Defaults to `kube-system` so the DaemonSet's host-level reboot work doesn't compete with tenant ResourceQuotas. | `string` | `"kube-system"` | no |
| <a name="input_kured_prometheus_url"></a> [kured\_prometheus\_url](#input\_kured\_prometheus\_url) | Base URL of the Prometheus (or Prometheus-compatible query API, e.g. Thanos, VictoriaMetrics) kured asks for active (pending or firing) alerts before each reboot, e.g. `http://prometheus.monitoring.svc:9090`. Not Alertmanager. If the query fails, kured treats the reboot as blocked, so an unreachable Prometheus pauses reboots. Set together with `kured_blocking_alerts`; empty disables the check. | `string` | `""` | no |
| <a name="input_kured_reboot_days"></a> [kured\_reboot\_days](#input\_kured\_reboot\_days) | Days of week (lowercase) on which kured is allowed to reboot a node. Default = every day; tighten to `["sat", "sun"]` if your operator wants kernel reboots to land in the weekend window. | `list(string)` | ```[ "su", "mo", "tu", "we", "th", "fr", "sa" ]``` | no |
| <a name="input_kured_start_time"></a> [kured\_start\_time](#input\_kured\_start\_time) | Earliest time-of-day (24h, node-local) kured will start considering nodes for reboot. Pairs with `kured_end_time` to define a maintenance window. | `string` | `"00:00"` | no |
| <a name="input_kured_time_zone"></a> [kured\_time\_zone](#input\_kured\_time\_zone) | Timezone used to interpret `kured_start_time` / `kured_end_time` / `kured_reboot_days`. Defaults to UTC; override with the operator-local zone (e.g. `America/Denver`) to make the maintenance window match wall-clock expectations. | `string` | `"UTC"` | no |
| <a name="input_kured_tolerations"></a> [kured\_tolerations](#input\_kured\_tolerations) | Tolerations for the kured DaemonSet. kured only reboots nodes it runs on, so a node taint it doesn't tolerate silently exempts that node from coordinated (drain + cluster-wide lock) reboots — leaving it to reboot on its own schedule, possibly alongside another node. Default mirrors the chart's own (control-plane / master NoSchedule); pass `[{ operator = "Exists" }]` to run on every node regardless of taints. | ```list(object({ key = optional(string) operator = optional(string) value = optional(string) effect = optional(string) }))``` | ```[ { "effect": "NoSchedule", "key": "node-role.kubernetes.io/control-plane" }, { "effect": "NoSchedule", "key": "node-role.kubernetes.io/master" } ]``` | no |
| <a name="input_kured_version"></a> [kured\_version](#input\_kured\_version) | Helm chart version for kubereboot/kured. Pinned so an upstream re-tag doesn't silently change behavior across applies. | `string` | `"6.1.0"` | no |
| <a name="input_letsencrypt_email"></a> [letsencrypt\_email](#input\_letsencrypt\_email) | Email registered with Let's Encrypt (required when `enable_cert_manager = true`). Must be a real mailbox — Let's Encrypt rate-limits RFC-2606 reserved domains (example.com, example.org, example.net, example.invalid, test, localhost). | `string` | `"admin@example.com"` | no |
| <a name="input_monitoring_alertmanager_extra_values"></a> [monitoring\_alertmanager\_extra\_values](#input\_monitoring\_alertmanager\_extra\_values) | Extra values merged into the kube-prometheus-stack chart's `alertmanager:` block. Use for operator-side overrides this module does not model directly — most commonly `alertmanagerSpec.externalUrl` so notification links (the email "View in Alertmanager" button, generator URLs) resolve to a browser-reachable host instead of the in-cluster Service name. Helm deep-merges over the chart defaults, so unset keys keep chart behaviour. Empty map (default) preserves existing behaviour. | `any` | `{}` | no |
| <a name="input_monitoring_apiserver_drop_metrics"></a> [monitoring\_apiserver\_drop\_metrics](#input\_monitoring\_apiserver\_drop\_metrics) | Metric names the apiserver ServiceMonitor drops (exact names, e.g. `apiserver_watch_list_duration_seconds_bucket`). The apiserver's histograms carry a series per resource type, so every CRD adds to them; the ones no chart rule or dashboard reads can go. The chart's own default apiserver relabeling is kept. Empty (default) = chart behaviour. | `list(string)` | `[]` | no |
| <a name="input_monitoring_disabled_default_rules"></a> [monitoring\_disabled\_default\_rules](#input\_monitoring\_disabled\_default\_rules) | Names of kube-prometheus-stack's built-in alert rules to switch off (`defaultRules.disabled`), e.g. `NodeBondingDegraded` on nodes whose bonds keep cable-less standby ports. The rule is not evaluated at all, unlike muting it in Alertmanager, where it still fires. Empty (default) = all chart rules on. | `list(string)` | `[]` | no |
| <a name="input_monitoring_grafana_extra_values"></a> [monitoring\_grafana\_extra\_values](#input\_monitoring\_grafana\_extra\_values) | Extra values merged into the kube-prometheus-stack chart's `grafana:` block. Use for operator-side overrides this module does not model directly — `envFromSecret` for OIDC env injection, `grafana.ini` config blocks (auth.generic\_oauth, dashboards.default\_home\_dashboard\_path), persistence, plugins. Module-side defaults (sidecar.dashboards.enabled = true) stay applied; operator override wins per top-level `grafana:` key. Empty map (default) preserves existing behaviour. Since Grafana chart 15 (kube-prometheus-stack 95), `REQ_USERNAME` / `REQ_PASSWORD` (and `_FILE`) in `sidecar.<type>.env` fail the render; use `GRAFANA_API_USERNAME` / `GRAFANA_API_PASSWORD`. | `any` | `{}` | no |
| <a name="input_monitoring_head_series_budget"></a> [monitoring\_head\_series\_budget](#input\_monitoring\_head\_series\_budget) | Series in a Prometheus head block above which `PrometheusHeadSeriesOverBudget` fires (for 1 h). Prometheus memory grows with it. 0 (default) = no alert. | `number` | `0` | no |
| <a name="input_monitoring_kubelet_samples_alert_threshold"></a> [monitoring\_kubelet\_samples\_alert\_threshold](#input\_monitoring\_kubelet\_samples\_alert\_threshold) | On k3s: samples per kubelet `/metrics` scrape (after relabeling) above which `KubeletMetricsIncludeControlPlane` fires. A kubelet's own metrics are about 3,000 samples; the control plane's families, which a k3s server's kubelet endpoint also serves, add tens of thousands. | `number` | `10000` | no |
| <a name="input_monitoring_namespace"></a> [monitoring\_namespace](#input\_monitoring\_namespace) | Namespace for the kube-prometheus-stack Helm release (Prometheus / Grafana / Alertmanager / node-exporter / kube-state-metrics / operator). The module does not publish Grafana on a public hostname — downstream stacks wire their own Ingress/IngressRoute at the `kube-prometheus-stack-grafana` Service in this namespace. | `string` | `"monitoring"` | no |
| <a name="input_monitoring_node_exporter_textfile_dir"></a> [monitoring\_node\_exporter\_textfile\_dir](#input\_monitoring\_node\_exporter\_textfile\_dir) | Host directory the node-exporter textfile collector reads `*.prom` files from (e.g. `/var/lib/node_exporter/textfile`), so host-side scripts can publish metrics. The exporter sees the host root at `/host/root`, so no extra mount is needed. Empty (default) = collector off, chart behaviour. | `string` | `""` | no |
| <a name="input_monitoring_prometheus_extra_values"></a> [monitoring\_prometheus\_extra\_values](#input\_monitoring\_prometheus\_extra\_values) | Extra values merged into the kube-prometheus-stack chart's `prometheus:` block. Use for operator-side overrides this module does not model directly — most commonly `prometheusSpec.externalUrl` so an alert's `Source`/generator link resolves to a browser-reachable host instead of the in-cluster Service name. Helm deep-merges over the chart defaults (the module-set `prometheusSpec.resources` requests stay applied), so unset keys keep chart behaviour. Empty map (default) preserves existing behaviour. | `any` | `{}` | no |
| <a name="input_monitoring_prometheus_memory_request"></a> [monitoring\_prometheus\_memory\_request](#input\_monitoring\_prometheus\_memory\_request) | Memory request for the Prometheus server container. Size it to the observed working set (it grows with series count and retention): an under-sized request lets the scheduler pack the node as if Prometheus were small. Set here rather than through `monitoring_prometheus_extra_values` because the module pins this key with a Helm `set`, which wins over values. | `string` | `"512Mi"` | no |
| <a name="input_namespace"></a> [namespace](#input\_namespace) | Namespace for the demo ops StatefulSet. Must appear in `var.namespaces` or be created out-of-band — the StatefulSet depends on the namespace existing. | `string` | `"ops"` | no |
| <a name="input_namespace_pod_security_level"></a> [namespace\_pod\_security\_level](#input\_namespace\_pod\_security\_level) | Pod Security Standards level applied to module-managed namespaces (enforce + audit + warn). `baseline` is safe for most workloads. `restricted` is strictest and may break charts requiring privileged pods. `privileged` effectively disables enforcement. | `string` | `"baseline"` | no |
| <a name="input_namespaces"></a> [namespaces](#input\_namespaces) | Namespaces the module creates with PodSecurity labels, a default `ResourceQuota`, and a default `LimitRange`. Helm-managed namespaces (`cert_manager_namespace`, `ingress_controller_namespace`, `monitoring_namespace`) are NOT in this list because the charts create them — chart-managed namespaces intentionally skip our PodSecurity labels since some workloads need privileged pods (kube-prometheus-stack's node-exporter, cert-manager's webhook, …). | `list(string)` | ```[ "ops" ]``` | no |
| <a name="input_ops_image"></a> [ops\_image](#input\_ops\_image) | Container image for the ops demo workload | `string` | `"alpine:3.24"` | no |
| <a name="input_ops_storage_class_name"></a> [ops\_storage\_class\_name](#input\_ops\_storage\_class\_name) | StorageClass used by the ops StatefulSet's PVC. Leave as `null` to pick the distribution-appropriate built-in: `local-path` on k3s, `standard` on minikube, otherwise the cluster's default StorageClass. Override with any explicit StorageClass name when the operator wants a specific provisioner. | `string` | `null` | no |
| <a name="input_traefik_deployment_kind"></a> [traefik\_deployment\_kind](#input\_traefik\_deployment\_kind) | Workload kind for the Traefik chart. `Deployment` (default) is the chart default — N replicas in `Deployment.spec.replicas`, scheduled freely by the kube-scheduler with optional anti-affinity. `DaemonSet` runs one Traefik pod per eligible node — useful when the cluster has a per-node `LoadBalancer` Service (or `NodePort`) per region/edge and each node needs a local Traefik to terminate the path with `externalTrafficPolicy: Local`. `null` leaves the chart default in place. Note: `DaemonSet` ignores any `replicas` setting and respects pod-level tolerations/nodeSelector to determine eligible nodes. | `string` | `null` | no |
| <a name="input_traefik_external_traffic_policy"></a> [traefik\_external\_traffic\_policy](#input\_traefik\_external\_traffic\_policy) | `externalTrafficPolicy` on the Traefik ingress-controller Service. `Cluster` (default) routes packets through any node and SNATs to the node IP — load is balanced cluster-wide, but client source IPs are lost. `Local` routes only to nodes hosting a Traefik pod and preserves source IPs — at the cost of cluster-wide LB. Set to `Local` when an L2 MetalLB VIP is shared with another `externalTrafficPolicy: Local` Service: MetalLB rejects sharing across mismatched policies (documented constraint), so both Services on a shared VIP must agree. `null` leaves the field unset and Kubernetes defaults to `Cluster`. | `string` | `null` | no |
| <a name="input_traefik_node_selector"></a> [traefik\_node\_selector](#input\_traefik\_node\_selector) | Node selector applied to Traefik pods. Restricts where Traefik schedules — set when only a subset of nodes should run Traefik (e.g. label `workload-tier: edge` on nodes that handle external ingress). Empty map (default) leaves the chart default in place — no restriction. | `map(string)` | `{}` | no |
| <a name="input_traefik_service_type"></a> [traefik\_service\_type](#input\_traefik\_service\_type) | Kubernetes Service type for the Traefik ingress-controller Service. Leave as `null` to pick the distribution-appropriate default: `LoadBalancer` on k3s (klipper-lb assigns the node IP, so `helm --wait` passes), `ClusterIP` on minikube (no built-in LB; External-IP would stay `<pending>` forever and block the release). Override with `NodePort` when an operator wants host-bound ports without klipper-lb or tunnel-style ingress. | `string` | `null` | no |
| <a name="input_traefik_tolerations"></a> [traefik\_tolerations](#input\_traefik\_tolerations) | Tolerations applied to Traefik pods. Required for the pod to land on tainted nodes (e.g. dedicated edge / app-specific tier nodes that the `DaemonSet` should also cover). Standard k8s toleration shape. Empty list (default) leaves the chart default in place — Traefik lands only on un-tainted nodes. | ```list(object({ key = optional(string) operator = optional(string, "Exists") value = optional(string) effect = optional(string) toleration_seconds = optional(number) }))``` | `[]` | no |
| <a name="input_traefik_version"></a> [traefik\_version](#input\_traefik\_version) | Traefik Helm chart version. The chart pins itself to a matching Traefik appVersion via `appVersion`, so chart-version bumps generally also bump the controller binary. | `string` | `"43.4.0"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cert_manager_enabled"></a> [cert\_manager\_enabled](#output\_cert\_manager\_enabled) | Whether cert-manager is deployed |
| <a name="output_grafana_credentials"></a> [grafana\_credentials](#output\_grafana\_credentials) | Grafana admin credentials and in-cluster Service coordinates. Password is randomly generated and kept in Terraform state. Null when `enable_monitoring = false`. Consumers assemble their own public URL — this module does not publish Grafana through Traefik. |
| <a name="output_ingress_class"></a> [ingress\_class](#output\_ingress\_class) | IngressClass name (Traefik). Null when `enable_traefik = false`. |
| <a name="output_monitoring_enabled"></a> [monitoring\_enabled](#output\_monitoring\_enabled) | Whether the Prometheus + Grafana stack is deployed |
| <a name="output_namespaces"></a> [namespaces](#output\_namespaces) | Namespaces created by this module |
| <a name="output_ops_statefulset_name"></a> [ops\_statefulset\_name](#output\_ops\_statefulset\_name) | Name of the demo ops StatefulSet. Null when `enable_ops_workload = false`. |
| <a name="output_traefik_dashboard_url"></a> [traefik\_dashboard\_url](#output\_traefik\_dashboard\_url) | Traefik dashboard URL. Null when the dashboard is not exposed. |
| <a name="output_traefik_enabled"></a> [traefik\_enabled](#output\_traefik\_enabled) | Whether Traefik is deployed |
<!-- END_TF_DOCS -->
