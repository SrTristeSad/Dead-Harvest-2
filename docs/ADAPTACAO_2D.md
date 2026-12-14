# Adaptação visual 2D — Tiny Swords

Pacote conferido: Tiny Swords (Free Pack).zip, Pixel Frog.
Fonte/licença: https://pixelfrog-assets.itch.io/tiny-swords
A licença permite uso comercial e modificação, mas não redistribuição dos assets isolados, inclusive modificados. Não publicar os PNGs ou Aseprite neste repositório público.

## Preparação no Windows

1. Clonar este repositório.
2. Arrastar o ZIP original sobre `PREPARAR_2D.bat` (requer Python 3), ou executar o importador diretamente.
3. Abrir project.godot no Godot 4.6+. Os sprites são locais em assets/tiny_swords_local; a pasta está excluída do Git. A base já foi importada na main; não executar IMPORTAR_BASE.bat novamente.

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

## Primeira implementação — unidades

`PREPARAR_2D.bat` importa o ZIP local e aplica `tools/apply_rts2d_units.py`. O patch confere cinco pontos de inserção únicos da revisão fixada. O adaptador usa AnimatedSprite3D billboard, filtro nearest, cache compartilhado de SpriteFrames e animações idle/walk/attack. Equipes 1 e 2 usam azul/vermelho provisoriamente. Trabalhadores usam martelo genérico durante trabalho; infantaria e unidades à distância usam Warrior/Archer. Heróis, cavalaria, neutros e falta de assets mantêm o fallback upstream. Lanceiros direcionais, monges, terrenos, construções e câmera ortográfica ainda não implementados. A simulação permanece 3D. As âncoras foram conferidas no código upstream e os caminhos/dimensões dos três grupos de sprites foram conferidos no ZIP; ainda não houve compilação ou execução no Godot.

## 0.0.2 — Construções e câmera

O patch `tools/apply_rts2d_world.py` acrescenta sprites billboard de castelo, quartel, arquearia, torre e casa de fazenda (representação provisória), com tamanho derivado da área de colisão existente e escurecimento durante construção. Minas, estábulos, neutros e recursos ausentes mantêm o visual original. A câmera ortográfica mantém zoom e deslocamento, com rotação desativada por padrão (`sprite_view`), preservando o modo anterior ao desativar a opção. Os comandos já usam `project_ray_origin`/`project_ray_normal`. Oito âncoras foram verificadas na revisão original; o Godot ainda não foi executado. O terreno e os efeitos continuam 3D. `PREPARAR_2D.bat` aplica ambos os patches.

## 0.0.3 — Cenário

Base upstream importada com sucesso pelo GitHub Actions. O adaptador `scripts/visual/tiny_swords_terrain.gd` usa uma região opaca de 64x64 do tileset verde, quatro variantes animadas de árvore e arbusto e quatro pedras. A escolha por posição não consome RNG. Apenas a aparência é substituída; a geometria física, obstáculos, grupos e regrowth são preservados. Climas sem cobertura, palmeiras, pinheiros, água e outros props mantêm o visual anterior. Os caminhos, dimensões e regiões foram conferidos no ZIP original. Teste de execução no Godot pendente.

## 0.0.4 — Lanceiros e trabalho

Sprites de lanceiros a pe nos quatro IDs cuja representacao upstream usa lanca; ataques em cinco direcoes com espelhamento. Cavalaria preservada. Trabalhadores exibem picareta na coleta de ouro e carga no retorno. Agua recebe textura do pacote, sem alterar a geometria do lago. O BAT deixa de reaplicar patches antigos porque o codigo esta integrado na main. Monges e herois continuam pendentes para preservar seus papeis originais. Validacao visual e execucao com assets locais pendentes.

## 0.0.5 — Heróis, alinhamento e cura

