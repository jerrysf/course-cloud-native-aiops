#!/usr/bin/env bash
set -euo pipefail
NS=${NS:-ai-lab}
KUBERAY_NS=${KUBERAY_NS:-kuberay-system}
GPU_OPERATOR_NS=${GPU_OPERATOR_NS:-gpu-operator}
CMD=${1:-}
if [ -z "$CMD" ]; then
  echo "用法: scripts/ai_lab.sh <command>"
  exit 1
fi
case "$CMD" in
  setup-namespaces)
    kubectl apply -f k8s/namespaces.yaml
    ;;
  install-gpu-operator)
    helm repo add nvidia https://nvidia.github.io/gpu-operator
    helm repo update
    kubectl create namespace "$GPU_OPERATOR_NS" --dry-run=client -o yaml | kubectl apply -f -
    helm upgrade --install gpu-operator nvidia/gpu-operator -n "$GPU_OPERATOR_NS" -f k8s/gpu-operator-values.yaml
    ;;
  install-kuberay)
    helm repo add kuberay https://ray-project.github.io/kuberay-helm
    helm repo update
    kubectl create namespace "$KUBERAY_NS" --dry-run=client -o yaml | kubectl apply -f -
    helm upgrade --install kuberay-operator kuberay/kuberay-operator -n "$KUBERAY_NS"
    ;;
  deploy-ray-cluster)
    kubectl apply -n "$NS" -f k8s/ray/ray-cluster.yaml
    echo "等待 Ray 集群就绪..."
    kubectl wait --for=condition=Ready pod -l ray.io/cluster=ray-cluster -n "$NS" --timeout=300s || true
    ;;
  ray-dashboard)
    kubectl apply -n "$NS" -f k8s/ray/ray-dashboard-service.yaml
    ;;
  submit-ray-job)
    kubectl delete rayservice vllm-rayservice -n "$NS" --ignore-not-found
    kubectl delete svc vllm-rayservice-serve -n "$NS" --ignore-not-found
    kubectl delete ingress vllm-rayservice -n "$NS" --ignore-not-found
    kubectl apply -n "$NS" -f k8s/ray/ray-job-real-lora.yaml
    ;;
  deploy-vllm)
    kubectl apply -n "$NS" -f k8s/vllm/vllm-deployment.yaml
    ;;
  deploy-ray-service)
    kubectl delete deployment vllm-openai -n "$NS" --ignore-not-found
    kubectl delete svc vllm-openai -n "$NS" --ignore-not-found
    kubectl delete ingress vllm-openai -n "$NS" --ignore-not-found
    kubectl apply -n "$NS" -f k8s/ray/vllm-app-configmap.yaml
    kubectl apply -n "$NS" -f k8s/ray/ray-service-vllm.yaml
    kubectl apply -n "$NS" -f k8s/ray/ray-serve-service.yaml
    echo "等待 RayService 就绪..."
    kubectl wait --for=condition=Ready pod -l app=vllm-rayservice-head -n "$NS" --timeout=300s || true
    ;;
  deploy-lora-service)
    kubectl delete rayservice vllm-rayservice -n "$NS" --ignore-not-found
    kubectl delete svc vllm-rayservice-serve -n "$NS" --ignore-not-found
    kubectl delete deployment vllm-openai -n "$NS" --ignore-not-found
    kubectl apply -n "$NS" -f k8s/ray/lora-app-configmap.yaml
    kubectl apply -n "$NS" -f k8s/ray/ray-service-lora.yaml
    kubectl apply -n "$NS" -f k8s/ray/lora-serve-service.yaml
    echo "等待 LoRA RayService 就绪..."
    kubectl wait --for=condition=Ready pod -l app=lora-rayservice-head -n "$NS" --timeout=300s || true
    ;;
  apply-quotas)
    kubectl apply -f k8s/quota/namespace-quotas.yaml
    ;;
  apply-priority)
    kubectl apply -f k8s/quota/priority-classes.yaml
    ;;
  uninstall)
    helm uninstall kuberay-operator -n "$KUBERAY_NS" || true
    helm uninstall gpu-operator -n "$GPU_OPERATOR_NS" || true
    kubectl delete -n "$NS" -f k8s/ray/ray-cluster.yaml || true
    kubectl delete -n "$NS" -f k8s/ray/ray-dashboard-service.yaml || true
    kubectl delete -n "$NS" -f k8s/ray/ray-job-infer.yaml || true
    kubectl delete -n "$NS" -f k8s/vllm/vllm-deployment.yaml || true
    kubectl delete -n "$NS" -f k8s/ray/ray-service-vllm.yaml || true
    kubectl delete -n "$NS" -f k8s/ray/vllm-app-configmap.yaml || true
    kubectl delete -n "$NS" -f k8s/ray/ray-serve-service.yaml || true
    ;;
  *)
    echo "未知命令: $CMD"
    exit 1
    ;;
esac
