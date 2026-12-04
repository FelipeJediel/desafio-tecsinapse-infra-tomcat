# Desafio de Infraestrutura — TecSinapse

Ambiente de homologação para uma API Java em Tomcat, com Kubernetes no Amazon EKS e PostgreSQL no Amazon RDS. O Terraform define a infraestrutura da AWS. Os manifests Kubernetes publicam uma imagem oficial do Tomcat para testar o desenho antes da integração com a API.

## O que foi validado

| Parte do projeto | Resultado |
|---|---|
| Terraform | Formatação e validação aprovadas localmente e no GitHub Actions. |
| Manifests Kubernetes | O Kubeconform validou os dois manifests em modo estrito com o esquema do Kubernetes 1.35.0. |
| Tomcat e Service | Testados em um cluster kind com Kubernetes 1.35.8. O Deployment concluiu o rollout, e outro pod alcançou o Tomcat pelo nome do Service. |
| Monitoramento | O Grafana exibiu uma réplica disponível e uma sonda HTTP bem-sucedida. A coleta foi feita pelo Prometheus no cluster local. |
| AWS | A aplicação da infraestrutura, o provisionamento do balanceador e a conexão de uma API Java com o RDS ficam para validação na conta de homologação. |

## Desenho da solução

O tráfego HTTP entra por um balanceador nas sub-redes públicas e segue para o Service do Tomcat. Os pods executam em nós do EKS nas sub-redes privadas. O PostgreSQL também fica em sub-redes privadas, com acesso na porta `5432` a partir do grupo de segurança associado aos nós do EKS.

A VPC foi distribuída em duas zonas de disponibilidade. Para homologação, escolhi um NAT Gateway, um nó inicial e uma instância RDS Single-AZ. Essa configuração reduz custos, com menor disponibilidade em caso de falha de uma zona.

| Caminho | Conteúdo |
|---|---|
| `docs/arquitetura.md` | Desenho da solução. |
| `docs/uso-de-ia.md` | Relato de uso de IA, decisões e correções verificadas. |
| `terraform/` | Rede, permissões IAM, EKS, grupo de nós e PostgreSQL. |
| `kubernetes/` | Deployment e Service do Tomcat. |
| `monitoramento/` | Configuração do Blackbox Exporter, sonda HTTP e dashboard do Grafana. |
| `.github/workflows/validacao.yml` | Pipeline de validação do Terraform e dos manifests. |

## Como começar

Os comandos abaixo usam PowerShell. Basta ter acesso de leitura ao repositório para clonar o projeto e testar uma cópia própria.

```powershell
git clone https://github.com/FelipeJediel/desafio-tecsinapse-infra-tomcat.git
```

```powershell
cd desafio-tecsinapse-infra-tomcat
```

Execute os próximos comandos a partir dessa pasta. Para testar apenas o Tomcat e o monitoramento local, não são necessárias credenciais da AWS.

## Testar o Tomcat localmente

**Pré-requisitos:** Docker em execução com contêineres Linux, kind e kubectl. No teste, utilizei kind `0.33.0` e Kubernetes `1.35.8`.

Crie o cluster com a mesma imagem usada no teste:

```powershell
kind create cluster --name tecsinapse-local --image "kindest/node:v1.35.8@sha256:07b2536e30b803ed61d1677a79df6115f798ce64c80f9e22f6ed45afd09323c0" --wait 5m
```

Aplique os manifests no namespace `default`:

```powershell
kubectl --context kind-tecsinapse-local -n default apply -f kubernetes/
```

Aguarde o Tomcat ficar pronto:

```powershell
kubectl --context kind-tecsinapse-local -n default rollout status deployment/tomcat --timeout=3m
```

O resultado esperado é `deployment "tomcat" successfully rolled out`.

### Acesso pelo computador

Abra o encaminhamento de porta e mantenha o terminal em execução:

```powershell
kubectl --context kind-tecsinapse-local -n default port-forward service/tomcat 18080:80
```

Em outro PowerShell, faça uma requisição:

```powershell
curl.exe -i http://127.0.0.1:18080/
```

A imagem utilizada é `tomcat:10.1.62-jre21-temurin-noble`. Como não há uma aplicação publicada na raiz, o resultado esperado é `HTTP/1.1 404` com uma página que identifica o **Apache Tomcat/10.1.62**.

### Acesso pela rede interna do Kubernetes

Para verificar o DNS e o encaminhamento do Service a partir de outro pod:

```powershell
kubectl --context kind-tecsinapse-local -n default run teste-http --rm -i --restart=Never --image=busybox:1.36.1 -- wget -S -O /dev/null http://tomcat:80/
```