Os três comandantes a pé de Dardanor (Aelric, Theoda e Bevan) recebem temporariamente sprites Warrior ampliados e um marcador dourado. Os demais heróis e montarias preservam a arte original. O efeito do Monk é exibido somente quando uma unidade recupera HP real, com cache e limite de um efeito simultâneo por unidade. Corrigidos os offsets de edifícios e lanceiros segundo a convenção do Sprite3D. Os caminhos e dimensões dos sprites foram conferidos no ZIP; a execução gráfica ainda não foi validada. CI agora não cancela a verificação em andamento quando entra outro commit.

## 0.0.6 — HUD e seleção

Retratos e ícones locais usam recortes dos sprites originais com cache e filtro nearest; a ausência do pacote mantém os glifos e botões anteriores. O papel visual da unidade é compartilhado entre o mundo e a HUD. Contador de unidades substitui as opções de velocidade decorativas, sem introduzir limite populacional ou recursos novos. A caixa de seleção recebeu contorno e marcas de canto, sem alterar o contrato de seleção. Adicionado teste de contagem ao probe de HUD e execução dele no CI. As versões 0.0.4 e 0.0.5 passaram a compilação; validação desta versão e teste gráfico com pacote local ainda pendentes.

## 0.0.7 — Construção e ordens

A prévia usa a imagem do edifício quando disponível, mantendo o volume original como fallback. A área retangular corresponde à footprint real e muda de cor conforme as regras existentes, disponibilidade de construtor e ouro. O marcador só aparece após uma ordem aplicada ou enfileirada pelo CommandBus. Movimento, ataque, coleta e reparo têm sinais geométricos distintos e temporários. Adicionado probe de dimensões, cores e aceitação de comandos ao CI. Nenhuma alteração nas regras de combate, custos ou navegação. Validação desta versão pendente.

## 0.0.8 — Efeitos de combate e destruição

Folhas de partículas reais conferidas no ZIP: Explosion_01 (8 quadros de 192), Explosion_02 (10 de 192), Dust_02 (10 de 64), Fire_03 (12 de 64). Flecha de 64x64 idêntica nas cinco equipes, orientada pelo plano da câmera. Impactos e poeira de conclusão usam o pacote com fallback original. A morte usa queda procedural de um recorte do idle (não há sprites específicos de morte no pacote); o efeito é breve, não possui colisão e é filho do cadáver lógico, preservando o prazo de 45s e a reanimação. Construções com sprite colapsam e exibem explosão/poeira, sem criar obstáculos ou ruínas persistentes. Eventos ocultos pela neblina não criam esses efeitos de morte/destruição. Nenhuma mudança de dano, respawn, navegação ou condição de vitória. Compilação e testes gráficos desta revisão pendentes.

## 0.0.9 — Edifícios e biomas

Os sete tipos básicos de edifício têm descritores de sprite. Mina usa provisoriamente Gold Stone 6 (jazida), estábulo House2, Wind Stables House3, capela e quartel santificado Monastery. Outros produtores melhorados usam o modelo base com estrela; torres exibem I/II/III. O catálogo único atende mundo, prévia e ícones. As nove regiões foram medidas no ZIP, não estimadas. Cinco paletas opacas do tileset correspondem a floresta, planície, pântano, região alpina e costa; deserto, geleira e cinzas continuam originais até haver arte adequada. O probe verifica o catálogo e as paletas sem depender dos arquivos licenciados. A validação de renderização com os sprites continua pendente. Não alteramos simulação, tipos de edifício ou atributos.

## 0.0.10 — Perfil leve

Inventário: 73 arquivos .blend, cerca de 7,94 MB, mantidos no Git. O padrão passa a Compatibility/OpenGL, com filesystem/import/blender/enabled=false (chave conferida no registro de importadores do Godot 4.6). O catálogo de visuais bloqueia o carregamento de modelos importados mesmo com cache antigo. Unidades e edifícios preservam os fallbacks procedurais; dois landmarks têm alternativa decorativa sem novos obstáculos. Mapas leves não carregam HDRI, não usam sombras dinâmicas e evitam carregar a textura 3D que seria sobrescrita pelo tileset nos biomas suportados. A opção local tools/full_visuals.override.cfg.example restaura o caminho original sem alterar os arquivos rastreados. CI deixa de instalar Blender e testa a criação de unidades, edifícios e landmark no perfil padrão. Sem benchmark ou teste de GPU até esta revisão. A simulação permanece 3D.

