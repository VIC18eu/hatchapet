# Hatch a Pet! — Game Design (v1)

## Geral
- Idioma: Inglês. Plataformas: Mobile + PC (UI mobile-first).
- Construção: diretamente no Roblox Studio via Studio MCP.
- Assets: ForgeGUI (modelos 3D voxel, UI, música, SFX).

## Mapa
- 6 jogadores, 6 bases à volta de uma zona central (spawn + leaderboards).
- Base atribuída automaticamente ao entrar; teleporte para a base.
- Interação entre jogadores: só visitar.
- Cada base: cercado central, círculos com incubadoras à volta, máquina de DNA à frente do cercado, placa de recolha à entrada.

## Personagens
- Mistura: animais, alguns dinossauros, brainrots e criaturas inventadas.
- 57 espécies (6 por raridade de Comum a Mítico e Celestial, 5 Divinos, 4 GOD).
- Estilo: até Super Raro são voxel/blocky fofos (`PetAppearances`); de Épico para cima cada
  espécie tem um modelo esculpido à mão (`PetFactory/Sculpts`), maior e mais detalhado a
  cada raridade (Épico 5-6 studs ... GOD 10-12 studs), com neon, partículas e luz nos topos.
- Passeiam devagar pelo cercado.
- Duplicados permitidos no cercado. Os que não estão no cercado ficam no inventário (sem venda/fusão na v1).
- Peso por exemplar: 0.5x a 3x (maioria perto de 1x, grandes são raros). Afeta tamanho visual e $/s.

## Raridades
Cada raridade tem a sua cor (cinzento, verde, azul, turquesa, roxo, dourado, vermelho,
rosa, laranja e arco-íris); Celestial, Divino e GOD usam também um gradiente.

| Raridade | Chance (sem sorte) | $/s base (por espécie) | Incubação |
|---|---|---|---|
| Comum | 51% | $1–3 | 30 s |
| Incomum | 28% | $5–12 | 90 s |
| Raro | 13% | $25–60 | 4 min |
| Super Raro | 5.6% | $120–300 | 10 min |
| Épico | 1/75 | $600–1.5K | 25 min |
| Lendário | 1/450 | $3.5K–8K | 50 min |
| Mítico | 1/2.5K | $20K–45K | 90 min |
| Celestial | 1/16K | $120K–280K | 3 h |
| Divino | 1/82K | $700K–1.6M | 5 h |
| GOD | 1/545K | $5M–12M | 8 h |

Progressão alvo (jogo ativo): primeiro Épico ~1.5 h, Lendário ~3.5 h, Mítico ~8 h, Celestial
1-2 dias; Divino e GOD são objetivos de longo prazo (e de trocas). A partir de Lendário a
obtenção é anunciada ao servidor; GOD é uma festa.

## Modificadores (sorteados ao nascer, acumulam multiplicando)
| Modifier | Chance | Mult. | Efeito |
|---|---|---|---|
| Shiny | 1/100 | ×2 | brilho/sparkles |
| Gold | 1/400 | ×4 | totalmente dourado |
| Rainbow | 1/1500 | ×10 | glint arco-íris |
| Aura | 1/5000 | ×25 | aura à volta |
Todos juntos: ×2000.

## Máquina de DNA
- Spin grátis, sem cooldown (só a animação limita).
- Animação: cápsula/hélice de DNA a girar e a brilhar na cor da raridade.
- Revela o personagem exato + raridade, depois "Buy for $X / Decline".
- Upgrades de sorte pagos com dinheiro do jogo.
- DNA comprado fica na mão; ao comprar outro, o anterior vai para o inventário de DNA.

## Incubadoras
- Máx. 7. Começa com 1. Preços: $1K, $25K, $500K, $10M, $250M, $5B.
- Ao nascer, fica à espera na incubadora até o jogador clicar para recolher.
- Acelerar: só com Robux (dev product).

## Cercado e dinheiro
- Começa com 5 lugares, +1 por expansão até 30 (vedação cresce fisicamente).
- Expansão: começa ~$30K, ×1.7 por expansão, a última ronda os ~$10B.
- Dinheiro acumula no cercado, sem limite; recolhe-se pisando a placa à entrada.
- Offline: 25% do rendimento, máx. 8h, entra na placa + popup de boas-vindas.

## Monetização (Robux)
- Loja com caixas (DNA aleatório de raridade alta) e outros itens.
- Dev product: acelerar incubadora.
- Gamepasses: 2x dinheiro, sorte, VIP + auto-recolha.

## Retenção
- Recompensas diárias (streak de 7 dias), prémios por tempo jogado, códigos.
- Leaderboards: top $/s e top dinheiro total.
- Eventos de servidor (ex.: sorte x2 periódica com timer no ecrã).
- Anúncio global quando alguém tira GOD ou Aura.
- Quests/missões diárias.

## Fusões (late game, loop infinito)
- Máquina de fusão no centro do hub, partilhada; cada jogador vê a sua própria fusão nela.
- Junta 2 pets (Super Raro ou melhor, ou fusões) do cercado/inventário num pet novo:
  aspeto misturado dos dois (corpo de um, cores e features dos dois), modifiers de ambos
  e chance de mutação (modifier novo). O resultado é mostrado antes de pagar.
- Tier = maior tier dos pais + 1, sem limite. Rendimento = (rendimento base dos dois) ×
  1.5 (+0.05 por tier, máx. 2.5) × modifiers → sempre mais do que os dois juntos.
- Custo = 3h do rendimento dos dois pets (raridade, peso e modifiers incluídos) × 1.1^(tier-1).
- Duração: 2h no T1, +20 min por tier, máximo 6h; conta offline. Uma fusão de cada vez.
- Cancelar devolve os pets e 50% do preço.

## Trade Plaza (place separado)
- Portal no hub do zoo e botão "Trade" no HUD; teleporta para servidores de trade (~24 jogadores).
- Trocas: pedido → janela com até 12 pets (fusões incluídas) + dinheiro de cada lado →
  ambos READY → 5 s de contagem (qualquer alteração cancela) → troca atómica e gravada.
- Barracas: 14 por servidor; reclamar, título (filtrado), até 6 pets à venda por dinheiro;
  outros compram mesmo com o dono a passear. Taxa de venda configurável (0% por defeito).
- Na Plaza não há cercado: o zoo rende à taxa offline enquanto estás lá.
- Dados com session locking para impedir duplicação entre places.

## Mais tarde (fora da v1)
- Rebirth.
