# Wacken Hero no Windows

## Progresso e calibração na v1.0.0

O servidor soma pontos e um show no fim de cada faixa do Evento ou da Garagem para quem termina em Guitarra, Baixo ou Bateria com pelo menos um acerto validado. Interrupções, Soundcheck e demais vagas ficam fora da contagem. A lista de jogadores exibe os totais acumulados em **Pontos** e **Shows**.

O Soundcheck aceita ajustes de áudio e vídeo de −250 a +250 ms em passos de 5 ms. O campo salvo `videoOffsetMs` corresponde ao `visualOffsetMs` da esteira. A gravação ocorre a cada 60 segundos quando há mudanças, na saída e no encerramento do servidor.

O Studio usa `WackenHero_Studio_v1`. O jogo publicado usa `WackenHero_v1`. Com acesso às APIs desativado, o Studio registra uma falha de acesso e continua em memória. Os dados desse teste duram apenas enquanto o servidor existir. Para testar a persistência entre servidores, use uma experiência de teste com acesso às APIs, conclua uma faixa, ajuste o Soundcheck e confira os valores após parar e iniciar uma nova sessão.

## Edição da EventArena

No Studio, trabalhe em `Workspace.EventArena`. A cópia usada em mapas sem cenário fica em `src/server/Arenas.rbxm`, junto da Garagem. Ao atualizar esse arquivo, exporte a pasta `Arenas` com os dois modelos.

| Pasta | Conteúdo |
| --- | --- |
| `VisualDecor` | Cabine FOH, torres, alameda de entrada (`Promenade`) e lounge (`VIP`) |
| `TentsAndFood` | Tendas, praça de alimentação (`FoodCourt`), lojas (`Merch`) e sanitários (`Restrooms`) |
| `Perimeter` | Piso contínuo (`Pit`), fechamento (`FestivalBoundary`) e vegetação (`Woodland`) |
| `StageVisuals` | Palco, cobertura, letreiros e caixas decorativas |
| `Horizon` | Cidade de Eisenhafen e três camadas de relevo distante, sem colisão, consultas físicas ou sombras |

O Studio mantém a luz do festival em `Lighting` e as nuvens em `Workspace.Terrain`. Para ajustar o clima das 15h39, atualize também a função `daylight` em `ArenaService.luau`, usada quando o servidor carrega a arena do arquivo. O zoom normal tem limite de 18 studs. As câmeras do Show e da mesa usam enquadramentos próprios.

Preserve o pivô `Origin` e os caminhos de `StageSlots` (incluindo os prompts e `AudienceSpawn`), `StageGear`, `PA`, `Screens`, `MovingHeads`, `ShowFX` e `Lights`. Ao trocar piso, escadas ou cabine, confira as colisões e o acesso às vagas em modo Play.

O recinto vai de X −190 a 190 e de Z −196 a 116. O gramado continua além dos muros para cobrir a base. Mova os modelos inteiros para manter as peças invisíveis `Collision` alinhadas com caminhões, araras, troncos e sanitários.

Os modelos da Creator Store foram adaptados como cenário estático. Para consultar os originais na loja, use os IDs abaixo.

| Conjunto | Modelos e IDs |
| --- | --- |
| Alimentação | Van 4954918225, tacos 16954040553, mesa 4952022223 |
| Lojas e serviços | Tenda 13000465491, arara 11429423254, sanitário 8203692483 |
| Lounge e circulação | Sofá 10638098024, grade 72665671137099 |
| Vegetação | Pinheiro 5392132809, carvalho 128707014921507 |

O projeto usa uma experiência da conta pessoal do proprietário e um repositório privado no GitHub. Cada pessoa usa suas próprias contas. **Não é preciso criar um grupo pago no Roblox.** O Codex é opcional para desenvolver e testar. O acesso e os limites dependem da conta usada.

## 1. Antes de instalar