## 0.0.11 — Montarias e heróis

Perfil leve usa sprites originais provisórios rasterizados por código (96x88) para cavalo, javali, cervo, lobo, cavalo espectral e máquina. Cada perfil tem repouso, corrida e ataque; arco montado recebe arma e animação próprias, e heróis montados recebem coroa/marcador. Falcon Rider continua uma unidade montada terrestre, como no modelo upstream genérico. O perfil completo ainda pode usar a alternativa original 3D. Retratos e efeito de queda aceitam os novos frames. Heróis a pé recebem papéis visuais provisórios: Warrior, Lancer para Orin e Monk para quatro suportes; Kazran conserva a arma original até existir arte de machado. O ataque de um herói Monk usa a animação de conjuração do pacote sem modificar dano ou cura. Os três caminhos reais do Monk e o recorte idle foram conferidos no ZIP. O probe verifica imagens não vazias, diferenças de equipe/perfil, quadros e cache. A versão 0.0.10 passou no CI sem Blender; esta revisão ainda aguarda validação, inclusive inspeção gráfica dos sprites gerados. Nenhuma alteração de atributos, facções ou simulação.

## Migração 2D nativa — etapa 1

Decisão autoral: o jogo deve ser inteiramente 2D, não apenas sprites em um mundo 3D. A branch `backup/rts-2.5d-v0.0.11` conserva o estado anterior. A main porta a navegação original para AStarGrid2D cardinal, preservando suavização e proteção de cantos; corrige IDs retangulares, reservas sobrepostas e destino bloqueado. A interface legada ainda aceita Vector3 somente para compatibilidade. O novo mundo usa Node2D, TileMapLayer, Camera2D, CharacterBody2D, StaticBody2D, CollisionShape2D, AnimatedSprite2D e Sprite2D. Coordenadas de mapa permanecem em unidades originais (32 pixels por unidade). Registro de jogadores/remapeamento de facções foi extraído sem alterar suas regras; a cena usa o JSON original, catálogo, Player, Selection e CommandBus. O primeiro recorte é movimento/seleção/colisões estáticas; não inicia GameState.start_match porque os poderes e respawn ainda são 3D. Faltam porte de combate, economia, coleta, produção, construção, IA, RVO, neblina, objetivos, outros mapas e saves. A cena legada e os arquivos antigos permanecem na main durante a transição, não são instanciados pela cena 2D. Teste automatizado novo verifica grid retangular, obstáculos sobrepostos, caminho, mapa e movimento pelo barramento, e ausência de Node3D na cena. A versão 0.0.11 passou o CI; esta etapa aguarda execução dos testes. A arte não foi redesenhada nesta etapa.

Ajustes da etapa 1: formação de esquadrões mantém um ID compartilhado por lote e reutiliza o coordenador original `Squad`; seleção por clique/retângulo expande esquadrões, teclas 1–9 e Ctrl+1–9 usam os grupos originais. O TileMapLayer alinha a primeira célula usando `map_to_local`, sem deslocamento arbitrário de meia célula.

## Migração 2D nativa — etapa 2

