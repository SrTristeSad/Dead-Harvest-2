# Banners of the Eight — Agricultura v4

Esta versão substitui o pacote v3. O curral é **uma construção animada única**, com a cerca frontal e o portão fechado originais. Duas vacas caminham e comem dentro dele; os animais já estão desenhados em cada quadro. Não são unidades, NPCs, nós filhos separados nem entidades de navegação. Não há sprites bovinos soltos neste pacote. A fazenda e os quatro estágios de trigo foram preservados sem alterações.

## Integração no projeto Godot 4 (2D nativo)

1. Copie `sprites/` para a pasta de recursos agrícolas adotada pelo projeto.
2. Para o curral, use exclusivamente `sprites/construcoes/curral_animado.png`. O atlas possui 1920 × 1536 pixels, 10 colunas, 8 linhas, 80 quadros de 192 × 192. Ordem linha a linha, da esquerda para a direita. Loop de 10 segundos a 8 FPS. Use filtro nearest e compressão sem perdas.
3. Configure um Sprite2D com `hframes = 10`, `vframes = 8`, `centered = false`, `offset = Vector2(-96, -184)`; ajuste escala ao footprint existente. Alternativamente, use `integracao_godot/curral_animado.gd` no Sprite2D e atribua a textura. Para integrar no renderizador de construções existente, não use o atlas inteiro como uma única região; selecione a célula atual. Não sobreponha a antiga textura estática ou instancie vacas.
4. O curral inteiro é uma entidade de construção com seu próprio footprint, seleção, HP e regras de economia. A cerca frontal está incorporada a cada quadro, acima das vacas. A animação nunca coloca as vacas fora do curral. A quantidade de vacas desenhadas (duas) é estética, não determina a taxa de produção.
5. Preserve a lógica de proximidade: a fazenda só gera grãos com campo de trigo válido próximo e produtos bovinos com curral válido próximo. A animação não altera os recursos, os tempos de produção ou as colisões.

## Outros arquivos

- `sprites/construcoes/fazenda.png`: 192 × 192, âncora (96,184).
- `sprites/plantacoes/`: quatro estágios de trigo de 64 × 64, também disponíveis em atlas horizontal.
- `matrizes/`: originais da fazenda e do trigo para edição.
- `referencia/curral_animado.gif`: prévia com fundo verde; o atlas real tem transparência.
- `referencia/curral_quadro_00.png`: primeiro quadro do atlas, apenas referência.
- `manifesto.json`: dimensões e metadados.

## Validação e limites

O atlas utiliza a arte original do curral fechado e os quadros bovinos da v2, preservando as duas vacas da v3 em faixas internas diferentes e fases de movimento desencontradas. A faixa mais próxima da frente foi deslocada 10 pixels para trás, para melhorar a visibilidade das vacas; a cerca original foi composta por cima em todos os quadros. As 80 células foram verificadas quanto às dimensões e aos limites internos das vacas. A animação e o script ainda precisam de teste dentro do Godot; a escala final depende do mapa. O pacote não modifica o repositório do jogo. As artes foram geradas por IA e tratadas para o projeto; a licença do Tiny Swords não se aplica automaticamente a elas.
