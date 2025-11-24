# 云原生 AI 平台工程实战（单机 K3s + KubeRay + vLLM）

## 快速开始
- 目标：在一台 GPU 云主机上，用 K3s 部署 GPU Operator、KubeRay、RayCluster、vLLM 推理服务与 RayService，并演示 RayJob 的一次性作业提交流程。
- 环境：Ubuntu 22.04，NVIDIA GPU 驱动已预装，`kubectl` 与 `helm` 可用。

### 1. 安装 K3s
- 运行：`sudo ./scripts/install_k3s.sh`
- 验证：`kubectl get nodes` 显示 Ready

### 2. 初始化命名空间
- 运行：`bash scripts/ai_lab.sh setup-namespaces`

### 3. 安装 NVIDIA GPU Operator（禁用驱动）
- 运行：`bash scripts/ai_lab.sh install-gpu-operator`
- 验证 GPU 资源：`kubectl describe node | grep -E 'nvidia.com/gpu'`

### 4. 安装 KubeRay Operator
- 运行：`bash scripts/ai_lab.sh install-kuberay`

### 5. Lab 1：vLLM OpenAI API（NodePort 30001）
- 运行：`bash scripts/ai_lab.sh deploy-vllm`
- 调用示例：
  ```bash
  curl -s http://<节点IP>:30001/v1/models
  curl -s http://<节点IP>:30001/v1/chat/completions \
    -H "Content-Type: application/json" \
    -d '{"model":"TinyLlama/TinyLlama-1.1B-chat-v1.0","messages":[{"role":"user","content":"用一句话介绍课程"}]}'
  ```
- 清理（释放 GPU）：`kubectl delete deployment vllm-openai -n ai-lab`

### 6. Lab 2：RayCluster + Dashboard（NodePort 30000）
- 运行：`bash scripts/ai_lab.sh deploy-ray-cluster`
- 运行：`bash scripts/ai_lab.sh ray-dashboard`
- 访问 Dashboard：`http://<节点IP>:30000`

### 7. Lab 3：RayService（Ray Serve + vLLM，NodePort 30002）
- 运行：`bash scripts/ai_lab.sh deploy-ray-service`
- 访问 Serve 路由：`http://<节点IP>:30002/v1/generate`，请求体：
  ```bash
  curl -s http://<节点IP>:30002/v1/generate \
    -H "Content-Type: application/json" \
    -d '{"prompt":"介绍一下这门课程","max_tokens":64,"temperature":0.1}'
  ```
- 说明：
  - RayService 使用 `serveConfig.import_path: vllm_app:app`，代码通过 ConfigMap 挂载到 Pod（`k8s/ray/vllm-app-configmap.yaml`）。
  - `user_config` 可调整模型与推理参数，默认小模型适合课堂演示。

### 8. Lab 4：RayJob（真实 LoRA 微调，教学专用版）
- 运行：`bash scripts/ai_lab.sh submit-ray-job`
- 观察日志：
  - `kubectl get pods -n ai-lab`
  - `kubectl logs <RayJob Worker Pod> -n ai-lab`
- 说明：使用 TinyLlama + LoRA + 50 条样例数据，5-10 分钟完成；作业结束自动销毁。

### 9. Lab 5：部署微调后的模型并测试效果（NodePort 30003）
- 运行：`bash scripts/ai_lab.sh deploy-lora-service`
- 访问路由：`http://<节点IP>:30003/v1/generate`
- 测试示例：
  ```bash
  curl -s http://<节点IP>:30003/v1/generate \
    -H "Content-Type: application/json" \
    -d '{"prompt":"Human: 什么是云原生? Assistant:","max_tokens":64,"temperature":0.1}'
  ```
- 说明：LoRA Adapter 默认从 `/root/.cache/huggingface/lora_adapter` 加载（训练作业已保存到该主机目录），可在 RayService 的 `user_config.adapter_path` 中修改。

### 9. 多租户治理
- 运行：`bash scripts/ai_lab.sh apply-quotas && bash scripts/ai_lab.sh apply-priority`
- 在 Pod 中设置 `priorityClassName: prod-high` 或 `dev-low` 区分优先级。

### 10. 清理环境
- 运行：`bash scripts/ai_lab.sh uninstall`

