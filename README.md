# Diagnóstico Técnico de Telemetria

MVP demonstrativo de apoio à manutenção: armazena leituras de equipamentos e sinaliza desvios com um baseline robusto baseado em mediana/MAD e limites de engenharia. A resposta inclui evidências, baseline, unidades e uma recomendação não conclusiva.

## Stack implementada

Ruby 3.3, Sinatra 4, Sequel, PostgreSQL 16, Docker Compose e Minitest. O primeiro corte não inclui LLM nem classificador treinado: implementa um detector determinístico e explicável, para que hipóteses não sejam inventadas por texto generativo.

## Executar

```sh
docker compose up --build
```

- API: `http://localhost:8090`
- PostgreSQL local: porta `5441`
- A API insere telemetria sintética de demonstração na primeira inicialização.

## API

```text
GET  /health
GET  /api/readings?equipment_id=motor-demo-01&metric=temperature&limit=100
POST /api/readings
POST /api/analyze
```

Os dois endpoints `POST` exigem `Authorization: Bearer <ADMIN_TOKEN>`. O Compose define um token demonstrativo; sobrescreva `ADMIN_TOKEN` com valor aleatório antes de qualquer ambiente compartilhado. Corpos de requisição são limitados a 16 KiB.

Exemplo de leitura:

```json
{"equipment_id":"motor-demo-01","metric":"temperature","value":92.0,"unit":"°C","recorded_at":"2026-12-15T12:00:00Z"}
```

Exemplo de análise:

```json
{"equipment_id":"motor-demo-01","metric":"temperature","value":92.0}
```

A análise compara com até 100 leituras anteriores do mesmo equipamento e métrica. Com pelo menos cinco amostras, calcula a mediana, o desvio absoluto mediano (MAD) e uma pontuação de desvio robusta. Limites de demonstração são 85 °C, 10 mm/s e 20 A. Os limites e a escala mínima estão em `anomaly_detector.rb`.

## Segurança e limitações

- O resultado é triagem para revisão humana, não diagnóstico definitivo e não controla máquinas.
- Dados e limites são sintéticos/demonstrativos; valide unidades, faixa de operação, taxa de falso positivo e contexto de cada ativo antes de qualquer uso real.
- O token compartilhado é apenas um controle local inicial; não há contas, autorização individual, rate limit ou retenção/expurgo. Não exponha publicamente e não envie dados sensíveis.
- O endpoint de análise recebe um valor fornecido pelo cliente e usa histórico apenas como contexto; ele não substitui ingestão confiável do sensor.

## Testes

```sh
bundle exec ruby -Itest test/anomaly_detector_test.rb
bundle exec ruby -Itest test/security_test.rb
```

## Próximos passos detalhados

### Curto prazo
1. Versionar limites e parâmetros do detector por tipo de equipamento.
2. Adicionar ingestão por lote e rejeição explícita de duplicidade, timestamp inválido e unidade inconsistente.
3. Criar conjunto de dados sintético rotulado com normal, atípico e indeterminado.
4. Avaliar precisão, recall, falsos positivos e falsos negativos em um relatório offline reprodutível.
5. Substituir o token compartilhado por autenticação individual, rate limiting e política de retenção antes de qualquer exposição pública.

### Médio prazo
1. Integrar leitura MQTT com validação idêntica ao endpoint HTTP.
2. Treinar ou testar um baseline adicional, como Isolation Forest ou modelagem por rolling window.
3. Separar regras físicas hard limit de desvio estatístico e documentar sua calibração.
4. Criar dashboard de séries, evidências e revisão humana das recomendações.
5. Adicionar assistente apenas como explicador de evidências, com ferramentas allowlisted e respostas estruturadas.

### Critérios antes de uso real
- Limites validados por especialistas e contexto operacional de cada ativo.
- Métricas de qualidade conhecidas e confiança calibrada por faixa de dados.
- Auditoria de revisões humanas, origem dos dados e versão do modelo/regra.
- Confirmação explícita de que o sistema não controla equipamentos e não substitui procedimentos certificados.
