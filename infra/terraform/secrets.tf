# Placeholders only: Terraform creates the secrets, values are written by
# ops/secrets-init.sh (generated, policy-checked) and never pass through Terraform or git.
resource "aws_secretsmanager_secret" "this" {
  for_each = toset(var.secret_names)

  name        = "${var.prefix}/${each.value}"
  description = "${var.prefix} ${each.value} (value set outside Terraform)"
  # 0 = delete immediately, so destroy + apply can recreate the same names
  recovery_window_in_days = 0
}
