# infra/modules/frontend-cdn/variables.tf
variable "project" {
  type = string
}

variable "environment" {
  type = string
}

variable "bucket_name" {
  type = string
}

variable "force_destroy" {
  description = "Allow terraform destroy to empty the bucket (staging only)"
  type        = bool
  default     = false
}

variable "price_class" {
  type    = string
  default = "PriceClass_200" # includes Asia (India)
}