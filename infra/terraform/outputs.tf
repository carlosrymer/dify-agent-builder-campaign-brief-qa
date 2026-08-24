output "cluster_name" {
  value = aws_eks_cluster.this.name
}

output "kubeconfig_command" {
  description = "Run this, then install the chart."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${aws_eks_cluster.this.name}"
}

output "postgres_host" {
  value = aws_db_instance.this.address
}

output "redis_host" {
  value = aws_elasticache_replication_group.this.primary_endpoint_address
}

output "storage_bucket" {
  value = aws_s3_bucket.storage.bucket
}

output "irsa_role_arn" {
  description = "Annotate the chart's ServiceAccount with this."
  value       = aws_iam_role.irsa.arn
}

output "db_password_secret" {
  value = aws_secretsmanager_secret.db.name
}

output "redis_auth_secret" {
  value = aws_secretsmanager_secret.redis.name
}

output "helm_values_hint" {
  description = "The values that wire the chart to this stack."
  value       = <<-EOT
    postgresql.enabled=false
    externalPostgres.host=${aws_db_instance.this.address}
    externalPostgres.username=difyadmin
    redis.enabled=false
    externalRedis.host=${aws_elasticache_replication_group.this.primary_endpoint_address}
    storage.type=s3
    storage.s3.bucket=${aws_s3_bucket.storage.bucket}
    storage.s3.region=${var.region}
    serviceAccount.annotations."eks\\.amazonaws\\.com/role-arn"=${aws_iam_role.irsa.arn}
  EOT
}
