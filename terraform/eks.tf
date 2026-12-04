resource "aws_eks_cluster" "homologacao" {
  name     = "tecsinapse-homologacao"
  version  = "1.35"
  role_arn = aws_iam_role.eks_cluster.arn

  vpc_config {
    subnet_ids              = [for subnet in aws_subnet.privada : subnet.id]
    endpoint_private_access = true
    endpoint_public_access  = true
    public_access_cidrs     = [var.eks_admin_cidr]
  }

  depends_on = [aws_iam_role_policy_attachment.eks_cluster]
}