- **GitHub** — aceite o convite para colaborar em [Raissu/roblox-hero](https://github.com/Raissu/roblox-hero) e confirme que consegue abrir o repositório.
- **Roblox** — adicione o proprietário como amigo. Ele deve abrir a experiência no Studio, clicar em **Collaborate**, escolher seu usuário, conceder **Edit** e salvar. A permissão **Play** sozinha permite apenas jogar. Se o convite falhar, confiram as restrições de idade e colaboração das contas no [guia do Roblox](https://create.roblox.com/docs/projects/collaboration).
- **Windows** — use PowerShell com `winget` disponível. Se faltar, atualize o Instalador de Aplicativo pela Microsoft Store. Instale o [Roblox Studio](https://create.roblox.com/), entre na conta convidada, abra o Studio uma vez e feche-o antes de instalar o plugin.

## 2. Instalação rápida pelo PowerShell

Execute em uma conta de usuário normal. O exemplo usa Python 3.11 para isolar as dependências de áudio.

```powershell
winget install --id Git.Git -e
winget install --id OpenJS.NodeJS.LTS -e
winget install --id Python.Python.3.11 -e
winget install --id Gyan.FFmpeg -e
```

Feche e abra o terminal para atualizar o PATH. Instale o Codex e crie um ambiente Python fora do repositório.

```powershell
npm.cmd install -g @openai/codex
py -3.11 -m venv "$HOME\.venvs\roblox-hero"
$env:Path = "$HOME\.venvs\roblox-hero\Scripts;$env:Path"
python -m pip install --upgrade pip
python -m pip install numpy soundfile demucs mido imageio-ffmpeg
python -m pip check
git --version
node --version
python --version
ffmpeg -version
python -m demucs --help
codex --version
```

**A cada novo terminal que usar Python**, execute a linha abaixo. Ela vale apenas para aquela janela e dispensa alterar a política de execução do PowerShell.

```powershell
$env:Path = "$HOME\.venvs\roblox-hero\Scripts;$env:Path"
```

Se o PowerShell bloquear `codex.ps1`, use `codex.cmd` no lugar de `codex` nos comandos deste guia.

## 3. Clone e instale o Rojo

Na primeira autenticação HTTPS, entre pelo navegador com a conta convidada. Se aparecer `Repository not found`, verifique a conta e o convite antes de tentar novamente.

```powershell
New-Item -ItemType Directory -Force C:\dev | Out-Null
Set-Location C:\dev
git clone https://github.com/Raissu/roblox-hero.git
Set-Location C:\dev\roblox-hero
git switch develop
git pull --ff-only origin develop
git status -sb
Get-Content -Encoding UTF8 .\AGENTS.md
```

O [aftman.toml](aftman.toml) fixa o **Rojo 7.8.1**. Se você já usa Aftman, rode `aftman install` na raiz. Caso contrário, instale o executável da [release oficial](https://github.com/rojo-rbx/rojo/releases/tag/v7.8.1) com este bloco.

```powershell
$arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'aarch64' } else { 'x86_64' }
$bin = "$env:LOCALAPPDATA\Programs\Rojo\7.8.1"
$zip = "$env:TEMP\rojo-7.8.1-windows-$arch.zip"
Invoke-WebRequest -Uri "https://github.com/rojo-rbx/rojo/releases/download/v7.8.1/rojo-7.8.1-windows-$arch.zip" -OutFile $zip
Expand-Archive -LiteralPath $zip -DestinationPath $bin -Force
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (($userPath -split ';') -notcontains $bin) {
    [Environment]::SetEnvironmentVariable('Path', "$bin;$userPath", 'User')
}
$env:Path = "$bin;$env:Path"
```

Com o Studio fechado, instale o plugin e valide o clone. O build local serve para testes isolados. Ele não publica nem abre a experiência compartilhada.

```powershell
rojo --version
rojo plugin install
rojo build -o "$env:TEMP\wacken-hero.rbxlx"
python -m unittest discover -s tools -v
```

## 4. Abra a experiência e conecte as ferramentas

No Studio, abra **Shared With Me** na tela inicial e selecione **Herói do Roblox**. Outra opção é abrir a experiência compartilhada pelo [Creator Dashboard](https://create.roblox.com/dashboard/creations) e escolher **Edit in Studio**. Confirme o projeto na barra de comandos do Studio com `print(game.GameId, game.PlaceId)`.

| Identificador | Valor | Uso |
| --- | --- | --- |
| Universe ID (`game.GameId`) | **10795411114** | Autorizar áudios na experiência |
| Place ID (`game.PlaceId`) | `82987567485860` | Identificar o lugar principal aberto no Studio |

### Codex e MCP

O MCP permite ao Codex inspecionar e operar a sessão aberta do Studio. Cada pessoa configura a conexão no próprio computador.

1. No Studio, abra **Assistant / Assistente → … → Manage MCP Servers**. Ative **Enable Studio as MCP server**.
2. No PowerShell, entre no Codex com sua conta do ChatGPT e registre o servidor uma vez. O `Test-Path` deve retornar `True`. Se retornar `False`, abra ou atualize o Studio e confira a [configuração oficial do MCP](https://create.roblox.com/docs/studio/mcp) antes de continuar.

```powershell
Set-Location C:\dev\roblox-hero
codex login
Test-Path "$env:LOCALAPPDATA\Roblox\mcp.bat"
codex mcp add Roblox_Studio -- cmd.exe /c "$env:LOCALAPPDATA\Roblox\mcp.bat"
codex mcp get Roblox_Studio
codex
```

3. Se o Codex já estava aberto, reinicie a sessão. Confira `/mcp` no Codex e o indicador verde no Assistente. Revise os pedidos de autorização e permita a conexão local e as ações necessárias ao teste.
4. Teste com um pedido de leitura como “Liste os objetos do Workspace de Herói do Roblox sem alterar nada”. Se houver várias janelas, confirme o Place ID antes de editar.

### Rojo e edição em dupla

**Combinem quem conecta o Rojo ao lugar compartilhado.** Duas cópias locais em branches diferentes podem sobrescrever os mesmos scripts no Team Create. Para testar em paralelo, abra o arquivo local gerado em `%TEMP%\wacken-hero.rbxlx` e conecte seu Rojo a essa janela. Valide permissões de áudio na experiência publicada.

Em outra janela do PowerShell, deixe o servidor rodando.

```powershell
Set-Location C:\dev\roblox-hero
rojo serve
```

No Studio, abra **Plugins → Rojo → Connect** e use `localhost:34872`. Permita o acesso do plugin ao servidor local e a edição de scripts, se solicitado. Revise a prévia antes de aceitar a sincronização. Se aparecer remoção inesperada de objetos, cancele e confira a branch e o lugar aberto. Veja o [guia de sincronização do Rojo](https://rojo.space/docs/v7/getting-started/new-game/).

Respeite o [AGENTS.md](AGENTS.md) e o [default.project.json](default.project.json). Edite os scripts no repositório. Use `--!strict` e libere recursos com `Cleanup` ou `Destroy`.

| Pasta | Destino no Studio | Responsabilidade |
| --- | --- | --- |
| `src/shared` | `ReplicatedStorage.Shared` | Contratos, tipos e lógica determinística |
| `src/server` | `ServerScriptService.Server` | Relógio, segurança, validação e pontuação |
| `src/client` | `StarterPlayer.StarterPlayerScripts.Client` | Áudio, entrada, esteira e interface |

O Rojo não gerencia diretamente `Workspace` e `Lighting`. Coordenem mudanças de cenário, especialmente no binário `src/server/Arenas.rbxm`. Antes de trocar de branch ou passar a sincronização ao colega, clique em **Disconnect** e encerre `rojo serve` com **Ctrl+C**.

## 5. Git Flow diário

No primeiro uso do Git, substitua os exemplos pelo seu nome e pelo e-mail verificado no GitHub ou endereço `noreply` da sua conta. Execute na raiz do clone para configurar somente este repositório.

```powershell
git config user.name "Seu Nome"
git config user.email "seu-email@example.com"
```

**Nunca faça commit direto na `main`.** Ela fica reservada para entregas autorizadas pelo proprietário. Comece cada tarefa com a árvore limpa e crie sua branch a partir da `develop` atualizada.

```powershell
Set-Location C:\dev\roblox-hero
git status -sb
git switch develop
git pull --ff-only origin develop
git switch -c feat/minha-tarefa
```

Leia o diff, teste no Studio e selecione apenas os arquivos da tarefa. O exemplo abaixo usa um módulo de música. Substitua o nome pelo arquivo real.

```powershell
git status --short
git add -- src/shared/Songs/minha-musica.luau
git diff --cached --check
git diff --cached --stat
git commit -m "feat(songs): adiciona minha musica"
git push -u origin feat/minha-tarefa
```

Abra um pull request no GitHub com **base `develop`** e peça revisão ao colega. Após a validação, use **Create a merge commit** para preservar o histórico equivalente a `--no-ff`. O push no GitHub não publica o jogo no Roblox.

## 6. Adicione músicas sem grupo pago

Na sua branch, com o ambiente Python ativo, rode na raiz do projeto.

```powershell
python tools/add_song.py
```

Informe a pasta descompactada com `notes.chart` ou `notes.mid`, o `song.ini` e os áudios. Confira os MP3 em `roblox_upload` e envie apenas conteúdo autorizado para uso na experiência.

| Pacote | Preparação automática | IDs que você informa |
| --- | --- | --- |
| Single Track com apenas `song.ogg`, `song.opus` ou `song.mp3` | Demucs usa `htdemucs_6s` com `--shifts 2`. Gera três MP3 e usa `rbxassetid://101973932132693` como Backing e Vocals silenciosos. | Guitar, Bass, Drums |
| Multitrack com instrumentos separados | Pula o Demucs e gera quatro MP3. Vocals reutiliza o ID de Backing. | Guitar, Bass, Drums, Backing |

A primeira separação pode baixar o modelo. Preserve os WAVs e o arquivo `.wackenhero-single-track`. Para retomar depois do upload, use `python tools/add_song.py --resume` e informe a mesma pasta.

### Autorize cada áudio enviado pela sua conta

**Quem fez o upload deve liberar cada novo áudio para o Universe ID `10795411114`.** A aprovação da moderação e a permissão de edição no Studio são etapas distintas dessa autorização.

1. Na conta que enviou os MP3, abra o [Creator Dashboard](https://create.roblox.com/dashboard/creations) e vá a **Creations → Development Items → Audio**.
2. Selecione o áudio e abra **Permissions → Experiences → Add experiences**.
3. Em **Enter Universe IDs**, informe **`10795411114`**. Clique em **Add**, confira o nome da experiência e confirme. Revise o destino com cuidado, pois o Roblox informa que a concessão à experiência é permanente. Consulte as [permissões de assets](https://create.roblox.com/docs/projects/assets/privacy).
4. Repita para cada MP3 novo. Se a experiência não estiver disponível, confirme a permissão **Edit** com o proprietário.
5. Após a aprovação, cole no assistente os **Asset IDs individuais** na ordem solicitada. O Universe ID é usado somente no painel de permissões.

O assistente grava `src/shared/Songs/<id>.luau`. Sincronizem pelo Rojo, reiniciem o teste e confiram com as duas contas se a música aparece no catálogo e toca sem erros de permissão no **Output**. Inclua no Git apenas o módulo gerado para a música. Consulte [tools/README.md](tools/README.md) para retomar, remover ou diagnosticar uma importação.
