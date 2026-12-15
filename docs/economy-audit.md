# Auditoria econômica — etapa 88

## Objetivo

Medir a economia nativa de todas as oito facções depois das etapas 85–87. O teste rápido de 90 segundos continua separado. A auditoria prolongada não altera o balanceamento nem força a vitória de uma facção.

## Protocolo

- Dardanor × Mirgath; Pirust × Granmar; Verdant × Ashen; Sahanar × Houndar.
- Dois confrontos por par, trocando os lados (oito partidas).
- Mapa padrão, semente 7421, dificuldade Normal para ambos os controladores.
- Até 420 segundos de simulação por partida, com aceleração de 4×.
- Amostragem de 30 segundos; a partida também termina se ocorrer uma vitória natural.
- Sem concessões de materiais, unidades de teste, destruição artificial do castelo ou alteração das regras. O bônus de ouro original da IA continua ativo.

## Dados

O JSON registra 12 estoques, construções completas e em andamento, trabalhadores por tarefa, ferramentas equipadas, carga, população e vagas reservadas, alimentação, estado das oficinas, reservas naturais observadas em área segura e estatísticas de combate. O resumo contém picos amostrados, primeira observação de cada construção e amostras de pressão populacional e alimentação.

A frequência de alimentação é uma medida amostral, não uma contagem exata de refeições. Uma população acima da capacidade pode ocorrer por destruição de casas ou reforços especiais e é registrada sem considerar automaticamente um erro. Uma vitória antes do horizonte pode impedir a observação de toda a indústria.

## Execução

No GitHub Actions, execute **Economy audit**. Cada trabalho da matriz publica report.json e run.log como artefato. A auditoria é disparada automaticamente quando seu código ou workflow muda e pode ser iniciada manualmente após alterações econômicas.

Localmente, após importar o projeto:

```sh
godot --headless --path . --scene res://scenes/tests/native_2d_economy_audit.tscn -- --audit-a=dardanor --audit-b=mirgath --audit-seed=7421 --audit-output=user://economy-audit.json
```

## Interpretação

Não confundir ausência de construção com falha de compilação. Investigar primeiro falta de materiais, mão de obra, vagas, requisitos, caminhos, ataques e tempo de partida. Comparar os dois lados antes de alterar parâmetros de facção. Não usar oito partidas de uma única semente como comprovação de equilíbrio competitivo.

## Hardening — etapa 89

A revisão do código encontrou duas lacunas independentes dos resultados do torneio: o orçamento de madeira era verificado apenas na decisão estratégica, e a rotina de reparos podia interromper quase toda a produção. A reserva agora é verificada a cada lote da serraria controlada por IA, inclusive com deltas que completariam vários lotes. Reparos nativos usam até um trabalhador em economias com menos de quatro trabalhadores e dois em economias maiores, sem duplicar a equipe no mesmo edifício ou interromper carga e oficinas. Os controladores de ambos os lados da auditoria recebem a mesma política. Os atributos das facções permanecem inalterados até haver resultados observados.

## Retorno ao foco militar — etapa 90

O primeiro ciclo da auditoria (commit f2a085c, oito partidas, 16 economias) terminou no limite de 420 segundos. Nenhuma economia chegou a produzir rações preparadas ou ferramentas; o estoque de pedra permaneceu zero e a madeira apareceu apenas no primeiro lado. O mapa padrão possuía rochas somente na região central. Foram adicionadas reservas físicas finitas e espelhadas perto dos castelos, sem alterar as tropas, as construções iniciais ou os atributos das facções. Os relatórios anteriores são uma linha de base, não validação desta alteração.

A alimentação deixou de ser bônus civil e sustenta as tropas permanentes: uma unidade de alimento a cada 30 segundos por até oito soldados, usando diretamente grãos, carne, pão ou carne preparada. A farinha é ingrediente. Após três ciclos insuficientes, a próxima falta causa perda de até 5% da vida máxima, proporcional à parcela não atendida. A fome cessa com abastecimento suficiente, sem cura automática. Trabalhadores, invocações temporárias e miragens ficam fora da regra. A primeira versão usa estoque global, sem carroças. A IA prioriza uma plantação básica quando falta comida. Valores provisórios para validação; demais mapas ainda precisam de teste de disponibilidade de materiais.
