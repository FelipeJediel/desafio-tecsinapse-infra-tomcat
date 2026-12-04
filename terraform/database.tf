resource "aws_db_subnet_group" "postgres" {
  name       = "tecsinapse-homologacao-postgres"
  subnet_ids = [for subnet in aws_subnet.privada : subnet.id]

  tags = {
    Name = "tecsinapse-homologacao-postgres"
  }
}
resource "aws_security_group" "postgres" {
  name        = "tecsinapse-homologacao-postgres"
  description = "Controla o acesso ao PostgreSQL de homologacao"
  vpc_id      = aws_vpc.homologacao.id

  tags = {
    Name = "tecsinapse-homologacao-postgres"
  }
}
resource "aws_db_instance" "postgres" {
  identifier     = "tecsinapse-homologacao-postgres"
  engine         = "postgres"
  engine_version = "16"
  instance_class = "db.t4g.micro"

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_name                     = "tomcat"
  username                    = "dbadmin"
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.postgres.name
  vpc_security_group_ids = [aws_security_group.postgres.id]
  publicly_accessible    = false
  multi_az               = false

  skip_final_snapshot = true
}
resource "aws_vpc_security_group_ingress_rule" "postgres_desde_eks" {
  security_group_id            = aws_security_group.postgres.id
  referenced_security_group_id = aws_eks_cluster.homologacao.vpc_config[0].cluster_security_group_id

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432
  description = "Permite acesso ao PostgreSQL a partir do EKS"
}