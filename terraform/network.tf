resource "aws_vpc" "homologacao" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "tecsinapse-homologacao"
  }
}
data "aws_availability_zones" "disponiveis" {
  state = "available"
}

resource "aws_subnet" "privada" {
  for_each = {
    a = { zona = 0, cidr = "10.0.10.0/24" }
    b = { zona = 1, cidr = "10.0.20.0/24" }
  }

  vpc_id                  = aws_vpc.homologacao.id
  availability_zone       = data.aws_availability_zones.disponiveis.names[each.value.zona]
  cidr_block              = each.value.cidr
  map_public_ip_on_launch = false

  tags = {
    Name = "tecsinapse-homologacao-privada-${each.key}"
  }
}
resource "aws_subnet" "publica" {
  for_each = {
    a = { zona = 0, cidr = "10.0.1.0/24" }
    b = { zona = 1, cidr = "10.0.2.0/24" }
  }

  vpc_id            = aws_vpc.homologacao.id
  availability_zone = data.aws_availability_zones.disponiveis.names[each.value.zona]
  cidr_block        = each.value.cidr

  tags = {
    Name                     = "tecsinapse-homologacao-publica-${each.key}"
    "kubernetes.io/role/elb" = "1"
  }
}
resource "aws_internet_gateway" "homologacao" {
  vpc_id = aws_vpc.homologacao.id

  tags = {
    Name = "tecsinapse-homologacao-igw"
  }
}

resource "aws_route_table" "publica" {
  vpc_id = aws_vpc.homologacao.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.homologacao.id
  }

  tags = {
    Name = "tecsinapse-homologacao-rotas-publicas"
  }
}

resource "aws_route_table_association" "publica" {
  for_each = aws_subnet.publica

  subnet_id      = each.value.id
  route_table_id = aws_route_table.publica.id
}
resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = "tecsinapse-homologacao-nat-ip"
  }
}

resource "aws_nat_gateway" "homologacao" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.publica["a"].id

  depends_on = [aws_internet_gateway.homologacao]

  tags = {
    Name = "tecsinapse-homologacao-nat"
  }
}

resource "aws_route_table" "privada" {
  vpc_id = aws_vpc.homologacao.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.homologacao.id
  }

  tags = {
    Name = "tecsinapse-homologacao-rotas-privadas"
  }
}

resource "aws_route_table_association" "privada" {
  for_each = aws_subnet.privada

  subnet_id      = each.value.id
  route_table_id = aws_route_table.privada.id
}