No teste, o nome `tomcat` foi resolvido e o servidor respondeu `HTTP/1.1 404`. O `wget` encerrou com código `1` por causa desse status HTTP. O cluster deve permanecer ativo para a próxima seção.

## Monitoramento local com Prometheus e Grafana

**Pré-requisitos:** Helm, kubectl e o Tomcat em execução no cluster `kind-tecsinapse-local`.

Cadastre o repositório dos charts:

```powershell
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
```

Instale o conjunto de monitoramento no namespace `monitoramento`:

```powershell
helm upgrade --install monitoramento prometheus-community/kube-prometheus-stack --version 94.4.2 --kube-context kind-tecsinapse-local --namespace monitoramento --create-namespace --wait --timeout 10m
```

Instale o Blackbox Exporter com o módulo HTTP definido no projeto:

```powershell
helm upgrade --install blackbox prometheus-community/prometheus-blackbox-exporter --version 12.0.0 --kube-context kind-tecsinapse-local --namespace monitoramento -f monitoramento/blackbox-values.yaml --wait --timeout 5m
```

Ative a sonda que consulta o Service a cada 30 segundos:

```powershell
kubectl --context kind-tecsinapse-local apply -f monitoramento/tomcat-probe.yaml
```

### Abrir o dashboard

Mantenha este comando em execução e abra `http://localhost:3000`:

```powershell
kubectl --context kind-tecsinapse-local -n monitoramento port-forward service/monitoramento-grafana 3000:80
```

Entre com o usuário `admin`. Para consultar a senha gerada na instalação, use outro PowerShell:

```powershell
[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String((kubectl --context kind-tecsinapse-local -n monitoramento get secret monitoramento-grafana -o jsonpath='{.data.admin-password}')))
```

No Grafana, abra **Dashboards → New → Import** e selecione `monitoramento/grafana/tomcat-homologacao.json`. Se a interface pedir uma fonte de dados, escolha **Prometheus**.

| Painel | Consulta | Resultado observado |
|---|---|---|
| Réplicas disponíveis do Tomcat | `kube_deployment_status_replicas_available{namespace="default", deployment="tomcat"}` | `1`: o Kubernetes informou uma réplica disponível. |
| Sonda HTTP do Tomcat | `probe_success{job="tomcat-http", namespace="monitoramento"}` | `1`: a sonda alcançou o Service e recebeu o `404` esperado da imagem base. |

Após a criação da sonda, a primeira amostra pode levar cerca de um minuto para aparecer. A sonda atual verifica a resposta HTTP do Tomcat. Quando a API Java for publicada, ajuste o alvo e o status esperado para a rota de saúde da aplicação.

### Encerrar o teste local

Somente depois de concluir os testes do Tomcat e do monitoramento, pressione `Ctrl + C` nas janelas de `port-forward`. Para remover o cluster local criado neste procedimento:

```powershell
kind delete cluster --name tecsinapse-local
```

## Integração contínua

O workflow `.github/workflows/validacao.yml` executa em pushes para `main`, pull requests e acionamentos manuais. Ele verifica a formatação do Terraform, inicializa o provedor com o lock file em modo de leitura, executa `terraform validate` e valida os manifests com Kubeconform. Essas etapas dispensam credenciais da AWS.

O projeto utiliza Terraform `1.14.8` e o provedor `hashicorp/aws` `5.100.0`. O arquivo `terraform/.terraform.lock.hcl` inclui os checksums verificados para Windows e Linux.

## Revisar o plano na AWS

**Pré-requisitos:** Terraform, AWS CLI, kubectl e credenciais da conta de homologação. Para gerar o plano, a identidade utilizada precisa conseguir consultar os recursos e serviços referenciados pela configuração.

Confira a conta e a identidade ativas:

```powershell
aws sts get-caller-identity
```

Na primeira configuração, crie a cópia local das variáveis:

```powershell
Copy-Item terraform/terraform.tfvars.example terraform/terraform.tfvars
```

Edite `terraform/terraform.tfvars`:

| Variável | Valor a informar |
|---|---|
| `aws_region` | Região AWS escolhida para a homologação. Verifique a disponibilidade do EKS 1.35 e da combinação PostgreSQL 16 com `db.t4g.micro` nessa região. |
| `eks_admin_cidr` | IP público de saída da equipe com `/32`, ou faixa autorizada da VPN. Ela controla de onde a API pública do Kubernetes poderá ser acessada. |