Portados os estados básicos de ataque, avanço ofensivo, construção, reparo e coleta para CharacterBody2D. Reutilizados `FactionDB.damage_after_bonus`, a tabela de atributos/custos, `GameState` para recursos/estatísticas/vitória, e as rotinas upstream de fila de treinamento, capacidade de trabalhadores, velocidade de construção do Censurer e coleta (20 ouro por viagem). Edifícios usam timers originais, gasto na chegada do trabalhador, alvo/rally e ataque básico de torre. CommandBus converte coordenadas apenas na fronteira de compatibilidade. O cenário usa HUD provisória, permite seleção/ordens contextuais, e inicia o relógio de partida; a destruição do castelo encerra a partida. A simulação nativa ainda não executa trilhas legadas de poderes/respawn, bônus específicos, research, upgrades, AI, fog ou saves. A construção de árvore Verdant e o deploy instantâneo não têm implementação nativa equivalente nesta etapa. O teste novo cobre coleta, gasto diferido, conclusão, treinamento e dano base/contra-arquétipo; os testes ainda não foram executados nesta revisão. Nenhuma promessa de paridade completa com o upstream.

## Migração 2D nativa — etapa 3

A etapa 2 passou o CI. O mesmo AIController atende os dois mundos por adaptadores; preserva oito estratégias, ondas a partir de 120s, decisões a cada 1.5s e dificuldade original. No nativo, tick de física, RNG com seed do mapa, ordens pelo CommandBus, cobrança única na chegada, sites pendentes contabilizados/reservados, orçamento para obras pendentes e busca espiral com rota/limites. Meta de 2–8 trabalhadores (vagas mais um), preferência por livres; ondas não reiniciam ordens de tropas em combate. Ataque-movimento considera a borda do castelo. Bônus de ouro upstream 3/5/7 mantido. Legado mantém seu caminho anterior. Upgrades, pesquisa, respawn e poderes pendentes. Probe de integração manipula timers e posições, verifica cobrança, depósito, treinamento, onda e dano sem Node3D; não é partida completa em tempo real. Revisão visual e soak longo pendentes.

Ajuste de orçamento do nativo: permite uma força mínima de três unidades de combate (incluindo filas); depois preserva o custo da próxima etapa da ordem de construção antes de comprar tropas adicionais ou heróis. Evita que o produtor consuma toda a renda enquanto a IA tenta economizar para expandir. Tipagem explícita de coordenadas na função de posicionamento legado.

## Migração 2D nativa — etapa 4

A etapa 3 passou o CI. Portadas regras upstream de torres (dano 1/1.8/3, alcance 1/1.15/1.3, HP 1/1.5/2, custos 200/400) e produtores de assinatura (400 ouro, 15s, HP 1.5, todos os oito via FactionDB). Pesquisa reutiliza o catálogo e Player; 28/42 tecnologias têm todos os efeitos implementados no nativo: HP, dano, alcance, cooldown, velocidade, primeiro impacto de carga, esquiva determinística do primeiro ataque, proximidade de unidade igual e redução de bônus de contra-arquétipo. Bloqueadas 14 com mecanismos pendentes: marshals_standard, twin_skull_paint, greenheart_vow, pyre_bottle, pale_bridle, three_bound_vow, falcons_eye_vow, runic_throw, wolf_speak, stone_speak_vow, pressure_boiler, tooth_bound, wolf_bound, alpha_vow. Evita pagamento de pesquisa incompleta, duplicidade simultânea, evolução simultânea, e comando de produtor inimigo. Conserva fila durante pesquisa/evolução; atualiza sprite, nível e progresso. IA envia ordens pelo CommandBus e reserva obras atuais/próximas. Heróis, poderes, bônus de facção não implementados (inclusive Council Seal), efeitos especiais e saves continuam pendentes. Probe cobre custos, tiers, evolução, pesquisa, unidades existentes/futuras e bloqueios; validação e revisão visual pendentes.

## Migração 2D nativa — etapa 5

