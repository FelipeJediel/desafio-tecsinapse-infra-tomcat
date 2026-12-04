variable "aws_region" {
  description = "Região da AWS onde os recursos de homologação serão criados."
  type        = string
}
variable "eks_admin_cidr" {
  description = "Faixa IPv4 autorizada a acessar a API do Kubernetes."
  type        = string
}