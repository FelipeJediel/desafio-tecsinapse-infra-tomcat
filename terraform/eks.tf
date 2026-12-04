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

resource "aws_eks_node_group" "tomcat" {
  cluster_name    = aws_eks_cluster.homologacao.name
  node_group_name = "tomcat-homologacao"
  node_role_arn   = aws_iam_role.eks_nodes.arn
  subnet_ids      = [for subnet in aws_subnet.privada : subnet.id]

  version        = aws_eks_cluster.homologacao.version
  ami_type       = "AL2023_x86_64_STANDARD"
  instance_types = ["t3.medium"]
  capacity_type  = "ON_DEMAND"

  scaling_config {
    desired_size = 1
    min_size     = 1
    max_size     = 2
  }

  depends_on = [aws_iam_role_policy_attachment.eks_nodes]
}
resource "aws_eks_pod_identity_association" "vpc_cni" {
  cluster_name    = aws_eks_cluster.homologacao.name
  namespace       = "kube-system"
  service_account = "aws-node"
  role_arn        = aws_iam_role.vpc_cni.arn
}
resource "aws_eks_addon" "pod_identity_agent" {
  cluster_name = aws_eks_cluster.homologacao.name
  addon_name   = "eks-pod-identity-agent"
}