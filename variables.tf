variable "region" {
  description = "AWS region for the lab."
  type        = string
  default     = "ap-southeast-1"
}

variable "cluster_name" {
  description = "EKS cluster name."
  type        = string
  default     = "nifty-eks-lab"
}

variable "kubernetes_version" {
  description = "Initial EKS control plane and blue node group version."
  type        = string
  default     = "1.35"
}

variable "blue_kubernetes_version" {
  description = "Blue node group version. Keep it one minor behind the control plane."
  type        = string
  default     = "1.35"
}

variable "tools_kubernetes_version" {
  description = "Tools node group version. Keep it one minor behind the control plane."
  type        = string
  default     = "1.35"
}

variable "upgrade_version" {
  description = "Target EKS control plane version. Must be one minor version above kubernetes_version."
  type        = string
  default     = "1.36"
}

variable "green_kubernetes_version" {
  description = "Green node group version. Set to upgrade_version after the control plane upgrade."
  type        = string
  default     = "1.35"
}

variable "green_desired_size" {
  description = "Green node group size. Keep at 0 until the control plane is upgraded."
  type        = number
  default     = 0
}
