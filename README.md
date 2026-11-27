# EKS zero-downtime upgrade lab

A small, disposable Amazon EKS lab that upgrades a control plane from Kubernetes **1.35** to **1.36** and moves a six-replica workload from a 1.35 blue node group to a 1.36 green node group without dropping requests.

This is lab evidence, not a production platform. The value is the upgrade path, the drain behavior, the failed-request measurement and the cleanup.

![Architecture](evidence/architecture.png)

## Result

| Drain | Requests | HTTP 200 | Failed | Outcome |
|---|---:|---:|---:|---|
| First, before the preStop fix | 44 | 43 | 1 | A terminating pod received a request |
| Second, after the preStop fix | 79 | 79 | 0 | Passed |

![Drain results](evidence/load-test-results.png)

- **Control plane:** 1.35 to 1.36.
- **Blue node group:** 2 x `t3.small` on 1.35, the old capacity.
- **Green node group:** 2 x `t3.small` on 1.36, the new capacity.
- **Tools node group:** 1 x `t3.micro` on 1.35, pinned to the load generator.
- **Workload:** 6 nginx replicas, `maxUnavailable: 0`, `maxSurge: 1`, readiness probes, a PodDisruptionBudget with `minAvailable: 4`, a 5-second `preStop` sleep and a 30-second grace period.
- **Load:** 1 request per second through the Service DNS name from the tools node.
- **Cost:** under $1 for the under-one-hour run.
- **Cleanup:** no active EKS, EC2, VPC, EBS, EIP, NAT, load balancer, lab security group, IAM role or log group remained. The KMS key is `PendingDeletion` until 2026-12-27.

The raw load logs continue after each drain and include idle requests. The drain-window counts used above are in [`evidence/drain-window-summary.csv`](evidence/drain-window-summary.csv) and match [`evidence/08-load-test-summary.txt`](evidence/08-load-test-summary.txt).

## The failure and the fix

The first drain moved the six web pods to the green nodes, but one request failed out of 44. A terminating pod was killed while a request was in flight, and the Service endpoint had not been removed yet.

The fix was the standard graceful-shutdown pattern:

- A 5-second `preStop` sleep, so the endpoint controller can remove the pod before nginx stops.
- A 30-second `terminationGracePeriodSeconds`, so the pod can finish in-flight work.
- A PodDisruptionBudget with `minAvailable: 4`, so the drain cannot remove too many replicas at once.
- A Deployment with `maxUnavailable: 0` and `maxSurge: 1`.

The second drain passed **79/79**. The first failure is documented in [`evidence/load-test-drain.log`](evidence/load-test-drain.log) and [`evidence/07-drain-blue.log`](evidence/07-drain-blue.log). The passing run is in [`evidence/load-test-drain2.log`](evidence/load-test-drain2.log) and [`evidence/07b-drain-blue.log`](evidence/07b-drain-blue.log).

## What this proves

- Terraform for a VPC, EKS, IAM roles, managed node groups and a public-subnet lab with no NAT gateway.
- A real EKS control-plane upgrade, not a claim on a CV.
- A blue/green node-group migration with the old group kept as rollback capacity.
- PodDisruptionBudget and `preStop` behavior under an actual drain.
- A load test that counts failed requests instead of assuming zero downtime.
- Cost control and a verified teardown.

## Quick start

### Prerequisites

- AWS CLI v2 with a valid session.
- Terraform 1.6 or later.
- `kubectl`.
- `timeout` from GNU coreutils, or `gtimeout` on macOS, for the load-test collector.
- Permission to create VPC, EKS, IAM, EC2 and EBS resources.
- A dedicated lab account or profile. Do not run this in a shared production account.

Check the session and the supported EKS versions:

```bash
aws sts get-caller-identity
./scripts/check-versions.sh ap-southeast-1
```

Pick two consecutive versions from the standard-support list. The committed example uses 1.35 and 1.36.

### 1. Create the cluster

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform apply -auto-approve
```

The first apply creates:

- The VPC with two public subnets, an internet gateway and no NAT gateway.
- The EKS control plane on 1.35.
- The blue node group on 1.35 with two nodes.
- The tools node group on 1.35 with one `t3.micro`.
- The green node group on 1.35 with zero nodes.

Configure kubectl:

```bash
aws eks update-kubeconfig --name nifty-eks-lab --region ap-southeast-1
kubectl get nodes -o wide
```

### 2. Deploy the workload and load generator

```bash
./scripts/deploy.sh
kubectl get pdb -n zero-downtime
```

Start the log collector in the background:

```bash
nohup ./scripts/load-test.sh 2700 evidence/load-test.log \
  >/tmp/eks-lab-load-test.out 2>&1 &
