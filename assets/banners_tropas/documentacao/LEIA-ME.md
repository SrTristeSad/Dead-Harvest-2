# Banners of the Eight — Tropas

Complemento independente do pacote Militar (construções). Contém as 15 imagens WEBP fornecidas pelo autor, tratadas em 98 quadros originais, distribuídos em cinco unidades. Os desenhos não foram redesenhados. As matrizes de origem estão em `originais/`.

## Animações

| Unidade | Identificador visual | Quadros originais | Animações |
| --- | --- | ---: | --- |
| Guerreiro com machado | `axe_warrior` | 22 | walk 6, attack 8, death 8 |
| Templário de elite | `elite_templar` | 20 | walk 6, attack 8, block 6 |
| Monge | `monk` | 16 | walk 6, heal 6, hurt 4 |
| Lanceiro | `spearman` | 20 | idle 6, walk 6, attack 8 |
| Cavaleiro montado | `mounted_lancer` | 20 | walk 6, run 6, attack 8 |

Quatro unidades sem idle original receberam um PNG estático extraído do primeiro quadro de caminhada. O monge também tem o nome `attack` como alias visual de `heal`, para compatibilidade opcional com a máquina de estados atual. Isso não cria um ataque ou uma mecânica de cura. Não foram inventados quadros de morte, dano, bloqueio ou direções ausentes. Todas as artes apontam para a direita; o motor pode espelhar horizontalmente para a esquerda.

## Importação no Godot 4

Copie a pasta `assets/banners_tropas/` para `res://assets/banners_tropas/`. Cada unidade possui PNGs RGBA em tiras horizontais e um recurso `sprite_frames.tres` com animações, FPS, regiões de atlas e configuração de loop. Não é necessário importar as matrizes originais ou os GIFs de referência.

- Célula: 192 × 192 pixels, sem separação ou margem externa.
- Âncora comum: (96, 136), equivalente a `AnimatedSprite2D.offset = Vector2(0, -40)` com `centered = true`.
- Filtro: Nearest, sem mipmaps; preserve os PNGs sem perdas.
- Escala: os personagens a pé têm aproximadamente 77–86 pixels de altura visual; a montaria, aproximadamente 109 pixels. Use inicialmente a escala de pixel das unidades a pé (0.022 × `Coords.PIXELS_PER_UNIT` no código atual) para todos os novos sprites, inclusive a montaria, pois ela já é maior na arte. Ajuste após comparação em jogo. Não aplique automaticamente a escala do placeholder de montaria (0.039) sobre esta arte.
- Os PNGs têm apenas a variante azul. O shader `faction_palette_2d.gd` atual escolhe a máscara vermelha para team != 1; para estes novos PNGs, use uma instância/material separado com `red_source = false` para ambos os times, sem modificar o material compartilhado das artes antigas. Valide as cores e a distinção de times no jogo.

Exemplo visual (não substitui a lógica de `unit_2d.gd`):

```gdscript
var sprite := AnimatedSprite2D.new()
sprite.sprite_frames = load("res://assets/banners_tropas/elite_templar/sprite_frames.tres") as SpriteFrames
sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
sprite.centered = true
sprite.offset = Vector2(0, -40)
add_child(sprite)
sprite.play(&"idle")
```

Sugestões de associação, não alterações feitas no catálogo: `sunward_templar` -> `elite_templar`; `lance_knight` -> `mounted_lancer`. O machadeiro, o lanceiro e o monge podem ser associados às unidades existentes conforme sua função e identidade. Não substitua automaticamente todas as montarias: javali, cervo, lobo, espectral, arqueiro montado e máquinas ainda precisam de artes próprias.

A animação de ataque é somente apresentação: mantenha dano, alcance, projéteis e tempo de recarga na simulação. Alguns efeitos de golpe e cura já estão desenhados nas matrizes; evite duplicar os mesmos efeitos visuais no motor. Bloqueio, dano e morte só devem tocar quando a lógica real autorizar. Para a morte do machadeiro, reproduza `death` uma vez antes de finalizar o cadáver, se a lógica permitir.

## Tratamento e validação

Os recortes foram ajustados nos espaços transparentes entre quadros, inclusive nas pontas das lanças. A posição de cada animação foi normalizada em relação ao corpo e ao chão, sem centralizar cada arma separadamente. Foram removidos pequenos fragmentos desconectados e pixels semitransparentes de fundo; partículas visíveis próximas ao personagem foram preservadas quando possível. Cada unidade usa uma paleta compartilhada de até 96 cores, sem dithering, e alfa binário. As matrizes originais foram preservadas para recuperar qualquer detalhe perdido na redução.

Validação local: contagem, dimensões, transparência, margens, referências de atlas e inspeção visual da folha de contato. A prévia GIF serve para avaliação visual, não para importação. O Godot não está instalado neste ambiente; os recursos `.tres`, a escala relativa ao Tiny Swords original, a recoloração, as animações em combate e a integração com o projeto ainda precisam de teste no motor. Nenhum arquivo do GitHub foi alterado por este pacote.
