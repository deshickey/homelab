CLUSTER_NAME := dev-env
ARGOCD_VERSION := stable

.PHONY: help colima-up cluster-up argocd-install bootstrap docker-up docker-down tunnel-up tunnel-down argocd-password status teardown

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}'

colima-up: ## Start Colima with 4 CPU, 12GB RAM, 60GB Disk and tune inotify limits
	colima start --cpu 4 --memory 12 --disk 60
	colima ssh -- sudo sysctl -w fs.inotify.max_user_watches=524288
	colima ssh -- sudo sysctl -w fs.inotify.max_user_instances=512

cluster-up: ## Create KinD cluster from kind/cluster.yaml
	kind create cluster --name $(CLUSTER_NAME) --config kind/cluster.yaml

argocd-install: ## Install Argo CD and patch server Service to NodePort 30443
	kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
	kubectl apply --server-side -n argocd -f https://githubusercontent.com
	kubectl patch svc argocd-server -n argocd -p '{"spec": {"type": "NodePort", "ports": [{"name": "https", "port": 443, "protocol": "TCP", "targetPort": 8080, "nodePort": 30443}]}}'
	kubectl rollout status deployment/argocd-server -n argocd --timeout=180s

bootstrap: ## Apply Argo CD root App of Apps
	kubectl apply -f apps/root.yaml

docker-up: ## Start standalone Docker services (Prometheus, Alertmanager, Grafana, Home Assistant)
	docker compose -f docker/prometheus.yaml up -d
	docker compose -f docker/home-assistant.yaml up -d

docker-down: ## Stop standalone Docker services
	docker compose -f docker/prometheus.yaml down
	docker compose -f docker/home-assistant.yaml down

tunnel-up: ## Start Cloudflare Tunnel container
	docker compose -f remote-access/cloudflare-tunnel.yaml up -d

tunnel-down: ## Stop Cloudflare Tunnel container
	docker compose -f remote-access/cloudflare-tunnel.yaml down

argocd-password: ## Print initial Argo CD admin password
	@kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d; echo

status: ## Check cluster nodes, Argo CD apps, and standalone containers
	@echo "=== KinD Nodes ==="
	@kubectl get nodes
	@echo "\n=== Argo CD Applications ==="
	@kubectl get applications -n argocd
	@echo "\n=== Standalone Docker Containers ==="
	@docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

teardown: ## Delete KinD cluster and stop Docker services
	-$(MAKE) tunnel-down
	-$(MAKE) docker-down
	kind delete cluster --name $(CLUSTER_NAME)
