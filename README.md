# Kubernetes Homelab (`dev-env`)

Declarative GitOps homelab running on an Intel Core i7 Mac mini (32 GB RAM) via **Colima**, **KinD**, **Argo CD**, and standalone **Docker Compose** services bridged onto the `kind` network.

## Architecture

* **Host Runtime:** Colima (`4 vCPU`, `12 GB RAM`, `60 GB Disk`)
* **Kubernetes (`dev-env`):** 3-node KinD cluster (1 control-plane, 2 workers) managed via Argo CD (`App of Apps` pattern in `apps/`)
  * **Mattermost:** Exposed on host port `8065` (`NodePort 30065`)
  * **Argo CD:** Exposed on host port `8443` (`NodePort 30443`)
  * **Monitoring Agent (`monitoring`):** `kube-state-metrics`, `node-exporter` DaemonSet, and Prometheus v3 in `--agent` mode remote-writing to the standalone Prometheus server
* **Standalone Containers (attached to external `kind` Docker bridge network):**
  * **Prometheus (`:9090`):** Central TSDB with `--web.enable-remote-write-receiver` and alert rule evaluation
  * **Alertmanager (`:9093`):** Alert routing, inhibition rules, and Mattermost webhook notifications
  * **Grafana (`:3000`):** Dashboards querying central Prometheus
  * **Home Assistant (`:8123`):** Smart home hub with HomeKit bridge ports (`21064`, `21065`)
  * **Cloudflare Tunnel (`cloudflared`):** Zero-trust ingress for external access

## Repository Structure

```text
├── apps/                       # Argo CD App of Apps manifests
│   ├── root.yaml
│   ├── monitoring.yaml
│   └── mattermost.yaml
├── kind/
│   ├── cluster.yaml            # 3-node KinD topology & extraPortMappings
│   ├── mattermost/             # Postgres & Mattermost manifests
│   └── monitoring/             # Kustomize + pure YAML monitoring manifests
├── docker/
│   ├── home-assistant.yaml     # Home Assistant Compose file
│   ├── prometheus.yaml         # Prometheus, Alertmanager & Grafana Compose file
│   ├── prometheus/             # Central prometheus.yml & rules.yml
│   └── alertmanager/           # alertmanager.yml (inhibition & webhooks)
├── remote-access/
│   └── cloudflare-tunnel.yaml  # Cloudflared Compose file
└── Makefile                    # Lifecycle & bootstrap automation
```

## Bootstrap Guide

### 1. Prerequisites
Ensure Homebrew packages are installed on macOS:
```bash
brew install colima docker docker-compose kind kubectl
```

### 2. Start Colima & Create the KinD Cluster
```bash
make colima-up
make cluster-up
```

### 3. Install Argo CD & Bootstrap GitOps
```bash
make argocd-install
make bootstrap
```
Retrieve the initial `admin` password and log in at `https://localhost:8443`:
```bash
make argocd-password
```

### 4. Start Standalone Docker Services
Once the `kind` Docker network exists (created during `make cluster-up`), bring up the observability stack and Home Assistant:
```bash
make docker-up
```
To start the Cloudflare Tunnel, create `remote-access/.env` containing `TUNNEL_TOKEN=<your-token>`, then run:
```bash
make tunnel-up
```

### 5. Configure Mattermost Alerting
1. Log into Mattermost at `http://localhost:8065` and complete initial admin setup.
2. Enable **Incoming Webhooks** in **System Console -> Integrations -> Integration Management**.
3. Create an incoming webhook for your alerts channel and copy the generated webhook URL (`http://localhost:8065/hooks/<id>`).
4. Update `docker/alertmanager/alertmanager.yml` with your `<id>` (`http://dev-env-control-plane:30065/hooks/<id>`).
5. Reload Alertmanager:
   ```bash
   docker restart alertmanager
   ```

## Service Endpoints

| Service | Local URL | Internal Docker / Cluster Address |
| :--- | :--- | :--- |
| **Argo CD** | `https://localhost:8443` | `argocd-server.argocd.svc:443` |
| **Mattermost** | `http://localhost:8065` | `http://dev-env-control-plane:30065` |
| **Prometheus** | `http://localhost:9090` | `http://prometheus:9090` |
| **Alertmanager** | `http://localhost:9093` | `http://alertmanager:9093` |
| **Grafana** | `http://localhost:3000` | `http://grafana:3000` |
| **Home Assistant** | `http://localhost:8123` | `http://homeassistant:8123` |

