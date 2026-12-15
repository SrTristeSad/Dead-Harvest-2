# Banners of the Eight — Expansão militar

Pacote complementar aos conjuntos Agricultura V4 e Produção. Contém quatro spritesheets tratados a partir das imagens Gemini enviadas pelo autor, sem substituir os personagens desenhados nas matrizes.

## Arquivos para o jogo

Copie `sprites/construcoes/` para a pasta de recursos do projeto. Os PNGs têm transparência RGBA, células de 192 × 192, quatro colunas, paleta de 64 cores por construção e âncora visual (96, 184), como no pacote de produção. Use filtro Nearest. As matrizes originais e tratadas de 512 × 512 por célula são preservadas para edição, não precisam ser importadas para o jogo.

| Construção | Atlas | Quadros | Estados (índices iniciando em zero) |
| --- | --- | --- | --- |
| Quartel | 768 × 576 | 12 | Treino 0–11, parado 0 |
| Torre | 768 × 576 | 12 | Vigilância 0–3, ataque 4–11 |
| Portão | 768 × 384 | 8 | Fechado 0, abrir 0–7, fechar 7–0, aberto 7 |
| Oficina militar | 768 × 576 | 12 | Produção 0–11, parado 0 |

O arquivo `manifesto.json` documenta os caminhos e intervalos. Os GIFs são prévias com fundo verde, não recursos para o jogo.

## Integração recomendada

- Quartel: os dois soldados são parte da construção, não unidades selecionáveis. Reproduza o treino apenas quando houver recrutamento ou treinamento ativo.
- Torre: repita a vigilância a 5 FPS; reproduza o ataque uma vez a 8 FPS quando o sistema de combate autorizar. A animação desenhada aponta para a esquerda. A direção do alvo, o projétil e o dano são responsabilidade do jogo; não use o GIF como fonte de lógica.
- Portão: avance a animação para abrir e inverta para fechar. Não faça loop no jogo. O motor deve manter colisão e navegação coerentes com o estado real do portão; o sprite não cria passagem física por conta própria. O piso frontal termina na borda da matriz original. Ajuste a posição da colisão à base das paredes, não ao fim do piso decorativo.
- Oficina: anime o ferreiro, as brasas e as faíscas quando a fabricação estiver ativa. Não gere outro ferreiro sobre o sprite.
- O script `integracao_godot/construcao_militar_animada.gd` é um adaptador visual opcional, não substitui a implementação de `building_2d.gd`. Atribua o atlas, selecione o tipo e chame os métodos de acordo com o estado do jogo.

## Limitações e validação

Os 44 quadros foram recortados, limpos, estabilizados nas regiões fixas e inspecionados visualmente em folhas de contato. A sequência original de cada construção foi mantida. Os personagens desenhados pelo Gemini são semelhantes aos originais, mas não são comprovadamente os mesmos pixels do Tiny Swords. Não foi feita substituição dos personagens nem recoloração das demais facções. Os estados parados são quadros estáticos, não artes ociosas redesenhadas. As dimensões visuais, colisões, conexão com muralhas, direção da torre e o adaptador precisam ser testados no Godot; o motor não está instalado no ambiente de tratamento.
