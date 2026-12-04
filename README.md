# Desafio de Infraestrutura — TecSinapse

O objetivo deste projeto é preparar um ambiente de homologação na AWS para uma API Java que roda no Tomcat e utiliza PostgreSQL. A infraestrutura será definida com Terraform, e a aplicação será executada em um cluster Kubernetes no Amazon EKS.

## Validação local do Tomcat

Testei os manifests em um cluster local criado com kind 0.33.0 e Kubernetes 1.35.8.

- Apliquei `kubernetes/deployment.yaml` e `kubernetes/service.yaml`. O Deployment concluiu o rollout e o pod ficou pronto.
- Acessei o Tomcat por `kubectl port-forward`. A resposta HTTP identificou o servidor como Apache Tomcat 10.1.62.
- A partir de outro pod, fiz uma requisição para `http://tomcat:80/`. O nome do Service foi resolvido e o servidor respondeu `HTTP 404`, esperado porque a imagem base não contém uma aplicação publicada em `/`.

O teste verificou a comunicação entre pods pelo Service. O balanceador da AWS e a conexão com o RDS ainda precisam ser verificados no ambiente de homologação.

## Como reproduzir o teste local

Pré-requisitos: Git, Docker com suporte a contêineres Linux, kind e kubectl. O teste local pode ser feito com acesso de leitura ao repositório.

Clone o projeto:

```powershell
git clone https://github.com/FelipeJediel/desafio-tecsinapse-infra-tomcat.git
```

Entre na pasta do projeto:

```powershell
cd desafio-tecsinapse-infra-tomcat
```

Com o Docker em execução, crie o cluster usando a mesma imagem do teste:

```powershell
kind create cluster --name tecsinapse-local --image "kindest/node:v1.35.8@sha256:07b2536e30b803ed61d1677a79df6115f798ce64c80f9e22f6ed45afd09323c0" --wait 5m
```

Aplique os manifests:

```powershell
kubectl --context kind-tecsinapse-local apply -f kubernetes/
```

Aguarde o Tomcat ficar pronto:

```powershell
kubectl --context kind-tecsinapse-local rollout status deployment/tomcat --timeout=3m
```

Abra uma conexão local com o Service e mantenha o terminal aberto:

```powershell
kubectl --context kind-tecsinapse-local port-forward service/tomcat 18080:80
```

Em outro PowerShell, envie uma requisição:

```powershell
curl.exe -i http://127.0.0.1:18080/
```

Com a imagem base deste projeto, o resultado esperado é `HTTP/1.1 404` e uma página identificando o Apache Tomcat. Isso confirma que o servidor respondeu.

Ao encerrar o teste, pressione `Ctrl + C` no terminal do `port-forward`. Para remover o cluster local criado neste procedimento:

```powershell
kind delete cluster --name tecsinapse-local
```

## Monitoramento local do Tomcat

Com o Tomcat em execução no cluster `kind-tecsinapse-local`, execute os comandos abaixo na raiz do repositório. Esta etapa requer Helm e kubectl.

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

Para abrir o Grafana, mantenha este comando em execução e acesse `http://localhost:3000`:

```powershell
kubectl --context kind-tecsinapse-local -n monitoramento port-forward service/monitoramento-grafana 3000:80
```

Entre com o usuário `admin`. Para consultar a senha gerada, use outro PowerShell:

```powershell
[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String((kubectl --context kind-tecsinapse-local -n monitoramento get secret monitoramento-grafana -o jsonpath='{.data.admin-password}')))
```

No Grafana, abra **Dashboards → New → Import** e selecione `monitoramento/grafana/tomcat-homologacao.json`. O dashboard contém dois painéis:

| Painel | Resultado observado no teste local |
|---|---|
| Réplicas disponíveis do Tomcat | `1` réplica disponível no Deployment. |
| Sonda HTTP do Tomcat | `1` indica que o Service retornou o `404` esperado na raiz da imagem base. |

Quando uma API Java for implantada, ajuste a sonda para consultar a rota de saúde da aplicação e validar o código HTTP esperado.