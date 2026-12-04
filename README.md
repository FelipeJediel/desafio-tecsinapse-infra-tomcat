# Desafio de Infraestrutura — TecSinapse

Ambiente de homologação para uma API Java em Tomcat, com Kubernetes no Amazon EKS e PostgreSQL no Amazon RDS. O Terraform define a infraestrutura na AWS. Para testar a publicação e o monitoramento, os manifests Kubernetes usam uma imagem oficial do Tomcat.

### Cronograma do desafio

| Etapa | Data | Horário de Brasília (UTC−03:00) |
| :--- | :---: | :---: |
| **Início do desafio** (registrado no Git) | 04/12/2026 | **00:41:18** |
| **Conclusão da implementação e da revisão principal** | 04/12/2026 | **03:45:00** |
| **Complemento da documentação** — finalização do diagrama de arquitetura | 04/12/2026 | **09:31 às 09:41:01** |

| **TEMPO TOTAL ESTIMADO** |
|:---|
| Cerca de **3h14min**, incluindo aproximadamente **10 minutos** dedicados ao diagrama. |

## Guia para a equipe

| Objetivo | Onde começar |
|---|---|
| Entender as decisões | [Desenho da solução](docs/arquitetura.md) e [relato de uso de IA](docs/uso-de-ia.md). |
| Conferir as evidências | [O que foi validado](#o-que-foi-validado) e [execuções do GitHub Actions](https://github.com/FelipeJediel/desafio-tecsinapse-infra-tomcat/actions). |
| Reproduzir o teste sem uma conta AWS | [Clonar o projeto](#como-começar), [executar o Tomcat](#testar-o-tomcat-localmente) e [abrir o monitoramento](#monitoramento-local-com-prometheus-e-grafana). |
| Avaliar a infraestrutura na AWS | [Clonar o projeto](#como-começar), [revisar o plano](#revisar-o-plano-na-aws), [conferir custos e aplicar](#aplicar-na-conta-de-homologação), [publicar no EKS](#publicar-o-tomcat-no-eks) e [remover os recursos](#remover-os-recursos-da-aws). |

Os roteiros local e AWS são independentes. A equipe pode clonar o repositório e seguir qualquer um deles com acesso de leitura ao GitHub.

## O que foi validado

| Componente | Resultado |
|---|---|
| Terraform | Formatação e validação aprovadas no Windows e no GitHub Actions. |
| Manifests Kubernetes | O Kubeconform validou os dois manifests com o esquema do Kubernetes `1.35.0` em modo estrito. Resultado: dois recursos válidos, zero erros e zero recursos ignorados. |
| Tomcat e Service | O Deployment concluiu o rollout em um cluster kind com Kubernetes `1.35.8`. Outro pod resolveu o nome do Service e recebeu uma resposta HTTP do Tomcat. |
| Monitoramento | O Grafana exibiu uma réplica disponível e uma sonda HTTP bem-sucedida. As duas métricas foram consultadas no Prometheus. |
| AWS | A configuração foi validada localmente. O provisionamento do EKS e do RDS, o balanceador externo e a integração da API com o banco ficam para o ambiente de homologação. |

## Desenho da solução

Um Service do tipo `LoadBalancer` publica o Tomcat na porta `80` e encaminha as requisições para a porta `8080` do contêiner. Na AWS, o desenho prevê um balanceador em sub-redes públicas e nós do EKS em sub-redes privadas.

O PostgreSQL também fica em sub-redes privadas. O grupo de segurança do RDS permite conexões na porta `5432` a partir do grupo de segurança associado aos nós do EKS. A linha tracejada no diagrama representa a conexão prevista para quando a API Java for publicada.

A VPC usa duas zonas de disponibilidade. Para reduzir o custo da homologação, escolhi um único NAT Gateway, um nó inicial no EKS e uma instância RDS Single-AZ. Com essa configuração, uma falha na zona do NAT pode interromper a saída para a internet, e o banco fica sem uma instância de espera em outra zona.

![Arquitetura de homologação na AWS com balanceador público, Tomcat no EKS e PostgreSQL no RDS](docs/desafio-tomcat.svg)

| Caminho | Conteúdo |
|---|---|
| [docs/arquitetura.md](docs/arquitetura.md) | Desenho da solução. |
| [docs/uso-de-ia.md](docs/uso-de-ia.md) | Orientações recebidas, decisões e verificações realizadas. |
| [terraform/](terraform/) | VPC, permissões IAM, EKS, grupo de nós e PostgreSQL. |
| [kubernetes/](kubernetes/) | Deployment e Service do Tomcat. |
| [monitoramento/](monitoramento/) | Configuração do Blackbox Exporter, sonda HTTP e dashboard do Grafana. |
| [.github/workflows/validacao.yml](.github/workflows/validacao.yml) | Pipeline de validação. |

## Como começar

Os comandos deste guia usam PowerShell. Clone o repositório:

```powershell
git clone https://github.com/FelipeJediel/desafio-tecsinapse-infra-tomcat.git
```

Entre na pasta do projeto:

```powershell
cd desafio-tecsinapse-infra-tomcat
```

Execute os comandos seguintes a partir dessa pasta. Para avaliar apenas a infraestrutura AWS, vá diretamente para [Revisar o plano na AWS](#revisar-o-plano-na-aws).

## Testar o Tomcat localmente

**Pré-requisitos:** Docker em execução com contêineres Linux, kind e kubectl. O teste foi realizado com kind `0.33.0` e Kubernetes `1.35.8`.

Crie o cluster usando a mesma imagem do teste:

```powershell
kind create cluster --name tecsinapse-local --image "kindest/node:v1.35.8@sha256:07b2536e30b803ed61d1677a79df6115f798ce64c80f9e22f6ed45afd09323c0" --wait 5m
```

Aplique os manifests:

```powershell
kubectl --context kind-tecsinapse-local -n default apply -f kubernetes/
```

Aguarde o Deployment ficar pronto:

```powershell
kubectl --context kind-tecsinapse-local -n default rollout status deployment/tomcat --timeout=3m
```

Resultado esperado: `deployment "tomcat" successfully rolled out`.

### Acesso pelo computador

Abra o encaminhamento de porta e mantenha o terminal em execução:

```powershell
kubectl --context kind-tecsinapse-local -n default port-forward service/tomcat 18080:80
```

Em outro PowerShell, envie uma requisição:

```powershell
curl.exe -i http://127.0.0.1:18080/
```

A imagem `tomcat:10.1.62-jre21-temurin-noble` não contém uma aplicação publicada na raiz. Por isso, o resultado esperado é `HTTP/1.1 404` com uma página que identifica o **Apache Tomcat/10.1.62**.

### Acesso pela rede interna do Kubernetes

Para verificar se outro pod consegue resolver o nome `tomcat` e acessar o Service na porta `80`, execute:

```powershell
kubectl --context kind-tecsinapse-local -n default run teste-http --rm -i --restart=Never --image=busybox:1.36.1 -- wget -S -O /dev/null http://tomcat:80/
```

No teste, o `wget` mostrou a resolução do nome, recebeu `HTTP/1.1 404` e encerrou com código `1` por causa desse status HTTP. A resposta confirmou que a requisição chegou ao Tomcat. Mantenha o cluster ativo para testar o monitoramento.

## Monitoramento local com Prometheus e Grafana

**Pré-requisitos:** Helm, kubectl e o Tomcat em execução no cluster `kind-tecsinapse-local`.

Cadastre o repositório dos charts:

```powershell
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
```

Instale Prometheus e Grafana:

```powershell
helm upgrade --install monitoramento prometheus-community/kube-prometheus-stack --version 94.4.2 --kube-context kind-tecsinapse-local --namespace monitoramento --create-namespace --wait --timeout 10m
```

Instale o Blackbox Exporter com a configuração do projeto:

```powershell
helm upgrade --install blackbox prometheus-community/prometheus-blackbox-exporter --version 12.0.0 --kube-context kind-tecsinapse-local --namespace monitoramento -f monitoramento/blackbox-values.yaml --wait --timeout 5m
```

Ative a sonda que consulta o Service do Tomcat a cada 30 segundos:

```powershell
kubectl --context kind-tecsinapse-local apply -f monitoramento/tomcat-probe.yaml
```

### Abrir o dashboard

Encaminhe a porta do Grafana e mantenha o terminal aberto:

```powershell
kubectl --context kind-tecsinapse-local -n monitoramento port-forward service/monitoramento-grafana 3000:80
```

Abra `http://localhost:3000` e entre com o usuário `admin`. Para consultar a senha gerada na instalação, execute em outro PowerShell:

```powershell
[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String((kubectl --context kind-tecsinapse-local -n monitoramento get secret monitoramento-grafana -o jsonpath='{.data.admin-password}')))
```

No Grafana, abra **Dashboards → New → Import** e selecione `monitoramento/grafana/tomcat-homologacao.json`. Se for solicitada uma fonte de dados, escolha **Prometheus**.

| Painel | Consulta | Resultado observado |
|---|---|---|
| Réplicas disponíveis do Tomcat | `kube_deployment_status_replicas_available{namespace="default", deployment="tomcat"}` | `1`: o Kubernetes informou uma réplica disponível. |
| Sonda HTTP do Tomcat | `probe_success{job="tomcat-http", namespace="monitoramento"}` | `1`: a sonda alcançou o Service e recebeu o `404` esperado na raiz. |

Se a consulta da sonda estiver vazia logo após a instalação, aguarde a primeira coleta e atualize o painel. Quando a API Java for publicada, ajuste a sonda para consultar a rota de saúde da aplicação e validar o código HTTP esperado para essa rota.

### Encerrar o teste local

Após concluir os testes, pressione `Ctrl + C` nos terminais com `port-forward`. Para remover o cluster local e os componentes instalados nele:

```powershell
kind delete cluster --name tecsinapse-local
```

## Integração contínua

O GitHub Actions executa o workflow em pushes para `main`, em pull requests e por acionamento manual. As etapas conferem a formatação do Terraform, inicializam o provedor com o arquivo de lock em modo de leitura, executam `terraform validate` e validam os manifests do Tomcat com Kubeconform. O pipeline pode rodar sem credenciais da AWS.

A versão do Terraform usada no teste e no pipeline é `1.14.8`. O provedor `hashicorp/aws` está fixado pelo arquivo `terraform/.terraform.lock.hcl` na versão `5.100.0`, com checksums verificados para Windows e Linux.

## Revisar o plano na AWS

**Pré-requisitos:** Terraform, AWS CLI e credenciais da conta de homologação. Para a publicação no EKS, também será necessário o kubectl. A identidade usada no plano precisa ter acesso de consulta aos serviços referenciados pela configuração.

Confira a conta e a identidade ativas:

```powershell
aws sts get-caller-identity
```

Na primeira configuração, copie o exemplo de variáveis:

```powershell
Copy-Item terraform/terraform.tfvars.example terraform/terraform.tfvars
```

Abra `terraform/terraform.tfvars` e ajuste os valores:

| Variável | O que informar |
|---|---|
| `aws_region` | Região escolhida para a homologação. Confira a disponibilidade do EKS `1.35` e da combinação PostgreSQL `16` com `db.t4g.micro` na região. |
| `eks_admin_cidr` | IP público de saída da equipe com `/32`, ou faixa autorizada da VPN. Esse valor controla de onde a equipe poderá acessar o endpoint público da API do Kubernetes. |

O IP do exemplo é reservado para documentação. Substitua-o pelo endereço correto da equipe. O arquivo local `terraform.tfvars` é ignorado pelo Git.

Inicialize o Terraform usando o arquivo de lock do projeto:

```powershell
terraform -chdir=terraform init -lockfile=readonly
```

Gere o plano:

```powershell
terraform -chdir=terraform plan
```

O plano consulta a conta AWS e apresenta os recursos propostos. A equipe pode encerrar a avaliação nessa etapa ou seguir para a aplicação.

### Aplicar na conta de homologação

A aplicação provisiona a VPC, sub-redes e rotas, um NAT Gateway com IPv4 público, o cluster EKS e um grupo gerenciado com uma instância EC2 `t3.medium` inicial. O PostgreSQL usa RDS `db.t4g.micro`, 20 GiB de armazenamento criptografado e senha administrativa gerenciada pelo RDS no Secrets Manager.

**Custos:** estime o período de uso na região escolhida. Considere EKS, instância EC2 e volume do nó, RDS, Secrets Manager, NAT Gateway, IPv4 público, tráfego e o balanceador que poderá ser criado pelo Service. [Calculadora da AWS](https://calculator.aws/)

Com a conta e a região confirmadas, execute:

```powershell
terraform -chdir=terraform apply
```

Esse comando gera um novo plano e solicita confirmação. Revise o que será criado antes de digitar `yes`. A configuração utiliza estado local. Preserve `terraform/terraform.tfstate` em local seguro e use a mesma cópia de trabalho para remover os recursos ao final.

### Publicar o Tomcat no EKS

Use um computador que acesse a AWS a partir da faixa configurada em `eks_admin_cidr`. A identidade deve ter acesso ao Kubernetes do cluster.

Informe a mesma região configurada no Terraform:

```powershell
$regiaoEks = Read-Host "Região AWS do cluster"
```

Configure um contexto próprio para a homologação:

```powershell
aws eks update-kubeconfig --region $regiaoEks --name tecsinapse-homologacao --alias tecsinapse-aws
```

Confira se pelo menos um nó aparece como `Ready`:

```powershell
kubectl --context tecsinapse-aws get nodes
```

Publique o Deployment e o Service:

```powershell
kubectl --context tecsinapse-aws -n default apply -f kubernetes/
```

Aguarde o rollout:

```powershell
kubectl --context tecsinapse-aws -n default rollout status deployment/tomcat --timeout=5m
```

Consulte o endereço do balanceador:

```powershell
kubectl --context tecsinapse-aws -n default get service tomcat
```

O endereço pode levar alguns minutos para aparecer na coluna `EXTERNAL-IP`. Quando estiver disponível, copie o valor exibido:

```powershell
$enderecoTomcat = Read-Host "Endereço do balanceador exibido em EXTERNAL-IP"
```

Teste o acesso:

```powershell
curl.exe -i "http://$enderecoTomcat/"
```

Para a imagem entregue, o resultado esperado é uma resposta `404` identificada como Apache Tomcat. Se o endereço permanecer em `<pending>`, consulte a seção `Events` do Service:

```powershell
kubectl --context tecsinapse-aws -n default describe service tomcat
```

### Remover os recursos da AWS

Execute esta etapa ao encerrar o ambiente. Confira a conta, a região e o contexto `tecsinapse-aws`. O RDS foi configurado com `skip_final_snapshot = true`. Se houver dados a preservar, crie um snapshot manual e confirme sua disponibilidade antes da remoção.

**1. Remova o Service enquanto o cluster está ativo.** Isso permite que o Kubernetes solicite a liberação do balanceador associado.

```powershell
kubectl --context tecsinapse-aws -n default delete service tomcat --ignore-not-found
```

**2. Remova o Deployment.**

```powershell
kubectl --context tecsinapse-aws -n default delete deployment tomcat --ignore-not-found
```

**3. Confirme a liberação do balanceador.** Na mesma região AWS, consulte **EC2 → Load Balancers**. Depois que o balanceador do Service for removido, revise o plano de destruição usando o estado deste ambiente:

```powershell
terraform -chdir=terraform plan -destroy
```

**4. Remova a infraestrutura.** Confira os recursos listados e confirme quando solicitado:

```powershell
terraform -chdir=terraform destroy
```

Ao terminar, verifique o resultado do Terraform e confira na conta se restaram recursos cobrados, como balanceadores, volumes ou snapshots mantidos intencionalmente.

## Limites da validação

O teste local cobriu o rollout do Tomcat, o DNS entre pods, o encaminhamento pelo Service, a resposta HTTP e a visualização das métricas no Grafana. O pipeline também executou com sucesso no GitHub Actions.

A configuração AWS passou pelo `terraform validate`. O provisionamento na conta de homologação permitirá verificar as permissões IAM em execução, o balanceador externo e o RDS. Para testar a integração com o PostgreSQL, será necessário publicar a API Java e configurar suas credenciais de banco.