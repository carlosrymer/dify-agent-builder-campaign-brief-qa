# S3 replaces the shared ReadWriteOnce PVC the local values file uses. Once
# storage.type=s3, the api and worker pods no longer have to share a node, which
# is the constraint that forces podAffinity in the chart.
resource "aws_s3_bucket" "storage" {
  bucket = "${var.name_prefix}-storage-${data.aws_caller_identity.current.account_id}"
  tags   = { Name = "${var.name_prefix}-storage" }
}

resource "aws_s3_bucket_public_access_block" "storage" {
  bucket                  = aws_s3_bucket.storage.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "storage" {
  bucket = aws_s3_bucket.storage.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "storage" {
  bucket = aws_s3_bucket.storage.id
  versioning_configuration {
    status = "Enabled"
  }
}

# ---------------------------------------------------------------- IRSA
locals {
  oidc_host = replace(aws_iam_openid_connect_provider.oidc.url, "https://", "")
}

data "aws_iam_policy_document" "irsa_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.oidc.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      # Must match the ServiceAccount the chart creates: <release>-dify in the
      # release namespace.
      values = ["system:serviceaccount:dify:dify-dify"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "storage" {
  statement {
    effect    = "Allow"
    actions   = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = [aws_s3_bucket.storage.arn]
  }
  statement {
    effect    = "Allow"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.storage.arn}/*"]
  }
}

resource "aws_iam_role" "irsa" {
  name               = "${var.name_prefix}-app"
  assume_role_policy = data.aws_iam_policy_document.irsa_assume.json
}

resource "aws_iam_role_policy" "irsa_storage" {
  name   = "${var.name_prefix}-storage"
  role   = aws_iam_role.irsa.id
  policy = data.aws_iam_policy_document.storage.json
}
