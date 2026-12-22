# 📢 Dentcare API

---

## 🚀 Get Started

### ✅ Pré-requisitos

- [Node.js](https://nodejs.org/) 18 ou superior
- [Docker](https://www.docker.com/)
- [Docker Compose](https://docs.docker.com/compose/)
- NestJS CLI (opcional, para desenvolvimento local)

## Arquitetura dos módulos

Os módulos de domínio seguem a estrutura usada por `plans`:

```text
<module>/
  application/useCases/       # casos de uso da aplicação
  domain/                     # comandos e contratos dos repositórios
  infra/db/prisma/            # adaptadores de persistência
  infra/http/controllers/     # controllers e DTOs HTTP
  <module>.providers.ts       # composição das dependências
  <module>.module.ts
```

Os controllers tratam a entrada HTTP; os casos de uso dependem dos contratos
de domínio; os providers ligam esses contratos às implementações Prisma. DTOs
HTTP não devem ser usados como contratos internos de domínio.

## Desenvolvimento local

Os ambientes usam `NODE_ENV` para escolher `.env.development` ou
`.env.production`; não há fallback entre os ficheiros. Crie localmente o ficheiro
correspondente ao ambiente; ficheiros `.env*` são ignorados pelo Git e não devem
ser versionados. `pnpm start:dev` usa `NODE_ENV=development`. O Compose de
deployment usa `NODE_ENV=production`, carrega as variáveis da aplicação de
`.env.production` e aplica as migrações pendentes antes de iniciar a API.

Configure também `JWT_SECRET` e
`JWT_REFRESH_SECRET` com segredos fortes e distintos no ambiente local. Não
inclua esses valores no controlo de versões. Para uploads, configure
`R2_ENDPOINT`, `R2_BUCKET`, `R2_ACCESS_KEY_ID` e `R2_SECRET_ACCESS_KEY`. Os
nomes `CLOUDFLARE_*` antigos continuam aceites como fallback. O bucket R2 deve
permanecer privado; a API serve os ficheiros após validar a autorização.
O endpoint R2 deve apresentar uma cadeia HTTPS confiável pelo Node.js. Se a
validação TLS falhar, corrija o endpoint ou a cadeia de certificados; a API
não aceita certificados autoassinados.

Para usar o assistente odontológico, configure `OPENAI_API_KEY` com uma chave
de API da OpenAI. `OPENAI_MODEL` é opcional e usa `gpt-4o-mini` por padrão.
Defina as variáveis localmente em `.env.development` ou `.env.production`, ou
no ambiente de execução. Não envie nem versione a chave. O endpoint
`POST /assistant/chat` exige autenticação e recebe até 16 mensagens recentes.

Para email, configure `SMTP_USER` e `SMTP_PASSWORD` com as credenciais da caixa
postal. O servidor de saída é `mail.aquatecnica.ao`, na porta 465 com SSL/TLS.
As variáveis antigas `GMAIL_USER` e `GMAIL_APP_PASSWORD` continuam aceites como
fallback. O servidor SMTP deve apresentar uma cadeia de certificados confiável
pelo Node.js; a validação TLS mantém-se activa.

Para activar a gestão de subscrições, configure `CLAMAV_HOST` e `CLAMAV_PORT`
para um serviço ClamAV acessível pela API. O envio de comprovativos falha de
forma segura se o scanner não estiver configurado ou disponível. A seed cria
ou actualiza o proprietário da plataforma com `DENTCARE_PLATFORM_OWNER_EMAIL`
(por omissão, `luiscaputo.dev@gmail.com`) e exige
`DENTCARE_PLATFORM_OWNER_PASSWORD` apenas quando a conta ainda não existe.
Forneça a password como segredo do ambiente de execução; não a grave no código
nem no repositório. A conta não pertence a uma sucursal. O proprietário configura
os dados bancários e o prazo estimado de validação na área administrativa de
subscrições.

```bash
pnpm install
pnpm exec prisma migrate deploy
pnpm db:seed
pnpm start:dev
```

Para aplicar migrações no deployment Compose, use `docker compose up -d
--build`; o entrypoint executa `prisma migrate deploy` antes de iniciar a API.
Para executar o comando Prisma manualmente, confirme primeiro que
`DATABASE_URL` aponta para a base de dados de destino pretendida.

Para testar a ligação real ao R2, execute
`RUN_R2_INTEGRATION_TESTS=true pnpm exec jest src/shared/infra/storage/__tests__/aws-s3.storage.int.spec.ts --runInBand`.
O teste usa uma chave aleatória e tenta remover o objeto no fim.

A API escuta na porta `3000` por padrão (`PORT` pode alterar a porta). No Compose,
essa porta fica interna à rede Docker e é publicada em `127.0.0.1:3002` para o
Caddy. Em desenvolvimento, o Swagger está disponível em `/api/doc`. No frontend,
`VITE_API_URL` define a origem da API e, se omitida, usa `http://localhost:3000`.

## Deployment com Docker Compose

O Compose mantém a API, PostgreSQL, Loki, Alloy e Grafana em containers
separados na mesma rede Docker. Apenas a API e o Grafana publicam portas no host,
ambas vinculadas a `127.0.0.1`; PostgreSQL, Loki e Alloy não têm portas públicas.
Alloy recolhe os logs dos containers do projeto, envia-os ao Loki e o Grafana
consulta o Loki como datasource. O Loki mantém 30 dias de logs. Os dados do
PostgreSQL, Loki e Grafana são persistidos em volumes Docker.

Crie um `.env` na raiz para as variáveis usadas pelo Compose, sem o versionar:

```dotenv
POSTGRES_DB=dentcare
POSTGRES_USER=dentcare
POSTGRES_PASSWORD=<valor hexadecimal gerado com openssl rand -hex 32>
GRAFANA_ADMIN_USER=admin
GRAFANA_ADMIN_PASSWORD=<valor hexadecimal gerado com openssl rand -hex 32>
```

Use uma senha hexadecimal para o PostgreSQL, pois ela também é incorporada à
`DATABASE_URL`. Crie `.env.production` com as variáveis e segredos da aplicação,
incluindo `CORS_ORIGINS` com as origens HTTPS exactas do frontend e os segredos
JWT. Não coloque credenciais no repositório.

Valide e inicie a stack:

```bash
docker compose config
docker compose up -d --build
docker compose ps
docker compose logs -f app
```

O container da API aguarda o PostgreSQL ficar saudável e executa
`prisma migrate deploy` em cada arranque; se a migração falhar, a API não inicia.
A base de dados já existente não é recriada quando os containers são
actualizados. O dashboard do Grafana exige o utilizador e senha configurados
nas variáveis `GRAFANA_ADMIN_USER` e `GRAFANA_ADMIN_PASSWORD`.

No Caddy do servidor, encaminhe os domínios para as portas locais:

```caddyfile
apidentcare.axen.ao {
    reverse_proxy 127.0.0.1:3002
}

logsdentcare.axen.ao {
    reverse_proxy 127.0.0.1:3003
}
```

O login do Grafana protege o domínio de logs; mantenha o acesso anónimo
desactivado. Faça backups regulares do volume `postgres_data` (e do volume
`loki_data` se a retenção dos logs for necessária). Esta stack é de servidor
único e não substitui backups nem uma estratégia de alta disponibilidade.

## Segurança da API

- Em produção, configure `CORS_ORIGINS` com as origens HTTPS exatas do frontend,
  separadas por vírgula. A API rejeita wildcard e não inicia em produção sem
  essa allowlist.
- `TRUST_PROXY_HOPS` é `0` por padrão. Configure-o apenas com a quantidade exata
  de proxies reversos confiáveis; não exponha a API diretamente quando confiar
  em cabeçalhos encaminhados pelo proxy.
- O throttling global limita pedidos por IP; endpoints de autenticação têm
  limites mais restritos. O armazenamento padrão é por processo, portanto
  ambientes com várias réplicas também devem aplicar limites num gateway/WAF ou
  configurar um armazenamento distribuído.
- O Swagger fica desativado fora de desenvolvimento, salvo ativação explícita
  por `SWAGGER_ENABLED`. Fora de desenvolvimento, exige autenticação com
  `USER_DOCS` e `PASS_DOCS` (mínimo de 16 caracteres) e tem limite de tentativas.
- Em produção, os erros de validação não incluem detalhes internos. Use HTTPS
  na terminação pública e não coloque valores de segredos no repositório.

## Fluxos persistentes

Os endpoints protegidos exigem um token bearer obtido pelo fluxo de
autenticação.
O Swagger documenta os DTOs e os restantes endpoints.

- `GET /patients` e `POST /patients` consultam e criam pacientes no âmbito da
  clínica/filial do utilizador autenticado.
- `POST /patients/:id/avatar`, `POST /doctors/:id/avatar` e
  `POST /chat/conversations/:id/messages` recebem multipart com o campo `file`
  ou `files`; os ficheiros clínicos, anexos do chat e avatares são guardados no
  R2. Os downloads exigem autenticação e autorização do recurso.
- `GET /doctors` e `POST /doctors` consultam e criam médicos. A disponibilidade
  de agendamento depende dos dias e horários definidos no perfil do médico.
- `GET /appointments` e `POST /appointments` consultam e criam agendamentos.
  `GET /appointments/availability?doctorId=...&date=YYYY-MM-DD` devolve os
  horários disponíveis para o médico nessa data.
- `PATCH /appointments/:id/cancel`, `PATCH /appointments/:id/reschedule` e
  `PATCH /appointments/:id/complete` alteram agendamentos existentes. Os
  horários têm duração de 30 minutos; conclusão é permitida a administradores
  e médicos.
- `GET /documents` consulta o histórico, `POST /documents/preview` gera uma
  pré-visualização PDF sem persistência e `POST /documents` gera e guarda um
  justificativo de falta ou termo de responsabilidade. A lista de pacientes
  usada pelo formulário só devolve nomes e identificadores da filial activa;
  os PDFs guardados são servidos em `GET /documents/:id/pdf`.
- `GET /finances/summary` agrega receitas, recebimentos, pendências, tendências
  e distribuições; `GET /finances/movements` filtra e pagina movimentos da
  sucursal. O sistema ainda não regista despesas, por isso o resumo assinala
  explicitamente essa informação como indisponível em vez de apresentar um
  saldo líquido estimado.
- `POST /x-ray-analyses` recebe `patientId`, `type`, `region` e `file` em
  `multipart/form-data`, guarda a imagem em armazenamento privado e devolve a
  análise persistida. `GET /x-ray-analyses` lista os registos e
  `GET /x-ray-analyses/:id/file` entrega a imagem apenas a utilizadores clínicos
  autorizados da filial.

O menu Raio-X requer um endpoint multimodal privado compatível com OpenAI e o
armazenamento R2 já usado para exames. Para inferência local sem custo por
pedido, pode usar o [Ollama](https://ollama.com/download) com um modelo de visão
instalado localmente, como `qwen3-vl:8b`. Configure no ambiente da API:

```env
XRAY_AI_BASE_URL=http://localhost:11434/v1
XRAY_AI_MODEL=qwen3-vl:8b
XRAY_AI_PROVIDER=ollama
XRAY_AI_API_KEY=ollama
```

Ollama ignora a chave local; `ollama` é apenas um valor de compatibilidade.
Se a API correr num container e Ollama no host macOS, use
`http://host.docker.internal:11434/v1` como URL. Para outros endpoints,
`XRAY_AI_PROVIDER` pode ser `openai-compatible` (valor padrão), e a chave deve
ser a credencial fornecida pelo administrador do serviço. A aplicação envia a
imagem apenas para o endpoint configurado; sem URL ou modelo, a análise falha
explicitamente. Não guarde chaves reais no controlo de versões. São aceites
imagens JPG/JPEG e PNG até 10 MB; DICOM ainda não é suportado. A inferência
local não tem cobrança por chamada, mas usa os recursos da máquina e a licença
do modelo deve ser verificada para o uso pretendido. O resultado é apoio à
decisão e exige revisão profissional, não é um diagnóstico.

O registo de uma clínica consulta o nome registado do NIF em `GET /validate-nif/:nif`
(10 dígitos), que chama o serviço `dominios.ao` sem verificar o certificado TLS
do fornecedor.

O registo de uma clínica requer que exista pelo menos um plano não removido no
banco.
`pnpm db:seed` configura a moeda Kwanza (`Kz`) e o plano inicial **Essencial**:
**15.000 Kz**, **30 dias**, **1 filial**. Estes são valores iniciais, não uma
integração de cobrança ou aplicação automática de limites de subscrição.
A rotina preserva o primeiro plano não removido, caso já exista, e pode ser
executada novamente sem duplicar o plano ou alterar preços existentes.
Execute-a também após preparar um novo banco; o registo público não cria planos
automaticamente.

O chat persiste mensagens de texto via REST; a interface atual ainda não envia
anexos. O fluxo de criação de médicos ainda precisa de uma etapa de entrega de
credenciais ou redefinição de senha antes de poder ser usado para iniciar sessão.

## Paginação e filtros

As listagens `GET /patients`, `/doctors`, `/appointments`, `/users`, `/stock`,
`/treatment-plans`, `/plans`, `/x-ray-analyses`, `/chat/conversations`,
`/chat/conversations/contacts` e `/chat/conversations/:id/messages` devolvem:

```json
{
  "data": [],
  "meta": {
    "page": 1,
    "pageSize": 10,
    "total": 0,
    "totalPages": 0
  }
}
```

- `page` começa em **1**; `pageSize` aceita **10**, **25** ou **50** (padrão 10).
- `search` pesquisa os campos relevantes de cada recurso, sem distinguir
  maiúsculas de minúsculas. Nomes completos são pesquisados por palavras.
- `dateFrom` e `dateTo` usam `YYYY-MM-DD`, com ambas as datas incluídas.
  Os limites são dias UTC: data da consulta em agendamentos, início em planos
  de tratamento, última atualização nas conversas e criação nos demais recursos.
- Filtros inválidos ou não suportados pelo recurso devolvem **400**.
  Um intervalo de datas invertido também devolve **400**.
- O total é calculado com os mesmos filtros e permissões da consulta.
  Páginas além da última devolvem `data: []` e preservam o total real.
  Quando não há resultados, `totalPages` é 0.

| Recurso                          | Filtros adicionais                                                              |
| -------------------------------- | ------------------------------------------------------------------------------- |
| Pacientes                        | `status=active/inactive`                                                        |
| Médicos                          | `status=active/inactive`, `specialty` (valor exato), `type=FULL_TIME/PART_TIME` |
| Agendamentos                     | `status=pending/confirmed/cancelled/completed`, `doctorId`, `patientId`         |
| Utilizadores                     | `status=active/inactive`, `role`                                                |
| Estoque                          | `category=protection/anesthesia/instruments/materials`                          |
| Planos de tratamento             | `status=planned/in-progress/completed`, `doctorId`, `patientId`                 |
| Análises de Raio-X               | `type=periapical/panoramic/bitewing/cephalometric`                              |
| Conversas                        | `category=staff/patients/post-care`                                             |
| Contactos do chat                | `role`                                                                          |
| Planos de subscrição e mensagens | Pesquisa e datas                                                                |

Exemplo: `GET /patients?page=2&pageSize=25&search=Ana&status=active`.
O histórico do chat é paginado a partir das mensagens mais recentes; as mensagens
de cada página são apresentadas em ordem cronológica.

No frontend, pacientes, médicos, agendamentos, utilizadores, estoque, planos de
tratamento, Raio-X e chat utilizam paginação no banco. Seletores de pacientes e
médicos também permitem pesquisar e percorrer páginas. Histórico clínico de
demonstração, procedimentos do dashboard, notificações e ajuda usam filtros e
paginação **locais**; isso não adiciona persistência a essas demonstrações.

Validação dos auxiliares do frontend, a partir da pasta do frontend, com
Node.js 22.6 ou superior:

```bash
node --experimental-strip-types --test src/lib/pagination.test.mjs
```