O CI da etapa 4 compilou e aprovou os probes anteriores, mas o novo teste de pesquisa falhou por usar a facção Verdant padrão do Forest Crossing e comprar tecnologias Dardanor. Corrigida a fixture com MapSession.select_factions. Portados métodos de estado do Unit (duração, DoT, regen, freeze/stun/root, modificadores de velocidade e dano), fúria Skullpaint, ataques em área de Pit Reaver/Axe Caster/Pyre Lobber/Steam Walker/Brassguard, sangramento Thornblade/Tooth and Claw, congelamento Wolfback, bônus Sunward Templar contra Ashen, matilha Houndar, tiro em movimento, divisão Bone Reaver e renascimento Husk. Coordenadas de efeitos em Vector2, nenhuma criação Node3D. Liberadas 10 tecnologias adicionais (38/42): twin_skull_paint, pyre_bottle, three_bound_vow, falcons_eye_vow, runic_throw, wolf_speak, pressure_boiler, tooth_bound, wolf_bound, alpha_vow. Permanecem bloqueadas marshals_standard, greenheart_vow, pale_bridle, stone_speak_vow; heróis, XP, poderes e especialidades não listadas continuam pendentes. A duração da imunidade Jarl no código legado não representa um temporizador efetivo, portanto não liberamos essa pesquisa. O novo probe usa fixtures e chama handlers de combate, não é soak de partida real.

## Migração 2D nativa — etapa 6

Etapa 5 aprovada no CI. XP e crescimento extraídos do Unit: limiares 100/300, +25% dano e +20% HP por nível (arredondamento em cada passo), crédito por abate primário e metade do XP para herói aliado mais próximo em 30m, bônus Mirgath de 5 ouro, dreno básico de Zeb. Respawn compartilha a fila/relógio do GameState (60s por nível), recria no Keep em Vector2 e restaura XP. Impede compra duplicada de heróis vivos, em fila e aguardando retorno. Marshal's Standard habilitada (39/42). Poderes ativos com implementação completa expostos por tipo e Smite; magnitude/radius/cooldown do catálogo e nível, checagem de propriedade, área válida, desabilitação, cooldown e uso único persistente no match. Filtros de cura, dano em área, buff, status, Smite (splash nível 3), dreno, rally de produtores, Civic Light, Ash-Voice, marca, Council-Call, First Pack, Brass Verdict. UI de seleção de alvo e anel visual 2D, sem FX em headless. Permanecem bloqueados poderes de neblina, mirage, summon/reanimate, hammerfall, ice aura, repair/calibrate, leap, line piercing, avalanche e Walking Oaks; passivas específicas, poderes globais de facção, IA conjurando poderes e saves não portados. O probe verifica XP/crescimento, assistência, retorno, cura, cooldown, Smite, propriedade e nenhuma criação Node3D. Validação pendente.

## Migração 2D nativa — etapa 7

Etapa 6 aprovada no CI. `corpse_2d.gd` registra mortes reais como Node2D sem colisão, usa frame idle em rotação ou silhueta fallback, expira em 45s de partida e remove o grupo imediatamente ao consumir. Reanimate conserva limite/radius e 30s de vida temporária. `spawn_temporary_unit_2d` aplica metadados antes de registrar no Player, procura célula livre e espaçamento local, preserva lotes/tempo do catálogo, e trata a miragem de 100 HP/10s sem dano ou construção. Expiração não é morte contabilizada. Morte de invocação não grava cadáver ou gera rebirth/divisão e não decrementa unidades permanentes. A recarga não é gasta quando não há alvo consumível nem espaço de invocação; lotes podem ficar parciais se não houver espaço. Poderes de uso único continuam bloqueados no GameState após morte/retorno. Liberados bevan_march_templars, khorga_war_council, unspeaker_mourning_end, ash_burst e sunstrike (34/47). Walking Oaks exige porte de avoidance de obstáculos móveis e permanece bloqueado; não implementamos neblina nem IA de conjuração nesta revisão. Probe cobre mortes, consumo, duração, invocação, posições, uso único, decoy e ausência de Node3D. Sem teste visual ou partida longa até aqui.

## Migração 2D nativa — etapa 8

