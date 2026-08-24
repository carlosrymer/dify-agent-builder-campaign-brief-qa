variable "region" {
  description = "AWS region."
  type        = string
  default     = "us-east-1"
}

variable "name_prefix" {
  description = <<-EOT
    Prefix for every resource name. The IAM user I deploy with is scoped to
    `frontier-*`, so anything outside that prefix gets AccessDenied by design.
  EOT
  type        = string
  default     = "frontier-dify"

  validation {
    condition     = startswith(var.name_prefix, "frontier-")
    error_message = "name_prefix must start with 'frontier-' to stay inside the deployer IAM boundary."
  }
}

variable "vpc_cidr" {
  description = "CIDR for the VPC."
  type        = string
  default     = "10.60.0.0/16"
}

variable "azs" {
  description = "Availability zones. Two is the EKS minimum; RDS multi-AZ needs two subnets regardless."
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "kubernetes_version" {
  description = "EKS control plane version."
  type        = string
  default     = "1.31"
}

variable "node_instance_types" {
  description = <<-EOT
    Managed node group instance types. Dify's core set (api, worker, beat, web,
    plugin daemon, sandbox, agent backend, agent sandbox, two Squids) wants
    roughly 6-8 GiB of requests before any headroom, so t3.large x2 is the
    realistic floor rather than a comfortable target.
  EOT
  type        = list(string)
  default     = ["t3.large"]
}

variable "node_desired_size" {
  type    = number
  default = 2
}

variable "node_min_size" {
  type    = number
  default = 2
}

variable "node_max_size" {
  type    = number
  default = 4
}

variable "db_instance_class" {
  description = "RDS instance class. db.t4g.medium is the smallest class I would put a real workload on; t4g.micro is fine for a demo."
  type        = string
  default     = "db.t4g.medium"
}

variable "db_allocated_storage" {
  type    = number
  default = 50
}

variable "db_multi_az" {
  description = "Multi-AZ RDS. Off by default because it roughly doubles the database bill."
  type        = bool
  default     = false
}

variable "redis_node_type" {
  type    = string
  default = "cache.t4g.micro"
}

variable "admin_cidrs" {
  description = <<-EOT
    CIDRs allowed to reach the ingress load balancer. Defaults to nothing on
    purpose: a Dify console open to 0.0.0.0/0 holds every model API key you have
    configured, and the first-run setup page creates the admin account.
  EOT
  type        = list(string)
  default     = []
}
