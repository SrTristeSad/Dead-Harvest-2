# Banners of the Eight — Alfa 0.1, 2D nativo

RTS single-player baseado em Banners of the Eight (Copyright 2026 Flakerim Ismani, MIT). A simulação e os catálogos foram adaptados para Godot 4.6.2, sem cena jogável 3D.

## Executar

- Abra project.godot no Godot 4.6.2 e pressione F5. Selecione JOGAR EM 2D.
- Consulte docs/ALFA_01.md para controles e testes.
- PREPARAR_2D.bat instala opcionalmente os sprites Tiny Swords a partir do ZIP local. Não é obrigatório.
- Builds de teste: Actions > Alpha desktop build.

A campanha e o editor estão em migração. LAN e saves 3D antigos não são suportados. Os oito mapas de escaramuça e as oito facções permanecem no jogo. A pasta scripts/native2d é o núcleo jogável. Alguns módulos de compatibilidade compartilhados com a simulação original ainda precisam de extração; a cena, os modelos Blender e os ambientes HDR legados foram removidos da main. A revisão anterior está preservada em backup/pre-native-only-cleanup. Consulte LICENSE para os termos originais.

A validação automatizada desta limpeza ainda deve ser confirmada. Não há validação visual ou sonora do executável Windows.
