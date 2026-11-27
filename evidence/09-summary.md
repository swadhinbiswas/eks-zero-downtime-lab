# EKS zero-downtime lab: actual run

Date: 2026-11-27, Asia/Dhaka. Region: `ap-southeast-1`. AWS account: `<account-id>` (lab profile `nifty-lab`).

## What was built

- EKS cluster `nifty-eks-lab`, control plane upgraded from **1.35** to **1.36**.
- Blue node group: two `t3.small` nodes on **1.35**, used as the old capacity.
- Green node group: two `t3.small` nodes on **1.36**, used as the new capacity.
- Tools node group: one `t3.micro` node on 1.35, pinned to the load generator so the measurement survived the blue drains.
- Workload: six nginx replicas, a ClusterIP service, readiness probes, `maxUnavailable: 0`, a PodDisruptionBudget with `minAvailable: 4`, a 5-second `preStop` sleep and a 30-second termination grace period.
- No NAT gateway and no load balancer. Public subnets, public EKS endpoint, short-lived lab.

## What happened

1. The control plane upgrade to 1.36 completed successfully.
2. A Terraform apply with the old `kubernetes_version = 1.35` then reverted the control plane to 1.35. The config was updated to 1.36 and the control plane was upgraded again. The data plane stayed up with zero HTTP failures.
3. The green node group was updated to 1.36 and scaled to two nodes. Both green nodes joined and became Ready.
4. The first blue drain moved the six web pods to green but produced **one failed request out of 44**. The failure was a terminating-pod race: a pod was killed while a request was in flight and the endpoint had not been removed yet.
5. A 5-second `preStop` sleep and a 30-second termination grace period were added to the deployment.
6. The workload was moved back to blue with a rolling update, then drained again.
7. The second drain produced **79 successful requests and 0 failures**. All six web pods ended on the 1.36 green nodes. The blue nodes were left cordoned as rollback capacity.

## Evidence files

- `architecture.png`, `architecture.svg`: VPC, control plane, blue/green/tools node groups, Service and PDB.
- `load-test-results.png`: the 43/44 and 79/79 drain results.
- `drain-window-summary.csv`: the counts used in the chart.
- `01-terraform-plan.txt`, `02-terraform-apply.txt`: cluster creation.
- `02b-tools-nodegroup.txt`, `02c-node-sg-rule.txt`: tools node and cross-node pod traffic fix.
- `04-control-plane-upgrade.log`, `04b-control-plane-upgrade-2.log`: control plane update status.
- `05f-green-version-cli.log`, `05g-green-scale.log`: green node group version and scale.
- `06-green-nodes.txt`: green node join check.
- `07-drain-blue.log`, `07b-drain-blue.log`: first and second drain output.
- `load-test-drain.log`: first drain window, 1 failure in 44 requests.
- `load-test-drain2.log`: second drain window, 79 requests, 0 failures.
- `08-load-test-summary.txt`: `total=79 failed=0`.
- `08-final-state.txt`: final cluster, nodes, pods and PDB.
- `10-destroy.txt`: cleanup.

## Cleanup verification

After `terraform destroy`, the account had no EKS clusters, no running EC2 instances tagged for the lab, no lab VPCs, no EBS volumes, no Elastic IPs, no NAT gateways, no load balancers, no lab security groups, no lab IAM roles or policies, and no EKS CloudWatch log group. The EKS OIDC provider was removed. The only remaining item is the customer-managed KMS key in `PendingDeletion` until 2026-12-27, which is the AWS-required deletion window.

## Cost

The lab ran for under an hour. The on-demand cost was well under $1: the EKS control plane, four `t3.small` nodes, one `t3.micro` tools node, EBS and a KMS key. No NAT gateway or load balancer. The cluster and VPC were destroyed after the evidence was captured.

## Claim boundary

This is a small lab, not production. The CV bullet may say that an EKS 1.35 to 1.36 upgrade and a six-replica node-group migration were completed with a PodDisruptionBudget, a preStop drain delay and 79/79 successful requests. It must not claim a large production fleet, multi-tenant platform ownership, an on-call rotation or a control-plane upgrade at production scale. The first drain's single failure and the preStop fix are part of the honest interview story.