echo $! > /tmp/eks-lab-load-test.pid
```

The load generator runs on the tools node, so it survives the blue drains. Confirm it returns `200`:

```bash
tail -5 evidence/load-test.log
```

### 3. Upgrade the control plane

```bash
./scripts/upgrade-control-plane.sh nifty-eks-lab ap-southeast-1 1.36 \
  | tee evidence/control-plane-upgrade.log
```

Use the actual target version from `terraform.tfvars`. The script polls the EKS update until it reaches `Successful`.

### 4. Reconcile Terraform and update the green group

Update `terraform.tfvars` so the control plane and green group are on 1.36 while blue and tools stay on 1.35:

```hcl
kubernetes_version       = "1.36"
green_kubernetes_version = "1.36"
blue_kubernetes_version  = "1.35"
tools_kubernetes_version = "1.35"
```

Then apply:

```bash
terraform apply -auto-approve
```

The EKS module ignores `desired_size` changes after creation, so scale the green group with the EKS API:

```bash
GREEN=$(aws eks list-nodegroups --cluster-name nifty-eks-lab --region ap-southeast-1 \
  --query 'nodegroups' --output text | tr '\t' '\n' | grep '^green-')

aws eks update-nodegroup-config \
  --cluster-name nifty-eks-lab \
  --nodegroup-name "$GREEN" \
  --scaling-config minSize=0,maxSize=3,desiredSize=2 \
  --region ap-southeast-1
```

Wait for the green nodes:

```bash
kubectl wait --for=condition=Ready node -l role=green --timeout=600s
kubectl get nodes -l role=green -o wide
```

### 5. Drain the blue nodes

```bash
./scripts/drain-blue.sh | tee evidence/drain-blue.log
kubectl get pods -n zero-downtime -o wide
```

The PodDisruptionBudget keeps at least four replicas available. The Deployment controller moves evicted pods to the green nodes.

### 6. Capture the evidence and clean up

```bash
./scripts/collect-evidence.sh nifty-eks-lab ap-southeast-1 evidence/after.txt
kill "$(cat /tmp/eks-lab-load-test.pid)" 2>/dev/null || true
./scripts/summarize-load-test.sh evidence/load-test.log \
  | tee evidence/load-test-summary.txt
