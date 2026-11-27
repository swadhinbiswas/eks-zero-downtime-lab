provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project = "eks-zero-downtime-lab"
      Owner   = "swadhin"
      Purpose = "Nifty Coders EKS upgrade evidence"
    }
  }
}
