# infra/modules/ecr/variables.tf
variable "project" {
  type = string
}

variable "repositories" {
  description = "Repository short names; full name becomes <project>/<name>"
  type        = list(string)
}

variable "image_tag_mutability" {
  type    = string
  default = "MUTABLE"
}

variable "untagged_expire_days" {
  type    = number
  default = 7
}

variable "keep_tagged_count" {
  type    = number
  default = 30
}