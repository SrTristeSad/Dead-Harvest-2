# Dead-Harvest-2 — RTS 2D

## Estado atual — Alfa 0.1 (teste interno, etapa 49)

A partida de escaramuça utiliza **Godot 2D nativo** por padrão. As oito facções, oito mapas de escaramuça, combate, IA, poderes, economia, construção, recrutamento e salvamento estão disponíveis. O CI da etapa 48 foi aprovado; a compilação desktop e a inspeção visual ainda precisam de validação.

- **Testar agora:** abra `project.godot` no Godot 4.6.2 e pressione F5. Escolha Skirmish e mantenha o motor 2D nativo.
- **Executável:** consulte [Alpha desktop build](../../actions/workflows/build-alpha.yml). Os artefatos Windows e Linux só ficam disponíveis depois de uma execução bem-sucedida.
- **Sprites opcionais:** `PREPARAR_2D.bat` importa o ZIP Tiny Swords local. Sem o pacote, há representação procedural.
- **Guia de testes:** [Alfa 0.1](docs/ALFA_01.md).

As seções abaixo são um histórico da migração, não o estado atual das funcionalidades.


Projeto de estratégia em tempo real baseado em [Banners of the Eight](https://github.com/base-games/banners-of-the-eight), revisão `6d8e8b4b3d0f7923a950fa81b7c7c4443dec9b78` (Godot 4.6+, MIT, Copyright 2026 Flakerim Ismani).

Objetivo: preservar a simulação, economia, IA, combate, heróis e facções; adaptar a apresentação para sprites 2D, inicialmente sobre a simulação 3D. O Tiny Swords será integrado separadamente, após conferência da licença e dos arquivos.

Estado: base original importada; adaptadores de unidades, construções, câmera, terreno, HUD e efeitos em desenvolvimento. As revisões até 0.0.7 passaram nas verificações automatizadas; renderização com os sprites locais ainda pendente.

## Executar no Windows

1. Clone o repositório e abra a pasta.
2. Arraste o ZIP original Tiny Swords (Free Pack) sobre `PREPARAR_2D.bat` (requer Python 3).
3. Abra `project.godot` no Godot 4.6.2 e pressione F6 na cena desejada ou F5 para o jogo.

O perfil padrão usa Compatibility (OpenGL), não importa Blender e evita HDRI/sombras dinâmicas no mapa. Os 73 modelos originais permanecem versionados; unidades e edifícios sem sprite usam a geometria procedural existente. Para recuperar o modo de renderização original, copie `tools/full_visuals.override.cfg.example` para `override.cfg` na raiz e reabra o editor com Blender configurado. Esse modo opcional mantém os sprites instalados e reativa os modelos importados de fallback. Nenhum benchmark de FPS foi realizado.

## Migração para 2D nativo

A versão 2.5D foi preservada na branch `backup/rts-2.5d-v0.0.11`. A main agora migra o núcleo por etapas, sem substituir as regras de economia e combate. Abra `scenes/game_2d.tscn` e execute com F6 para testar a primeira etapa: mapa original Forest Crossing, TileMapLayer, Camera2D, CharacterBody2D, StaticBody2D, seleção e movimento pelo CommandBus original. O F5 ainda abre o jogo legado para não remover sistemas antes de portar. Nesta etapa a cena nativa não inicia o relógio de partida nem oferece combate, coleta, recrutamento, IA, poderes ou saves: esses contratos serão migrados do núcleo original. O NavSystem compartilhado já usa AStarGrid2D com uma interface de compatibilidade temporária para os consumidores 3D. Não confundir a cena de migração com uma partida completa.

### Etapa 2 — ciclo básico de partida

A cena nativa agora inicia o relógio original e permite atacar unidades/edifícios, coletar ouro em fazendas/minas e entregá-lo no castelo, construir, reparar, recrutar e definir destino de tropas. Custos, taxas, filas e atributos vêm do catálogo original; o painel provisório permite emitir comandos sem usar a HUD 3D. O adversário ainda não tem IA estratégica nesta cena. Poderes, heróis avançados, melhorias, pesquisa, efeitos específicos de facção, visão, saves e multiplayer não foram portados. O F5 continua legado. Validação automática da etapa 2 pendente.

### Etapa 3 — adversário estratégico

O AIController original também controla a cena 2D por padrão. Preserva os oito build orders, ondas por tempo/composição, pesos e perfis Easy/Normal/Hard. Usa CommandBus e os mesmos trabalhadores e produtores do jogador. Bônus econômico upstream mantido (3/5/7 ouro por segundo). No 2D, o custo da obra é pago uma única vez; sites pendentes reservados e meta de 2–8 trabalhadores conforme vagas econômicas. Pesquisa, melhorias e poderes ainda indisponíveis. O F5 permanece legado. Teste de integração e partida longa ainda pendentes.

### Etapa 4 — evolução e pesquisa

Torres I/II/III com custos originais (200/400), oito produtores de assinatura (400 ouro, 15s, 1.5x HP) e 28 das 42 tecnologias do catálogo têm porte nativo. As 14 que dependem de mecanismos especiais ainda não portados aparecem bloqueadas, sem custo. Pesquisas modificam unidades existentes e futuras; evolução e pesquisa pausam a fila. IA usa as mesmas ações e preserva orçamento. Validação desta etapa pendente.

### Etapa 5 — efeitos de estado e especialidades

Efeitos de duração, sangramento, queimadura, regeneração, lentidão, imobilização, congelamento, dano/velocidade modificados, fúria Skullpaint, ataques em área, bônus de matilha, disparo em movimento, divisão Bone Reaver e renascimento Husk foram portados do núcleo. 38/42 pesquisas agora disponíveis; quatro continuam bloqueadas (XP, camuflagem, passagem por tropas e imunidade temporal). O probe da etapa 4 foi corrigido para selecionar Dardanor em vez de testar tecnologias dessa facção no mapa Verdant. Heróis e poderes ativos ainda pendentes. CI e revisão gráfica da etapa 5 pendentes.

### Etapa 6 — heróis e poderes

Heróis usam XP cumulativo, níveis 1–3, crescimento original de atributos, assistência de aliados próximos, retorno no Keep após 60s por nível, com XP restaurado. Recrutamento não duplica herói vivo/na fila/aguardando retorno. Pesquisa Marshal's Standard funciona (39/42). Parte dos poderes ativos foi portada (cura, Smite, dano em área, buffs, raiz, medo, dreno, marca, rally de treinamento, dispel, veredito, matilha e tiro em movimento). Painel de seleção mostra níveis, XP, disponibilidade e cooldown; clique no poder e depois no mapa. Poderes que dependem de fog, summons, reanimação, linha complexa, knockback, reparo especial e outros contratos não portados ficam bloqueados. Poderes de uso único não reiniciam após morte. IA ainda não conjura poderes; passivas e poderes globais de facção pendentes. CI e revisão gráfica pendentes.

### Etapa 7 — invocações, cadáveres e miragens

Etapa 6 aprovada no CI. 34/47 poderes disponíveis: March of the Templars (6 por 60s), War-Council (8 Pit Reavers e 4 Bone Slingers por 90s), Mourning's End (6 Husk Bearers por 60s), Reanimate (até 3 cadáveres próximos por 30s) e Mirage Decoy (100 HP, 10s, sem ataque). Cadáveres nativos duram 45s e têm consumo exclusivo. Unidades temporárias expiram no relógio de física, não geram cadáveres ou descendência permanente e não reduzem a contagem de tropas permanentes ao morrer. Invocações procuram posições livres; conjuração sem nenhum resultado não consome recarga. Poder de Walking Oaks ainda bloqueado até porte de obstáculos móveis/avoidance; neblina e demais poderes pendentes. Novo probe e revisão gráfica aguardam execução.

### Etapa 8 — neblina e reconhecimento

Etapa 7 aprovada no CI. A cena 2D começa com neblina habilitada: área desconhecida escura, terreno explorado sombreado, visão atual sem máscara. Inimigos fora de visão não são selecionáveis ou alvos diretos; obstáculos físicos permanecem. O adversário mantém a visão estratégica do upstream. Alcances originais e bônus de heróis/reconhecimento foram reutilizados. Birdsong, Sandstorm, Far-Sight Mirror e Skybell disponíveis (38/47 poderes), além de Greenheart Vow (40/42 pesquisas). Camuflagem Thornwoven exige repouso e três árvores. As áreas exploradas não guardam cópias de edifícios inimigos; não há bloqueio de visão por relevo, como no upstream. Testes anteriores isolam o fog, novo probe específico usa neblina habilitada. CI e teste visual pendentes.

### Etapa 9 — poderes avançados e obstáculos móveis

Etapa 8 aprovada. Os 47 poderes do catálogo agora têm implementação nativa, incluindo Hammerfall, Ice-Aura, Repair-Burst, Calibrate, Feral Leap, Throat-Strike, Patent Strike, Avalanche-Read e Greenheart's Call. Separação local de tropas, obstáculos Walking Oak móveis, avalanche com reserva AStar temporária e dano perfurante. Pale Bridle habilitada (41/42 pesquisas); Stone-Speak Vow ainda bloqueada porque a duração de imunidade do Jarl não possui gatilho temporal definido no upstream. A separação é steering local, não RVO completo; arte do oak provisória e teste de desempenho/partida longa pendentes. IA ainda não conjura poderes. CI da etapa 9 pendente.

### Etapa 10 — poderes de facção, passivas e IA

Os 40 poderes globais (5 por facção) usam a contabilidade, efeitos e cooldowns originais do GameState. O painel de facção oferece cinco comandos, pontos e recarga. As rotas de criação usam unidades, árvores, torres e bloqueios nativos. Passivas portadas: Banner Discipline, Reaping Tithe, Caravan Routes, Censurer Chant, Cold Endurance, Forest Walk, cura do Captain e velocidade de heróis. A IA usa uma política conservadora de conjuração de poderes de herói em combate e cura. Foundry's Echo e Council Seal, Stone-Speak Vow, IA de poderes globais, salvamento e revisão gráfica permanecem pendentes. A etapa 9 falhou em uma expectativa antiga de Pale Bridle; atualizada nesta revisão. CI ainda pendente.

### Etapa 11 — salvamento nativo e passivas de Pirust

Etapa 10 aprovada no CI. Foundry's Echo (máquinas +10/15/20% HP conforme Korrin) e Council Seal (+50% HP dos edifícios Pirust enquanto Brass Judge estiver vivo) portadas. A partida 2D possui três slots locais separados em `user://saves/native2d/`. Botões Salvar/Carregar acima do mapa; salva mapa, jogadores, entidades, ordens, HP, filas, efeitos, pontos, XP, recargas, fog, grupos, câmera e timers da IA. Cadáveres e obstáculos temporários reconstruídos; cadáveres usam arte fallback ao carregar. Rotas recalculadas pelo AStar, não preservam waypoints intermediários. Formato binário versionado de Variant sem desserialização de objetos. A etapa 11 ainda aguarda validação. Não suporta LAN, compatibilidade de saves 3D nem todas as passivas não documentadas. Stone-Speak Vow segue bloqueada.

### Etapa 12 — menu e partidas 2D

F5 abre o menu original. SKIRMISH agora seleciona 2D nativo por padrão; a tela existente permite os oito mapas, as oito facções, adversário e três dificuldades. O seletor Motor permite voltar ao 3D legado (LAN e campanha permanecem no legado). A seed selecionada é aplicada à simulação/IA; os mapas são estáticos, não são gerados novamente. Carregar partida 2D lista os três slots e inicia a cena nativa. Menu durante partida e botão Resultados após fim, com estatísticas e revanche pelo fluxo original. Corrigido registro de esquadrões após liberar a cena (CI 11 passou assertions mas detectou referência destruída). Novo probe percorre os oito mapas, seleção e resume; CI e teste gráfico ainda pendentes. Arte de vários props climáticos ainda provisória.

### Etapa 13 — minimapa, comandos e indicadores

Etapa 12 aprovada no CI. Minimap nativo sem segunda câmera: mantém proporção do mapa, compartilha fog, oculta inimigos e tem marcação de castelos/heróis/seleção. Esquerdo/arraste centraliza câmera, direito envia ordem ou rally; ataque-mover no painel. Botão Ociosos percorre trabalhadores livres e Castelo/Home localiza a base. HUD mostra tropas, trabalhadores, invocações, carga, estado, HP, coleta e fila de produção, com disponibilidade dinâmica de compra sem gastar recursos. Atualização de texto limitada a ~6,7 Hz e índice espacial de tropas por células 8×8, reconstruído uma vez por frame de física ou após spawn/salto, para aquisição automática e steering. Probe compara busca com varredura exata de 120 unidades adicionais; não é benchmark de FPS nem teste de partida longa. Revisão gráfica dos mapas ainda pendente. CI da etapa 13 em validação.
