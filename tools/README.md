# Músicas do Blox Hero no PowerShell

Para usar os filtros do Song List, inclua `genre = Progressive Rock` e, se a faixa for instrumental, `instrumental = true` na seção `[Song]` do `song.ini` antes de importar. Esses campos são opcionais. O filtro Metal / Rock procura essas palavras no gênero. O BPM exibido é o inicial da faixa.

Na raiz do projeto, use Python 3.11 ou mais recente. Instale as dependências uma vez por ambiente. O pacote `imageio-ffmpeg` fornece o executável se o FFmpeg não estiver no PATH.

```powershell
Set-Location C:\dev\roblox-hero
python -m pip install mido imageio-ffmpeg
```

Para pacotes **Single Track**, instale também o Demucs no mesmo Python. Na primeira separação, ele pode precisar de internet para baixar o modelo.

```powershell
python -m pip install demucs
```

## Adicionar

```powershell
python tools/add_song.py
```

1. Cole o caminho da pasta descompactada. O assistente procura `notes.chart` primeiro, depois `notes.mid` ou `notes.midi`. Mantenha o `song.ini` ao lado da partitura. O ID vem do título. Se houver outro título igual, use `python tools/add_song.py --id artista-musica`.
2. Confira os MP3 na subpasta `roblox_upload`. Envie apenas arquivos que você tem autorização para usar ao [Creator Hub](https://create.roblox.com/dashboard/creations), aguarde a aprovação e conceda acesso à experiência.
3. Cole os IDs na ordem solicitada. São aceitos números ou `rbxassetid://123`. O assistente grava `src/shared/Songs/<id>.luau`. Aguarde o Rojo sincronizar e reinicie o teste no Studio. Não é preciso editar o catálogo.

### Detecção automática

| Pacote | Etapa A | IDs pedidos na Etapa B |
| --- | --- | --- |
| Single Track, só a mixagem `song.ogg`, `song.opus`, `song.mp3` ou outro formato aceito | Demucs com `htdemucs_6s --shifts 2` e conversão para 3 MP3 | Guitar, Bass e Drums |
| Multitrack, com instrumentos separados | Conversão direta para 4 MP3, sem Demucs | Guitar, Bass, Drums e Backing |

No **Single Track**, o assistente preserva a mixagem original e salva `guitar.wav`, `bass.wav` e `drums.wav` ao lado dela. Não gera MP3 de Backing. Os campos Backing e Vocals recebem automaticamente o ID silencioso `rbxassetid://101973932132693`. A separação pode levar alguns minutos e deixar resíduos de outros instrumentos ou voz. Ouça os três MP3 antes do upload.

### Pausar e retomar

Use `--prepare-only` para parar antes do upload ou pressione Ctrl+C no pedido de IDs. Para validar os MP3 existentes e continuar, execute:

```powershell
python tools/add_song.py --resume --folder "C:\Users\rayss\Music\Slipknot - Sulfur"
```

Repita `--id` se escolheu um ID personalizado. Mantenha o arquivo `.bloxhero-single-track` junto dos três WAVs para o assistente reconhecer a separação e reutilizar os canais. O `--resume` valida os MP3 sem rodar o Demucs novamente. Para substituir a mixagem e separar de novo, use uma pasta nova com a partitura, o `song.ini` e o novo áudio original.

### O que o assistente reconhece

- Partituras de cinco pistas com guitarra e bateria. O baixo pode ser derivado da guitarra. O importador preserva Easy, Medium e Expert, usa Hard quando falta Medium e reduz trechos quando faltam dificuldades. Notas abertas usam a pista 1.
- Áudio OGG, Opus, WAV, FLAC, MP3 ou M4A. Usa `guitar`, `bass` ou `rhythm`, `drums` ou a soma de `drums_1` a `drums_4`, e `backing` ou `song` com `keys` quando disponível.
- A saída é estéreo a 48 kHz. Os canais começam juntos e recebem silêncio no fim para igualar a duração. Pacotes parciais com algum instrumento separado seguem o fluxo Multitrack e recebem silêncio nos canais ausentes.
- O assistente ignora `vocals` e `preview`. O campo de compatibilidade Vocals repete o ID de Backing. O jogo reproduz quatro canais e usa o microfone ao vivo.

## Remover

```powershell
python tools/add_song.py --remove sulfur
```

Digite o ID novamente para confirmar. O módulo vai para `.cache/removed-songs/`, fora do catálogo e do Git. O terminal informa o caminho para restauração. Os áudios locais e os assets no Roblox permanecem intactos. Reinicie o teste após a sincronização.

## Testar as ferramentas

```powershell
python -m unittest discover -s tools -v
```
