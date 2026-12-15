# Banners of the Eight — Expansão do Reino

Complemento dos pacotes Agricultura V4, Produção, Militar e Tropas. Artes geradas na conversa, recortadas e preparadas para Godot 4. Não substitui os sistemas de jogo.

## Conteúdo

- Padaria, açougue, celeiro, armazém, pedreira e forja: 12 quadros de produção cada, 8 FPS sugeridos.
- Portão original do pacote Militar: 8 quadros preservados. Novo portão alternativo: 12 quadros. Abertura/fechamento sem loop.
- 14 peças de muralha de 96 × 96, incluindo junções, cantos e danos. São peças visuais; os encaixes e colisões ainda precisam ser testados.
- 6 moradias em células de 192 × 192, estáticas.
- 7 trabalhadores: lenhador, minerador, pedreiro, ferreiro, agricultor, carregador e construtor. Seis trabalhadores têm 8 poses cada (4 poses iniciais e 4 de trabalho/transporte); o construtor tem 2 poses. Não são ciclos completos de caminhada. Use as animações Pawn originais para deslocamento e estas poses como complemento visual.
- PNG RGBA transparente, atlas em células de 192 × 192 (salvo muralhas), 15 recursos SpriteFrames, manifesto JSON, matrizes-fonte usadas e prévias.

## Instalação visual

1. Copie a pasta descompactada para `res://assets/expansao_reino/`, mantendo os subdiretórios `sprites` e `integracao_godot`. `matrizes` e `referencia` são opcionais no projeto.
2. Atribua o recurso `.tres` correspondente a um AnimatedSprite2D e configure `texture_filter` como Nearest. Para construções, com centered=true, offset=(0,-88) posiciona a âncora visual inferior (96,184) na origem. Para trabalhadores, a âncora indicada é (96,136), portanto offset=(0,-40). Ajuste escala e ponto de ancoragem conforme o motor atual.
3. Use `idle` e `work` nas construções produtivas. Não crie outro trabalhador sobre elas: o personagem já está incorporado na arte. O quadro ocioso é apenas a primeira pose estática, não uma versão nova com forno apagado.
4. Portões têm `closed`, `opening`, `open` e `closing`. A colisão e a navegação devem seguir o estado real do portão, não a reprodução visual por si só.
5. O manifesto registra os nomes, dimensões, estados e atlas. O portão existente é mantido como principal, o novo é opção visual. Não troque automaticamente o portão já integrado.

## Economia (orientação, não implementação)

Padaria: farinha -> pão; açougue: recurso animal -> carne preparada; celeiro: armazenamento de grãos; armazém: estoque; pedreira: pedra; forja: ferro refinado -> ferramentas/equipamentos. Preserve as regras econômicas decididas no projeto. Moradias podem ampliar a capacidade populacional se esse sistema existir.

## Limitações

As matrizes geradas podem apresentar pequenas diferenças de desenho entre quadros, apesar da limpeza de transparência e alinhamento por translação. As peças estáticas e os trabalhadores foram extraídos de pranchas menores; não foram inventadas animações ausentes. Os personagens seguem a referência Tiny Swords, mas não são sprites oficiais ou necessariamente idênticos pixel a pixel. O pacote não foi executado dentro do Godot; valide escala, animação, encaixes, colisões, cores das facções e integração com os sistemas de produção e navegação antes da publicação.
