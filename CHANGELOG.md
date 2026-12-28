# terraform-k8s-addons Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [2.20.0] - 2026-12-28

### Security
- Traefik chart 43.4.0 (Traefik v3.8.3; was 42.3.1, v3.7.17): fixes the advisories published between v3.7.18 and v3.7.23, among them unauthenticated memory exhaustion through `Accept-Encoding` in the Compress middleware and unbounded TLS handshakes on TCP routers. Needs Traefik v3.7 or newer. The entry points keep accepting requests for 5 s after SIGTERM, so a pod takes 5 s longer to stop. The CRDs change; this module applies them. Traefik now logs a warning for TLS options that also allow non-post-quantum key exchanges, the defaults included. With the Gateway API provider, install the Gateway API v1.7.0 CRDs first (this module does not enable that provider).
- kube-prometheus-stack 96.11.1 (was 96.7.0): Grafana 13.4.1 (seven CVEs, among them the critical CVE-2026-142621 in SQL Expressions), Prometheus Operator v0.96.0, k8s-sidecar 2.20.0.

## [2.19.0] - 2026-12-18

### Security
- kube-prometheus-stack 96.7.0 (was 93.1.0): Grafana chart 15.4.0, Grafana 13.4.0. Grafana chart 15 fixes GHSA-w924-56xw-8jfv: the dashboard/datasource sidecars sent the Grafana admin credentials with every request, including downloads of `*.url` keys from watched ConfigMaps and Secrets. Since chart 94 Alertmanager (and the admission webhook Deployment, Thanos Ruler) no longer mount a service account token; since 96 Alertmanager uses the distroless image. Prometheus Operator v0.95.2 (was v0.95.1). Alertmanager, the admission webhook and Grafana restart once.
- cert-manager v1.21.4 (was v1.21.3): Go and dependency updates for reported vulnerabilities (CVE-2026-97054 in `net/http` among them), ACME fixes. 1.22.0 is left for later: it changes the ECDSA default curve and adds stricter webhook checks.

### Changed
- `monitoring_node_exporter_textfile_dir`: the textfile flag is now the only `extraArgs` entry. node-exporter chart 6 moved the filesystem excludes to `defaultArgs` and appends `extraArgs` to them; repeating them would make node-exporter refuse to start.
- `apiserver_chart_metric_relabelings` follows the chart's new default: `apiserver_watch_events_dispatch_duration_seconds_bucket` drops the same le buckets as upstream.

## [2.18.0] - 2026-11-08

### Changed
- Traefik chart 42.3.1 (Traefik v3.7.17; was 41.7.1, v3.7.14). Needs Kubernetes 1.30 or newer. Five CRDs gain optional fields.
- kube-prometheus-stack 93.1.0 (was 91.8.2): Prometheus Operator v0.95.1, Prometheus 3.16.0, Grafana 13.3.0. The chart's CRD upgrade job applies the CRDs. Prometheus, Alertmanager and the operator now also select `kubernetes.io/os: linux` nodes. cAdvisor's `container_memory_swap` is no longer dropped (one more series per container).

## [2.17.0] - 2026-11-05

### Added
- `monitoring_node_exporter_textfile_dir`: turns on node-exporter's textfile collector for a host directory, so host-side scripts can publish metrics. The chart's default `extraArgs` are kept. Empty by default.

## [2.16.0] - 2026-11-05

### Added
- `monitoring_disabled_default_rules`: names of kube-prometheus-stack built-in alert rules to switch off (`defaultRules.disabled`), for rules that do not fit a cluster. Empty by default.

## [2.15.1] - 2026-11-03

### Fixed
- kured: pending blocking alerts also hold reboots. Right after a node comes back, a resync alert is still inside its `for:` window and only pending, so the firing-only check of 2.15.0 let the next reboot through.

## [2.15.0] - 2026-11-03

