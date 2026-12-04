# Desafio de Infraestrutura — TecSinapse

O objetivo deste projeto é preparar um ambiente de homologação na AWS para uma API Java que roda no Tomcat e utiliza PostgreSQL. A infraestrutura será definida com Terraform, e a aplicação será executada em um cluster Kubernetes no Amazon EKS.

## Validação local do Tomcat

Testei os manifests em um cluster local criado com kind 0.33.0 e Kubernetes 1.35.8.

- Apliquei `kubernetes/deployment.yaml` e `kubernetes/service.yaml`. O Deployment concluiu o rollout e o pod ficou pronto.
- Acessei o Tomcat por `kubectl port-forward`. A resposta HTTP identificou o servidor como Apache Tomcat 10.1.62.
- A partir de outro pod, fiz uma requisição para `http://tomcat:80/`. O nome do Service foi resolvido e o servidor respondeu `HTTP 404`, esperado porque a imagem base não contém uma aplicação publicada em `/`.

O teste verificou a comunicação entre pods pelo Service. O balanceador da AWS e a conexão com o RDS ainda precisam ser verificados no ambiente de homologação.