# Arquitetura de homologação

Quando alguém fizer uma requisição à API, o tráfego chegará a um
balanceador de carga na AWS. Ele encaminhará a requisição ao Tomcat,
que executará a aplicação Java no cluster Kubernetes do Amazon EKS.

Quando a aplicação precisar consultar ou gravar dados, ela se conectará
ao PostgreSQL no Amazon RDS pela porta 5432. O banco ficará em sub-redes
privadas, acessível pela aplicação dentro da rede do projeto.

O Terraform definirá a rede, o cluster EKS e o banco RDS. Os arquivos
do Kubernetes definirão como executar o Tomcat e expor a aplicação.