## 架构概览
- 单机 K3s：控制面轻量，默认 Traefik Ingress，适合课堂演示。
- GPU Operator：容器化驱动与工具链（NFD、Device Plugin、DCGM Exporter）。
- KubeRay：以 CRD 管理 Ray 集群与服务，统一训练与推理。
- vLLM：PagedAttention 提升吞吐与显存利用率，课堂选用小模型避免拉取耗时。
- 多租户：Namespace 配额与 PriorityClass 管理公平与生产优先级。

## 关键文件
- `scripts/ai_lab.sh`：统一的 Bash 入口脚本
- `scripts/install_k3s.sh`：K3s 安装脚本
- `k8s/namespaces.yaml`：基础命名空间
- `k8s/gpu-operator-values.yaml`：禁用 Driver，启用 Toolkit/Device Plugin/DCGM Exporter
- `k8s/ray/ray-cluster.yaml`：单机 Ray 集群与 Dashboard 暴露
- `k8s/ray/ray-job-infer.yaml`：RayJob 训练型示例，完成后销毁集群
- `k8s/ray/ray-job-real-lora.yaml`：真实 LoRA 微调 RayJob，保存适配器到主机缓存
- `k8s/vllm/vllm-deployment.yaml`：vLLM OpenAI API（NodePort 30001，挂载模型缓存）
- `k8s/ray/vllm-app-configmap.yaml`：Ray Serve 应用代码 ConfigMap
- `k8s/ray/ray-service-vllm.yaml`、`k8s/ray/ray-serve-service.yaml`：RayService 与 NodePort 服务（30002）
- `k8s/ray/ray-service-lora.yaml`、`k8s/ray/lora-serve-service.yaml`、`k8s/ray/lora-app-configmap.yaml`：LoRA 推理服务（NodePort 30003）
- `k8s/quota/namespace-quotas.yaml`、`k8s/quota/priority-classes.yaml`：配额与优先级

## 课堂演示建议
- 选择 24GB 显存卡（A10/3090/4090）保证小模型与 Ray 集群稳定运行。
- 云主机预装驱动时保持 `driver.enabled=false`，避免驱动冲突。
- 单卡环境遵循“先销毁后创建”的资源互斥原则，避免 Pending。
- 使用 NodePort 避免 Ingress 路由冲突，统一 IP+端口访问。
- 监控可延伸：DCGM Exporter 对接 Prometheus/Grafana，实现 Zombie Jobs 告警。

## 常见问题
- Ingress 未生效：确认 K3s 默认 Traefik 正常运行；或改用 NodePort 暴露服务。
- 模型拉取慢：先演示 TinyLlama，课堂后再切换更大模型。
- GPU 未识别：确认 GPU Operator 安装成功、Device Plugin 正常、节点能看到 `nvidia.com/gpu`。
- RayService 代码挂载：本示例用 ConfigMap 挂载应用代码，ConfigMap 有 1MB 限制；复杂应用建议构建自定义镜像。
 
## Lab 总览速查
- Lab 1：vLLM OpenAI API（NodePort 30001）
  - 运行：`bash scripts/ai_lab.sh deploy-vllm`
  - 测试：`curl http://<IP>:30001/v1/models`
  - 清理：`kubectl delete deployment vllm-openai -n ai-lab`
- Lab 2：RayCluster + Dashboard（NodePort 30000）
  - 运行：`bash scripts/ai_lab.sh deploy-ray-cluster && bash scripts/ai_lab.sh ray-dashboard`
  - 访问：`http://<IP>:30000`
- Lab 3：RayService（Ray Serve + vLLM，NodePort 30002）
  - 运行：`bash scripts/ai_lab.sh deploy-ray-service`
  - 测试：`curl -s http://<IP>:30002/v1/generate -H 'Content-Type: application/json' -d '{"prompt":"介绍一下这门课程","max_tokens":64}'`
- Lab 4：RayJob（模拟微调任务，训练型）
  - 运行：`bash scripts/ai_lab.sh submit-ray-job`
  - 观察：`kubectl get pods -n ai-lab && kubectl logs <RayJob Worker Pod> -n ai-lab`
- Lab 5：LoRA 推理服务（NodePort 30003）
  - 运行：`bash scripts/ai_lab.sh deploy-lora-service`
  - 测试：`curl -s http://<IP>:30003/v1/generate -H 'Content-Type: application/json' -d '{"prompt":"Human: 什么是云原生? Assistant:","max_tokens":64}'`
