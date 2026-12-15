# Banners of the Eight — Expansão de produção

Pacote complementar à Agricultura v4. Não substitui a fazenda, o trigo nem o curral. Contém exclusivamente as quatro novas construções, preparadas a partir dos spritesheets Gemini fornecidos pelo autor. Trabalhadores, mecanismos e efeitos fazem parte dos próprios quadros da construção; não são NPCs nem unidades independentes.

## Sprites para importar

| Construção | Atlas PNG | Célula | Grade | Quadros | FPS sugerido |
|---|---|---|---|---:|---:|
| Serraria | `serraria_animado.png` | 192 × 192 | 4 × 2 | 8 | 8 |
| Mina de ferro | `mina_ferro_animado.png` | 192 × 192 | 4 × 2 | 8 | 8 |
| Fundição de ferro | `fundicao_ferro_animado.png` | 192 × 192 | 4 × 2 | 8 | 8 |
| Moinho de vento | `moinho_animado.png` | 192 × 192 | 4 × 3 | 12 | 8 |

Todos os atlas estão em `sprites/construcoes/`, com alpha binário, paleta de até 64 cores por construção, sem dithering. Cada célula tem a mesma âncora inferior (96,184), o mesmo recorte de origem e a mesma escala dentro de sua animação. A ordem é linha a linha, da esquerda para a direita. Os PNGs `_parado` contêm o primeiro quadro, não uma pose ociosa redesenhada: por exemplo, o fogo e a fumaça da fundição permanecem estáticos nesse quadro.

## Integração Godot 4 — 2D nativo

1. Copie `sprites/construcoes/` para a pasta de arte produtiva escolhida no projeto. Importe com compressão sem perdas e filtro nearest; não importe as prévias GIF como texturas do jogo.
2. Use um Sprite2D com o atlas completo, `hframes = 4`, `vframes = 2` (ou 3 para o moinho), `centered = false`, `offset = Vector2(-96, -184)`. Se usar AtlasTexture, selecione uma célula por vez e mantenha a mesma região de 192 × 192 em todos os quadros. Não trate o atlas inteiro como uma única imagem de prédio.
3. O script opcional `integracao_godot/construcao_produtiva_animada.gd` detecta a grade, mantém a âncora e controla o loop. Atribua a textura ao Sprite2D. Chame `set_produzindo(true)` quando a produção real estiver ativa e `set_produzindo(false)` quando parar. A animação não concede recursos e não cria entidades. O script é uma referência de integração, não uma alteração no repositório.
4. No renderizador existente, preserve footprint, colisões, HP, seleção e lógica de construção. Calibre a escala pelo tamanho visual da célula e do footprint; não derive colisão da silhueta, que inclui telhados, ferramentas e trabalhador. Evite recolorir automaticamente toda a textura com a paleta da facção; os trabalhadores azuis estão incorporados às imagens fornecidas.
5. O jogo deve decidir quando a produção está ativa. Serraria: madeira bruta → tábuas. Mina: minério de ferro. Fundição: minério → ferro refinado, com combustível se a regra econômica exigir. Moinho: trigo → farinha. Quantidades, tempos, capacidade, consumo e dependências de proximidade ainda pertencem ao sistema econômico do projeto; não foram implementados neste pacote.

## Tratamento

- Limpeza da transparência e dos resíduos isolados do recorte; preservação dos efeitos de trabalho.
- Separação das células originais de 512 × 512 e recorte comum por construção. Partes estáticas estabilizadas com o primeiro quadro; regiões animadas preservadas.
- Correção do 11º quadro do moinho (índice 10): a origem repetia a orientação diagonal dos últimos dois quadros. O ângulo intermediário foi recuperado de um quadro equivalente, reposicionando a marca vermelha da pá com pixels da própria arte. O movimento continua sendo uma animação discreta de 12 quadros, não uma rotação vetorial contínua.
- Redução para 192 × 192 e paleta compartilhada por construção, para evitar mudanças de cor entre quadros.
- Originais WebP e matrizes tratadas de 512 × 512 por célula em `matrizes/`, para futuras edições. `referencia/` contém as prévias em fundo verde, que não fazem parte dos sprites transparentes.

## Validação e limites

Os 36 quadros foram inspecionados em folhas de contato. Os arquivos PNG, dimensões, alpha, âncoras, correspondência dos quadros estáticos e integridade do ZIP foram verificados. Não foi executado o Godot; o script, a escala final, a posição de desenho e o vínculo com a economia precisam de teste no projeto. Nenhuma mudança foi publicada no GitHub. A licença Tiny Swords não se aplica automaticamente às imagens Gemini fornecidas; confirme as condições de redistribuição antes de publicar os recursos.