### Added
- kured: `kured_prometheus_url` and `kured_blocking_alerts` hold reboots while any of the listed alerts fires, so the next node is not rebooted before the cluster has recovered from the previous one. A failed Prometheus query also holds the reboot (kured's behaviour). Off by default.

## [2.14.1] - 2026-10-27

### Changed
- Traefik chart 41.7.1 (a minor chart bump: Traefik v3.7.14, plus Hub and Gateway-scoping features left off), cert-manager v1.21.3, ops demo workload on `alpine:3.24`.

## [2.14.0] - 2026-10-17

### Added
- `monitoring_apiserver_drop_metrics`: metric names the apiserver ServiceMonitor drops, on top of the chart's default apiserver relabeling. The apiserver's histograms carry a series per resource type, so every CRD adds to them; the ones no chart rule or dashboard reads can go (on a k3s cluster with ~100 CRDs, nine such histograms were ~115,000 series).

## [2.13.0] - 2026-10-15

### Changed
- On `cluster_distribution = "k3s"` the kubelet ServiceMonitor drops the control plane's metric families (`apiserver_*`, `etcd_*`, `scheduler_*`, …). k3s runs the whole control plane in one process whose kubelet `/metrics` and apiserver `/metrics` serve the same registry, so every server's control-plane series were stored twice (about 70,000 series per server); they are now stored once, from the apiserver job. The chart's own default kubelet relabeling is kept.

### Added
- `KubeletMetricsIncludeControlPlane` alert on k3s: a kubelet `/metrics` scrape returns more than `monitoring_kubelet_samples_alert_threshold` samples (default 10,000; a kubelet's own metrics are about 3,000), i.e. a control-plane family the drop list does not cover is stored twice.
- `monitoring_head_series_budget`: `PrometheusHeadSeriesOverBudget` fires when a Prometheus head block holds more series for 1 h. 0 (default) = no alert.

## [2.12.0] - 2026-10-01

### Added
- `monitoring_prometheus_memory_request` (default `512Mi`, unchanged behaviour) to size the Prometheus memory request.

## [2.11.0] - 2026-10-01

### Changed
- Every Helm release sets `max_history = 3`. Helm stores each revision as a Secret holding the full rendered manifest; unbounded history slowly filled etcd.

## [2.10.0] - 2026-10-01

### Changed
- On `cluster_distribution = "k3s"` the kube-prometheus-stack `kubeControllerManager`, `kubeScheduler`, `kubeProxy` and `kubeEtcd` components are disabled: k3s embeds them with localhost-only metrics, so their targets never came up and the `*Down` alerts fired permanently.

## [2.9.0] - 2026-10-01

### Changed
- `kube_prometheus_stack_version` default `70.0.0` → `91.8.2` (Prometheus Operator v0.94, Prometheus 3.15, Alertmanager 0.34, Grafana 13). Read the chart's UPGRADE.md for 71.x–91.x when overriding the values this module doesn't set; the defaults used here need no changes.
- The chart's CRD upgrade Job (`crds.upgradeJob.enabled`) is on, so a chart bump also upgrades the Prometheus Operator CRDs (Helm never upgrades `crds/` itself).

## [2.8.0] - 2026-10-01

### Changed
- `cert_manager_version` default `v1.16.1` → `v1.21.2`. cert-manager recommends upgrading one minor version at a time: from an older release, pass `cert_manager_version` through each minor (v1.17, v1.18, v1.19, v1.20) before taking the default.
- CRDs are installed with `crds.enabled` + `crds.keep` instead of the deprecated `installCRDs` (same behaviour).

## [2.7.0] - 2026-10-01

### Changed
- `traefik_version` default `39.0.9` → `41.6.1` (Traefik v3.6 → v3.7).
- The Service type moves to `service.spec.type`: chart 41 removed `service.type` and silently defaults the Service to `LoadBalancer`, so the old setting would have been ignored.
- Traefik CRDs are now kept in sync with the chart: rendered from the pinned chart version and server-side applied before the release (Helm installs `crds/` once and never upgrades them). Requires the `gavinbunney/kubectl` provider. Don't call the module with a module-level `depends_on`: Terraform would defer the CRD render to apply and the plan would fail.

## [2.6.0] - 2026-10-01

### Changed
- `kured_version` default `5.6.2` → `6.1.0` (kured 1.23.0). The chart's only 5.x → 6.x break concerns `serviceAccount.extraAnnotations`, which this module doesn't set.

## [2.5.0] - 2026-09-26

### Added
- `kured_tolerations` (list of toleration objects, default = the chart's own control-plane/master `NoSchedule` pair) — tolerations for the kured DaemonSet. kured only reboots nodes it runs on, so a node carrying a taint it didn't tolerate (e.g. a custom `node-role.kubernetes.io/edge` taint) was silently exempt from coordinated drain + lock reboots and left to reboot on its own. Pass `[{ operator = "Exists" }]` to run kured on every node. Default preserves existing behaviour

## [2.4.2] - 2026-06-27

### Added
- `monitoring_prometheus_extra_values` (`any`, default `{}`) — extra values deep-merged into the kube-prometheus-stack chart's `prometheus:` block, mirroring the grafana/alertmanager passthroughs. The motivating case is pinning `prometheusSpec.externalUrl` so a metric alert's `Source`/generator link resolves to a browser-reachable host instead of the in-cluster Service name. The module-set `prometheusSpec.resources` requests stay applied. Empty map preserves existing behaviour

## [2.4.1] - 2026-06-27

### Added
- `monitoring_alertmanager_extra_values` (`any`, default `{}`) — extra values deep-merged into the kube-prometheus-stack chart's `alertmanager:` block, mirroring `monitoring_grafana_extra_values`. The motivating case is pinning `alertmanagerSpec.externalUrl` so notification links (the email "View in Alertmanager" button, generator URLs) resolve to a browser-reachable host instead of the in-cluster Service name. Empty map preserves existing behaviour

## [2.4.0] - 2026-05-09

### Added
- Optional Cloudflare DNS-01 solver on the Let's Encrypt ClusterIssuers via two new module variables — `dns01_cloudflare_api_token_secret_name` (Secret in `cert_manager_namespace` carrying the CF API token under data key `api-token`, operator-provisioned) and `dns01_cloudflare_dns_zones` (zones the solver applies to, gated by cert-manager's `selector.dnsZones`). HTTP-01 stays the default for hosts outside the listed zones. Both vars must be either both empty (HTTP-01 only, v2.3.0 behaviour) or both non-empty — partial coverage is rejected at plan time. Required for Certificates on hosts that can't satisfy HTTP-01 (direct LB endpoints with no port-80 listener, e.g. UDP/raw-TCP services not behind traefik)

### Fixed
- Drop the explicit `ports.websecure.tls.enabled = true` chart-set entry from `traefik.tf`. Chart 39.x ships a stricter values schema that rejects this path as "Additional property tls is not allowed" under `ports.websecure`, despite 34.x accepting it. The chart-side default for the `websecure` entrypoint is already `tls.enabled: true` so behavior is unchanged on both chart versions, and consumers on chart 39.x stop hitting `Error upgrading chart: values don't meet the specifications of the schema(s)` on `terraform apply`

### Added
- `var.traefik_service_type` (default `null`) lets the consumer pin the Traefik Service type. When left `null`, the effective value is distribution-aware: `LoadBalancer` on `cluster_distribution = "k3s"` (klipper-lb assigns the node IP, so the default `helm_release` `wait = true` returns immediately) and `ClusterIP` on `minikube` (no built-in LB; a `LoadBalancer` Service would sit in `EXTERNAL-IP: <pending>` forever and block the release until its 5-minute timeout). `NodePort` is also accepted for operators who want host-bound ports without klipper-lb or an edge tunnel. Behaviour on k3s is unchanged for consumers that do not set the new input
- `var.monitoring_grafana_extra_values` (default `{}`) — extra values merged into the `kube-prometheus-stack` chart's `grafana:` block. Module-side defaults (`sidecar.dashboards.enabled = true`) stay applied; operator override wins per top-level `grafana:` key. Use for `envFromSecret` (OIDC env injection from a consumer-emitted Secret), `grafana.ini.auth.generic_oauth` SSO config, persistence, plugins. Module stays opinion-free on those concerns
- `var.traefik_external_traffic_policy` (default `null`) sets `externalTrafficPolicy` on the Traefik Service. Accepts `Cluster` or `Local`; `null` leaves the chart default in place. Required when an L2 MetalLB VIP is shared with another `Local` Service — MetalLB rejects sharing a VIP across mismatched `externalTrafficPolicy` values (documented constraint), so both Services on a shared VIP must agree. `Local` also preserves client source IPs at the cost of cluster-wide load balancing — packets land only on nodes hosting a Traefik pod
- `var.traefik_deployment_kind` (default `null`) — switches the Traefik chart workload to `DaemonSet` instead of the default `Deployment`. Useful in multi-region edge topologies where each node needs its own local Traefik to terminate `externalTrafficPolicy: Local` Service paths. `null` leaves the chart default in place
- `var.traefik_tolerations` (default `[]`) — pod tolerations applied to Traefik. Required for Traefik to land on tainted nodes (dedicated edge / app-tier nodes). Empty list leaves the chart default in place
- `var.traefik_node_selector` (default `{}`) — pod node selector for Traefik. Restricts scheduling to a labeled subset (e.g. `workload-tier: edge`). Empty map leaves the chart default in place

### Changed
- `var.ops_storage_class_name` default changes from the hardcoded `"local-path"` to `null`. When `null`, the effective value is now distribution-aware: `local-path` on k3s (built-in local-path-provisioner), `standard` on minikube (`k8s.io/minikube-hostpath` — the only StorageClass minikube ships). Consumers on k3s see no behavioural change; consumers on minikube no longer need the per-root workaround `ops_storage_class_name = "standard"`. Explicit overrides still win unchanged
- `var.traefik_version` default bumped from `34.2.0` to `39.0.9`. Chart values used by this module (`service.type`, `ports.web*`, `ingressClass.*`, `providers.kubernetesCRD.allowCrossNamespace`) remain valid in 39.x — diff against 34.2.0 is comments and additive fields. App-version side: 34.2.0 ships Traefik v3.2.x; 39.0.9 ships Traefik v3.6.15. Consumers pinning an older chart explicitly via `traefik_version` see no change

## [1.0.0] - 2026-04-19

### Changed
- **BREAKING**: module no longer publishes Grafana on a public hostname. Rationale: the previous `kubernetes_ingress_v1.grafana` at `grafana.<base_domain>` coupled this module to one specific routing model (Ingress + websecure + TLS annotations) when downstream stacks want to own hostname / ACL / cross-namespace `IngressRoute` themselves. Grafana's Service `kube-prometheus-stack-grafana.<monitoring_namespace>` remains cluster-internal and consumers attach their own route
- **BREAKING**: `grafana_url` output removed (used to be `https://grafana.<base_domain>`; hostname no longer created here). Replace with a URL assembled by the consumer from `grafana_credentials.cluster_host` + the route they publish
- **BREAKING**: `grafana_credentials` shape changed. Old: `{url, username, password}`. New: `{username, password, namespace, service_name, service_port, cluster_host}`. Consumers that read `.password`, `.username` are source-compatible; consumers that read `.url` need to build one themselves (or `kubectl port-forward` the Service during local work)
- **BREAKING**: `create_ops_workload` variable renamed to `enable_ops_workload` so every toggle in this module uses the same `enable_*` prefix (previous mix with `create_*` was a leftover from the monolith). Rename the input in your root stack; behavior is unchanged
- `var.base_domain` documentation reduced in scope to Traefik-dashboard routing only; it no longer influences Grafana anywhere in the module

### Fixed
- `var.namespaces` default no longer contains `"monitoring"`. The value contradicted the variable's own documentation ("Helm-managed namespaces (`ingress-controller`, `cert-manager`, `monitoring`) are NOT in this list because the charts create them") and made this module race `helm_release.monitoring`'s `create_namespace = true` — our `kubernetes_namespace_v1` won the race, stamped `pod-security.kubernetes.io/enforce: baseline` on the namespace, and `kube-prometheus-stack-prometheus-node-exporter` then failed admission (`hostNetwork`, `hostPID`, hostPath volumes, `hostPort: 9100` require `privileged`). The DaemonSet pod was never created, so `helm --wait` blocked until its 15-minute timeout and flipped the release to `failed`. New default: `["ops"]`. Operators who relied on the old default and want the `monitoring` namespace PSS-labeled should set `namespace_pod_security_level = "privileged"` for that namespace — but the chart already creates the namespace itself, so the clean path is to leave it chart-managed.
- Traefik chart now enables `providers.kubernetesCRD.allowCrossNamespace=true` so tenant `IngressRoute`s may reference cluster Services in a different namespace (e.g. the cluster-internal Grafana Service under `monitoring`). Without it Traefik silently drops the route with "forbidden cross-namespace service reference". Applies cluster-wide — operators who need strict per-namespace routing should fence via NetworkPolicy instead

## [0.1.0] - 2026-04-18

Initial release. Extracted from `terraform-minikube-k8s` v2.1.x and `terraform-k3s-k8s` v0.2.x so the platform layer (Traefik / cert-manager / kube-prometheus-stack / namespaces / demo ops workload) can be consumed uniformly on top of any cluster module that exports a `kubeconfig_path`.

### Added
- Traefik `helm_release` (chart-managed `ingress-controller` namespace) + `IngressClass` `traefik`, optional dashboard via `IngressRoute`
- cert-manager `helm_release` with `commonLabels` under `global.` (v1.14+ schema-compatible) + local `cert-manager-cluster-issuers` Helm chart for Let's Encrypt staging + production `ClusterIssuer`s
- kube-prometheus-stack `helm_release` (Prometheus + Grafana + Alertmanager + node-exporter + kube-state-metrics) with `random_password.grafana` keyed on `cluster_name` so provider bumps do not rotate the admin password. Grafana is cluster-internal only at release time (see Unreleased: Grafana Ingress removed, routing is consumer-owned)
- PodSecurity-labeled namespaces (`enforce` + `audit` + `warn`) with optional default `ResourceQuota` + `LimitRange`
- Demo `ops` `StatefulSet` with `runAsNonRoot`, `readOnlyRootFilesystem`, all Linux capabilities dropped, `RuntimeDefault` seccomp, bounded resources — compatible with `restricted` PodSecurity
- `kubeconfig_path`-based provider wiring that is safe for single-phase apply against a cold cluster
- MIT LICENSE, README, CHANGELOG
