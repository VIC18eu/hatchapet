# Como editar o Hatch a Pet! no Studio

Tudo o que o jogo usa está dentro do Studio. Podes abrir, mexer e testar sem tocar em
ficheiros nem em programas externos.

## Onde está cada coisa

| No Explorer do Studio | O que é |
|---|---|
| `Workspace.World` | O mapa: hub, caminhos, árvores, Fusion Machine, portal |
| `Workspace.Plots` | Os 6 terrenos dos jogadores |
| `Workspace.PetGallery` | **Todos os pets**, uma fila por raridade (Common à frente) |
| `ReplicatedStorage.Shared.Config` | **Todos os números**: pets, preços, raridades, eventos, códigos, Robux |
| `ReplicatedStorage.Shared` | Código partilhado (cálculos, construção dos pets) |
| `ServerScriptService.Server` | Código do servidor (dados, dinheiro, fusões, trocas...) |
| `StarterPlayer.StarterPlayerScripts.Client` | Interface e animações (HUD, painéis, loja...) |

## Pets

- Vai a `Workspace.PetGallery`, escolhe a raridade e o pet. Mexe à vontade: cores, tamanho
  e peças novas. As mudanças aparecem no pet em todo o lado (cerca, índice, spin, eclosão).
- Todos os pets, de qualquer raridade, estão divididos em partes (`Base`, `Headgear`,
  `Wings`, `Tail`, `Back`, `Aura`). Mete as peças novas na parte certa para que as fusões as
  herdem. O que mudares num pet aparece também nas fusões que o usam.
- **Não apagues** a peça invisível `Root` nem os pontos `Socket...` dentro dela: dizem às
  fusões onde encaixar as partes.
- Podes trocar um pet inteiro por um modelo teu. Dá-lhe o mesmo nome (o id, por exemplo
  `Dragon`) e põe-no na mesma pasta de raridade.
- Para pôr um pet como era originalmente, escreve na barra de comandos (Ver → Barra de
  comandos):
  `require(game.ServerScriptService.Server.World.PetGalleryExporter).resetPet("Dragon")`
- Depois de criar uma espécie nova em `Config.Pets`, corre isto para ela aparecer na galeria:
  `require(game.ServerScriptService.Server.World.PetGalleryExporter).generate()`

## Números do jogo

Abre os scripts em `ReplicatedStorage.Shared.Config` (por exemplo `Economy`, `Pets`,
`Rewards`) e muda os valores. Cada ficheiro explica no topo o que controla.

## Os dois places (zoo e Trade Plaza)

Os dois correm o **mesmo código** e os **mesmos pets**. Para os manter iguais:

1. **Código**: os scripts estão ligados à pasta `HatchAPet/src` do projeto (Script Sync,
   o ícone ⇆ ao lado de `Shared`, `Server` e `Client`). O que mudas num place vai para essa
   pasta, e o outro place apanha a mudança da pasta quando o abres no Studio.
2. **Pets**: a `PetGallery` é um **Package**. Depois de mexer nos pets, clica com o botão
   direito em `PetGallery` → **Publicar para pacote**. A Trade Plaza atualiza-se sozinha.
3. **Publicar**: no fim, publica **os dois places** (Ficheiro → Publicar no Roblox, ou Alt+P)
   para os jogadores verem as mudanças.

## Testar

- Botão **Play** (F5) para testar o zoo.
- Para ver a Trade Plaza dentro do zoo, mete o atributo `PreviewTradeWorld = true` no
  `Workspace`, carrega em Play e tira o atributo depois. Os teleportes não funcionam no
  Studio.
- Guarda com **Ctrl+S**. Guardar não publica; os jogadores só veem as mudanças depois de
  publicares.
