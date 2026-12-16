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
- A API não tem autenticação, autorização, rate limit ou retenção/expurgo. Não exponha publicamente e não envie dados sensíveis.
- O endpoint de análise recebe um valor fornecido pelo cliente e usa histórico apenas como contexto; ele não substitui ingestão confiável do sensor.

## Testes

```sh
bundle exec ruby -Itest test/anomaly_detector_test.rb
```