Etapa 7 aprovada no CI. FogOfWar2D usa os alcances e intervalo 0.2s do FogController original; grade persistente de exploração (célula nominal 1 unidade) e círculos exatos para visibilidade dos atores. Máscara RGBA em ImageTexture 2D, sem GPU no modo headless; não altera física de edifícios escondidos. Seleção e ataques diretos humanos verificam visibilidade; IA conserva a exceção de fog upstream. Cadáveres fora de visão ficam ocultos, mas efeitos de área continuam seguindo as regras do núcleo. Portados bônus de visão de heróis e Falcon Rider, bônus Verdant perto de árvores e camuflagem Thornwoven em repouso com 3 árvores, estendida pela pesquisa Greenheart Vow (+5 alcance); 40/42 pesquisas. Marcadores temporários por equipe, Birdsong/Far-Sight Mirror/Skybell e Sandstorm com slow de 30/35/40%, 38/47 poderes. Não há snapshots de edifícios explorados, oclusão por relevo, visão estratégica da IA ou save da neblina. Velocidade Forest Walk ainda não portada. Probes anteriores desligam fog para isolar regras; probe novo verifica exploração, expiração, targeting, camuflagem, reconhecimento e ausência de Node3D. Revisão gráfica e desempenho em hardware real pendentes.

## Migração 2D nativa — etapa 9

Etapa 8 passou CI. Portados os nove poderes restantes do catálogo (47/47): dano em linha, perfuração de mitigação, sangramento Vela, stun/knockback Hammerfall, aura Vrenn, reparo e calibração de mecânicos, salto com landing livre, Avalanche-Read com obstáculo estático temporário (8s) e Walking Oaks (obstáculos móveis na camada 4, 30/45s). Obstáculos temporários bloqueiam construção e são removidos do AStar ao expirar. Separação local nos deslocamentos evita concentração, conserva AStarGrid2D; não é RVO nem garantia de não sobreposição. Pale Charger ignora aliados comuns e usa alcance de vizinhança 3/4.5 com Pale Bridle (41/42). Jarl knockback portado; Stone-Speak Vow mantém bloqueio pois upstream retorna duração positiva indefinidamente e não define relógio/ativação, aguardando decisão de regra. O oak tem silhueta procedural provisória. Poderes ativos disponíveis não equivalem a paridade completa de todas as passivas, poderes de facção ou comportamento da IA. Probe de integração manipula posições e relógios; revisão gráfica e soak longo pendentes.

Ajuste de revisão da etapa 9: Hammerfall conserva dano direto, sem tratar imunidade de splash como imunidade ao golpe; direção da correção lateral afasta a unidade do vizinho. Fixture de Hammerfall usa alvo com HP suficiente para observar knockback e stun após o dano.

## Migração 2D nativa — etapa 10

CI da etapa 9 compilou e passou os probes até status; o probe antigo esperava Pale Bridle bloqueada. Corrigido. Mantém o dispatcher e 40 entradas de poderes globais do GameState, com adaptadores nativos de coordenadas, unidades por raio, pontos a cada 30s, bônus por árvores/sobreviventes/matilha, dano e status, invocações permanentes/temporárias, morte recente Ashen, árvore e sentry, neblina, bloqueio e até 12 carvalhos no poder global. Valida ponto no mapa e posição de árvore/torre antes de gastar; lotes podem ser parciais por falta de espaço. UI global com pontos, cinco botões e seleção de alvo. Portadas as passivas do Unit listadas no README. IA conjura seletivamente cura, dano, buffs e controle pelo CommandBus; não implementa planejamento de todos os poderes nem uso de pontos globais. Foundry's Echo, Council Seal e a última pesquisa seguem pendentes. Ajustes nas fixtures de dano para considerar mitigação Banner. Teste automatizado de pontos, árvore, revelação, reforço, burn, passivas, cura IA e ausência de Node3D. Validação da etapa 9 e 10 e partidas longas pendentes.

