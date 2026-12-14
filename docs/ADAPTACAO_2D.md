# Adaptação visual 2D — Tiny Swords

Pacote conferido: Tiny Swords (Free Pack).zip, Pixel Frog.
Fonte/licença: https://pixelfrog-assets.itch.io/tiny-swords
A licença permite uso comercial e modificação, mas não redistribuição dos assets isolados, inclusive modificados. Não publicar os PNGs ou Aseprite neste repositório público.

## Preparação no Windows

1. Clonar este repositório.
2. Executar IMPORTAR_BASE.bat para importar a revisão upstream fixada.
3. Na raiz do projeto, executar `py -3 tools/import_tiny_swords.py "C:\caminho\Tiny Swords (Free Pack).zip"`.
4. Abrir project.godot no Godot 4.6+. Os sprites são locais em assets/tiny_swords_local; o importador configura exclusão local do Git.

## Inventário

428 arquivos úteis, sem metadados macOS: 230 unidades, 40 construções, 72 terrenos/recursos, 77 UI, 9 efeitos. Cinco cores: Blue, Red, Black, Yellow, Purple. Tiles de 64px; animações recomendadas a 10 FPS.

| Papel inicial | Sprite (diretório da equipe) | Quadro |
| --- | --- | --- |
| Trabalhador | Pawn/Pawn_Idle.png, Pawn_Run.png | 192x192 |
| Infantaria | Warrior/Warrior_Idle.png, Warrior_Run.png, Warrior_Attack1.png | 192x192 |
| Arqueiro | Archer/Archer_Idle.png, Archer_Run.png, Archer_Shoot.png | 192x192 |
| Curandeiro | Monk/Idle.png, Run.png, Heal.png | 192x192 |
| Lanceiro | Lancer/Lancer_Idle.png, Lancer_Run.png, Lancer_Right_Attack.png | 320x320 |

Lanceiro exige tratamento de direção e das sequências de defesa. A associação com as oito facções originais ainda não está definida. As cinco cores não equivalem a oito raças distintas.

## Estratégia técnica

Preservar CharacterBody3D, navegação, seleção e simulação; testar AnimatedSprite3D com billboard, câmera ortográfica e fallback original antes de converter outras entidades. Alterar a aparência sem modificar os dados de combate. Ainda não implementado nem testado no Godot. Não remover recursos upstream enquanto a alternativa 2D não estiver validada.
