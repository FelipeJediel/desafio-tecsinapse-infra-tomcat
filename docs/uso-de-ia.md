# Uso de IA

Usei a IA para esclarecer o escopo do desafio, revisar configurações e planejar testes. Minha primeira dúvida foi o que eu conseguiria validar localmente. Decidi testar o Tomcat e o monitoramento em um cluster local e documentar o que dependeria da conta AWS de homologação.

## Integridade do provedor no CI

O `terraform validate` passou no Windows, mas falhou no runner Linux do GitHub Actions. Compartilhei o log com a IA e segui a sugestão de executar `terraform providers lock` para `windows_amd64` e `linux_amd64`. Antes do commit, conferi no `git diff` que a única alteração foi uma nova entrada `h1:` para Linux. O provedor AWS permaneceu na versão `5.100.0`. Após o commit `044eadf`, confirmei que o pipeline passou mantendo `-lockfile=readonly` no `terraform init`.

## Critério de saúde do Tomcat

Com orientação da IA, conferi a disponibilidade do Deployment e fiz uma requisição para `http://tomcat:80/` a partir de outro pod. O nome do Service foi resolvido e recebi `404` com a identificação do Apache Tomcat. Como a imagem base não tinha aplicação publicada na raiz, usei esse status como critério da sonda HTTP e confirmei `probe_success = 1` no Prometheus e no Grafana.

Nesse teste, o `404` confirmou que a requisição chegou ao Tomcat pelo Service. Quando a API for publicada, vou direcionar a sonda para a rota de saúde da aplicação e verificar o status HTTP definido para essa rota. O provisionamento na AWS e a conexão da API com o PostgreSQL ficaram pendentes de validação.