```

If the green group fails, cordon the green nodes and uncordon the blue nodes:

```bash
./scripts/rollback.sh
```

Destroy the lab when the evidence is captured:

```bash
./scripts/destroy.sh
```

Do not leave the cluster running. The control plane costs money even when idle.

## Terraform gotchas

These are the things that cost time in the actual run.

1. **Use `cluster_version` inside a node group, not `kubernetes_version`.** The EKS module expects `cluster_version` in each `eks_managed_node_groups` entry. A `kubernetes_version` key is ignored.
2. **The module ignores `desired_size` after creation.** Change the green group with `aws eks update-nodegroup-config`, not a Terraform apply. The module has `ignore_changes = [scaling_config[0].desired_size]` on purpose, so an autoscaler can own the size.
3. **Update `kubernetes_version` before the next apply after a manual control-plane upgrade.** If Terraform still has 1.35 while EKS is on 1.36, the next apply can try to revert the cluster. This happened during the run and is why the final flow updates `terraform.tfvars` first.
4. **Public subnets keep the lab cheap, not production-safe.** There is no NAT gateway and no load balancer. The EKS endpoint is public. Destroy the lab after the test.

## Validation

Run these checks before committing:

```bash
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
kubectl kustomize k8s/ >/dev/null
bash -n scripts/*.sh
python3 scripts/plot-results.py   # requires matplotlib
```

These pass on the committed tree. The repository does not include a GitHub Actions workflow yet. Add one for `terraform fmt`, `terraform validate` and `kubectl kustomize` if you want CI.

## Repository layout

```text
.
├── main.tf                     # VPC, EKS, blue/green/tools node groups
├── variables.tf                # versions, region, cluster name
├── outputs.tf                  # cluster endpoint and kubeconfig command
├── terraform.tfvars.example    # version and region template
├── requirements.txt            # matplotlib for the chart
├── k8s/
│   ├── namespace.yaml
│   ├── deployment.yaml         # 6 nginx replicas, PDB, preStop, grace
│   ├── service.yaml
│   ├── pdb.yaml
│   ├── loadgen.yaml            # curl once per second on the tools node
│   └── kustomization.yaml
├── scripts/
│   ├── check-versions.sh
│   ├── deploy.sh
│   ├── load-test.sh
│   ├── upgrade-control-plane.sh
│   ├── wait-for-green.sh
│   ├── drain-blue.sh
│   ├── rollback.sh
│   ├── collect-evidence.sh
│   ├── summarize-load-test.sh
│   ├── plot-results.py
│   └── destroy.sh
└── evidence/
    ├── architecture.png / .svg / .dot
    ├── load-test-results.png
    ├── drain-window-summary.csv
    ├── 09-summary.md
    └── raw logs and command output
```

## Evidence

Start with [`evidence/09-summary.md`](evidence/09-summary.md). It is the short narrative of the actual run.

| File | What it shows |
|---|---|
| [`evidence/architecture.png`](evidence/architecture.png) | VPC, control plane, blue/green/tools node groups, Service and PDB |
| [`evidence/load-test-results.png`](evidence/load-test-results.png) | 43/44 and 79/79 drain results, generated by `scripts/plot-results.py` |
| [`evidence/drain-window-summary.csv`](evidence/drain-window-summary.csv) | The counts used in the chart |
| [`evidence/01-terraform-plan.txt`](evidence/01-terraform-plan.txt) | Terraform plan |
| [`evidence/02-terraform-apply.txt`](evidence/02-terraform-apply.txt) | Cluster creation |
| [`evidence/04-control-plane-upgrade.log`](evidence/04-control-plane-upgrade.log) | First control-plane upgrade |
| [`evidence/04b-control-plane-upgrade-2.log`](evidence/04b-control-plane-upgrade-2.log) | Second control-plane upgrade after the Terraform revert |
| [`evidence/05f-green-version-cli.log`](evidence/05f-green-version-cli.log) | Green node group version update |
| [`evidence/05g-green-scale.log`](evidence/05g-green-scale.log) | Green node group scale to two nodes |
| [`evidence/07-drain-blue.log`](evidence/07-drain-blue.log) | First drain, one failure |
| [`evidence/07b-drain-blue.log`](evidence/07b-drain-blue.log) | Second drain, clean |
| [`evidence/load-test-drain.log`](evidence/load-test-drain.log) | First drain load log |
| [`evidence/load-test-drain2.log`](evidence/load-test-drain2.log) | Second drain load log |
| [`evidence/08-load-test-summary.txt`](evidence/08-load-test-summary.txt) | `total=79 failed=0` |
| [`evidence/08-final-state.txt`](evidence/08-final-state.txt) | Final nodes, pods and PDB |
| [`evidence/10-destroy.txt`](evidence/10-destroy.txt) | Teardown |

The AWS account ID is redacted from the public logs.

## Cleanup verification

After the run, these checks were run in `ap-southeast-1`:

| Resource | Observed |
|---|---|
| EKS clusters | none |
| EC2 instances with `Project=eks-zero-downtime-lab` | none |
| VPCs with `Project=eks-zero-downtime-lab` | none |
| EBS volumes with `Project=eks-zero-downtime-lab` | none |
| Elastic IPs | none |
| NAT gateways | none |
| Load balancers | none |
| Security groups matching `*nifty-eks-lab*` | none |
| IAM roles and policies matching the lab | none |
| EKS OIDC provider | removed |
| CloudWatch log group `/aws/eks/nifty-eks-lab/cluster` | removed |
| KMS key `nifty-eks-lab cluster encryption key` | `PendingDeletion` until 2026-12-27 |

AWS does not allow a customer-managed KMS key to be deleted immediately. The key is disabled and scheduled for deletion. No active compute, network or storage resources remain.

## Scope and limitations

- One cluster, one region, two AZs, six replicas. Not a large multi-tenant fleet.
- Public subnets and a public EKS endpoint to avoid NAT and load balancer costs. Not a production network design.
- The load generator uses the Service DNS name from inside the cluster. It is a service-availability test, not a full production traffic model.
- The first drain failed one request. The preStop fix is the lesson, not a claim that the first attempt was perfect.
- The lab does not cover RDS, CodePipeline, CodeBuild, Datadog, BigPanda, Zabbix, certifications or formal change management. Those are separate gaps.
- The KMS key remains in `PendingDeletion` for the AWS-required window.

## What I would do next

- Add a Prometheus and Grafana panel for request rate, error rate and pod readiness during the drain.
- Add a GitHub Actions workflow for `terraform fmt`, `terraform validate` and `kubectl kustomize`.
- Add `checkov` or `trivy config` to the validation path.
- Try a control-plane upgrade with the blue group kept at the previous version for a longer rollback window.
- Add a canary or blue/green Service-level rollout on top of the node-group migration.
- Move the Terraform state to S3 with locking for a reusable environment.

## License

MIT. See [`LICENSE`](LICENSE).