O endereço presente no exemplo é reservado para documentação. Substitua-o antes de aplicar. O Git ignora o arquivo local `terraform.tfvars`.

Inicialize o Terraform:

```powershell
terraform -chdir=terraform init -lockfile=readonly
```

Revise as alterações propostas:

```powershell
terraform -chdir=terraform plan
```

O plano consulta a AWS. A criação dos recursos acontece na etapa de aplicação.

### Aplicar na conta de homologação

A configuração provisiona a VPC e suas rotas, um NAT Gateway com IPv4 público, o cluster EKS, um grupo gerenciado com uma instância EC2 `t3.medium` inicial e um PostgreSQL privado no RDS. O banco usa `db.t4g.micro`, armazenamento criptografado de 20 GiB e senha administrativa gerenciada pelo RDS no Secrets Manager.

Antes de aplicar, estime os custos para a região e a duração do teste. Considere EKS, EC2 e volume do nó, RDS, Secrets Manager, NAT Gateway, IPv4 público, tráfego e o balanceador que poderá ser criado após a publicação do Service. [Calculadora da AWS](https://calculator.aws/)

Com a conta e a região confirmadas, execute:

```powershell
terraform -chdir=terraform apply
```

O Terraform apresenta o plano e pede confirmação. Revise os recursos antes de digitar `yes`. A configuração usa estado local: preserve `terraform/terraform.tfstate` em local seguro durante todo o teste e use a mesma cópia para a remoção.

### Publicar o Tomcat no EKS

Execute a partir de um endereço permitido em `eks_admin_cidr`. Use a identidade que criou o cluster ou outra que tenha recebido acesso ao Kubernetes.

Informe a mesma região utilizada pelo Terraform:

```powershell
$regiaoEks = Read-Host "Região AWS do cluster"
```

Configure um contexto próprio para o EKS:

```powershell
aws eks update-kubeconfig --region $regiaoEks --name tecsinapse-homologacao --alias tecsinapse-aws
```

Confirme que pelo menos um nó chegou ao estado `Ready`:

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

O endereço na coluna `EXTERNAL-IP` pode levar alguns minutos. Quando aparecer, copie o valor para testar o acesso:

```powershell
$enderecoTomcat = Read-Host "Endereço do balanceador exibido em EXTERNAL-IP"
```

```powershell
curl.exe -i "http://$enderecoTomcat/"
```

Para a imagem entregue, espera-se uma resposta `404` identificada como Apache Tomcat. Se o endereço permanecer em `<pending>`, consulte os eventos do Service:

```powershell
kubectl --context tecsinapse-aws -n default describe service tomcat
```

### Remover os recursos da AWS

Execute esta seção somente para encerrar o ambiente criado no teste. Confira novamente a conta, a região e o contexto `tecsinapse-aws`. O RDS está configurado com `skip_final_snapshot = true`. Se houver dados a preservar, faça e verifique um snapshot manual antes da destruição.

1. Se o Tomcat foi publicado, remova o Service enquanto o cluster ainda está disponível. Isso permite que o Kubernetes solicite a liberação do balanceador.

   ```powershell
   kubectl --context tecsinapse-aws -n default delete service tomcat --ignore-not-found
   ```

2. Remova o Deployment.

   ```powershell
   kubectl --context tecsinapse-aws -n default delete deployment tomcat --ignore-not-found
   ```

3. Na mesma região AWS, confirme no console do EC2, em **Load Balancers**, que o balanceador do Service foi removido. Em seguida, usando o estado local deste ambiente, revise o plano de destruição.

   ```powershell
   terraform -chdir=terraform plan -destroy
   ```

4. Após conferir os recursos listados, inicie a remoção e confirme quando solicitado.

   ```powershell
   terraform -chdir=terraform destroy
   ```

Ao terminar, confira o resultado do Terraform e verifique na conta se ficaram recursos cobrados, especialmente balanceadores, volumes e snapshots mantidos intencionalmente.

## Limites da validação

Os testes locais cobriram o rollout do Tomcat, o acesso pelo Service, a resolução de DNS entre pods, a coleta da sonda HTTP e a visualização no Grafana. O pipeline também executou com sucesso no GitHub Actions.

A infraestrutura AWS foi escrita e validada com Terraform. Permanecem para o teste na conta de homologação o provisionamento efetivo, as permissões IAM em execução, o acesso externo pelo balanceador e a integração da API com o RDS. A imagem entregue contém o servidor Tomcat. Para validar consultas ao PostgreSQL, será necessário publicar a aplicação Java e configurar suas credenciais de banco.