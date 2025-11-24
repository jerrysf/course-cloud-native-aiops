#!/usr/bin/env bash
set -euo pipefail
if [[ $EUID -ne 0 ]]; then
  echo "请使用 sudo 运行：sudo ./scripts/install_k3s.sh"
  exit 1
fi
curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="server --write-kubeconfig-mode 644" sh -
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
echo "K3s 安装完成，KUBECONFIG=/etc/rancher/k3s/k3s.yaml"
kubectl get nodes