Fixtures de cadáveres usam dano letal suficiente mesmo após a passiva Banner Discipline, que mitiga 10% do dano recebido pelos soldados e heróis Dardanor.

## Migração 2D nativa — etapa 11

CI da etapa 10 aprovado (run 49226922368). Foundry's Echo e Council Seal usam valores upstream e recalculam HP proporcional em spawn, level-up e morte do herói. `native_match_save.gd` captura contrato explícito de estado e refs locais, com versão, checagens de integridade básicas, limite de leitura, arquivo temporário antes de substituir slot e FileAccess.get_var(false). Restauração cria jogadores/pesquisas, props, edifícios e unidades, aplica atributos novamente depois das auras, reconecta ordens e fontes de status, reconstitui vagas de coleta, grupos, seleção, cadáveres, bloqueios, fog e câmera; mantém RNG/timers da IA e fila de renascimento Husk agora no relógio do mundo (sem SceneTreeTimer). Não conserva caminhos intermediários, histórico CommandBus, animações/FX nem arte exata dos cadáveres; rotas regeneradas, cadáveres usam fallback. Três slots 2D separados de MatchSave legado e reload da cena atual, exclusivamente single-player. Probe grava arquivo, destrói mundo e restaura; testa auras, atributos, referências, timers e ausência de Node3D. Validação da etapa 11 e QA gráfico pendentes. Stone-Speak Vow e IA usando pontos globais pendentes.

## Migração 2D nativa — etapa 12

CI 11: todos os probes anteriores e assertions do save passaram; grep detectou SCRIPT ERROR em Squad.lookup (referência já liberada após destruição do mundo). Registro passa a WeakRef com limpeza no exit; probe exige associação do novo esquadrão. Reuso do setup, loading e resultados originais: SKIRMISH do menu seleciona nativo; seletor Motor alterna 2D/3D, LAN bloqueada no nativo; presets guardam o motor. Rotas por MapSession, mapa selecionado em vez de Forest Crossing fixo, seed da IA, facções e dificuldade. Slots nativos acessíveis do setup, validação antes da transição, snapshot consumido por game_2d. Botão Menu com confirmação, Resultados com stats do GameState e revanche na mesma rota. Oito mapas estáticos; seed não altera os objetos fixos. Campanha, editor e LAN não migrados. Probe percorre todos os mapas em headless e restaura snapshot pelo caminho de setup; revisão visual, soak e CI pendentes. Não declara alfa final.

Revisão da etapa 12: atualiza o botão de início imediatamente após montar o rodapé, fecha a janela de slots na transição e bloqueia ordens ou transições duplicadas enquanto sai/carrega a cena.

## Migração 2D nativa — etapa 13

CI 12 (49229281327) concluído com sucesso. MinimapBody usa projeção proporcional, fog texture existente, marcadores por equipe e área da Camera2D via canvas_transform inversa. Atualização 0.12s ou mudança de fog; sem SubViewport. Inimigos fora da visão/camuflados não aparecem; marcação estática apenas em terreno explorado, regrowth novo apenas se visível. Clique/arraste e ordem terrestre/rally; ataque-mover usa CommandBus, sem alterar seus custos. Ociosos seleciona e focaliza trabalhadores em sequência; Home/Castelo recentra. HUD informa estoque, tipos de tropas, carga real, detalhes de produção/coleta/pesquisa e disponibilidade de ações, sem reconstruir botões a cada variação de ouro; can_enqueue_unit separa consulta e gasto. Atualização de texto a cada 0.15s; barras de treinamento no edifício. Índice espacial em células de 8 unidades otimiza candidatos de steering e aquisição, verifica distância e vida atuais, invalida em spawn e salto. Margem de 2 unidades para movimento dentro do tick. Não é RVO nem benchmark de FPS; outras buscas de área continuam como antes. Probe verifica projeção, fog, ordens, fila, recursos, consulta de vizinhos com 120 unidades e ausência de Node3D. QA gráfico e arte climática pendentes.
