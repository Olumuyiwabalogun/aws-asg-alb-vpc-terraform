resource "aws_s3_bucket" "bootstrap_bucket" {
  bucket        = "state-bk-dev-olumuyiwa-82"
  force_destroy = "True"

  # # This safety guard prevents Terraform from ever destroying this resource
  # lifecycle {
  #   prevent_destroy = false
  # }
}

resource "aws_s3_bucket_versioning" "bootstrap_versioning" {
  bucket = aws_s3_bucket.bootstrap_bucket.id
  versioning_configuration {
    status = "Enabled"
  }
}