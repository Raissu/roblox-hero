# Músicas do Wacken Hero no PowerShell

Para usar os filtros do Song List, inclua `genre = Progressive Rock` e, se a faixa for instrumental, `instrumental = true` na seção `[Song]` do `song.ini` antes de importar. Esses campos são opcionais. O filtro Metal / Rock procura essas palavras no gênero. O BPM exibido é o inicial da faixa.

Na raiz do projeto, use Python 3.11 ou mais recente. Instale as dependências uma vez por ambiente. O pacote `imageio-ffmpeg` fornece o executável se o FFmpeg não estiver no PATH.

```powershell
Set-Location C:\dev\roblox-hero
python -m pip install mido imageio-ffmpeg "numpy>=1.23" "soundfile>=0.13"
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
| Single Track, só a mixagem `song.ogg`, `song.opus`, `song.mp3` ou outro formato aceito | Demucs com `htdemucs_6s`, limpeza e conversão para 3 MP3 | Guitar, Bass e Drums |
| Multitrack, com instrumentos separados | Conversão direta para 4 MP3, sem Demucs | Guitar, Bass, Drums e Backing |

No **Single Track**, o assistente preserva a mixagem original e salva `guitar.wav`, `bass.wav` e `drums.wav` ao lado dela. Não gera MP3 de Backing. Os campos Backing e Vocals recebem automaticamente o ID silencioso `rbxassetid://101973932132693`. A separação pode levar alguns minutos e deixar resíduos de outros instrumentos ou voz. Ouça os três MP3 antes do upload.

### Qualidade e tempo de processamento

O padrão equilibra tempo e qualidade. Prefira os canais originais separados quando disponíveis. Se só houver uma mixagem, evite convertê-la para MP3 antes de importar.

| Comando | Quando usar |
| --- | --- |
| `python tools/add_song.py --prepare-only` | Uso diário com 2 deslocamentos e 25% de sobreposição. |
| `python tools/add_song.py --fast --prepare-only` | Prévia rápida com 1 deslocamento e 25% de sobreposição. |
| `python tools/add_song.py --high-quality --prepare-only` | Testar trechos difíceis com o padrão anterior de 4 deslocamentos e 50% de sobreposição. |
| `python tools/add_song.py --no-cleanup --prepare-only` | Desativar a limpeza em qualquer perfil se pratos, caudas ou harmônicos parecerem apagados. |

Remova `--prepare-only` para seguir direto ao pedido de IDs. O terminal mostra o tempo do Demucs, da limpeza e da conversão com validação. Mais deslocamentos repetem a inferência e maior sobreposição aumenta o número de janelas. A limpeza permanece ativa por padrão.

O Demucs usa CUDA automaticamente quando o PyTorch a disponibiliza. Para conferir no mesmo Python do conversor, execute

```powershell
python -c "import torch; print(torch.__version__, torch.cuda.get_device_name(0) if torch.cuda.is_available() else 'CPU')"
```

Para reutilizar WAVs de versões anteriores com perfil registrado, use `--high-quality` para o antigo padrão ou o comando sem opção de qualidade para o antigo `--fast`. Repita `--no-cleanup` se tiver usado essa opção. Se já tem os MP3, basta usar `--resume`.

A separação usa WAV em ponto flutuante a 44,1 kHz. A limpeza reduz em até cerca de 6 dB o ganho de regiões do espectro dominadas por outros canais, inclusive voz. Usa a mesma máscara nos dois lados do estéreo. Instrumentos que compartilham frequências podem perder detalhe. Os canais de voz, piano e outros servem de referência e não são adicionados à mixagem final.

Para comparar perfis, use pastas novas com cópias da mesma mixagem e partitura. Ouça o mesmo trecho em solo e com os três canais somados, em volumes equivalentes. Verifique ataques da bateria, sustentação da guitarra, graves e resíduos de voz. Os deslocamentos do Demucs são aleatórios, então duas separações podem variar. Teste também no Studio após o processamento do Roblox.

### Pausar e retomar

Use `--prepare-only` para parar antes do upload ou pressione Ctrl+C no pedido de IDs. Para validar os MP3 existentes e continuar, execute:

```powershell
python tools/add_song.py --resume --folder "C:\Users\rayss\Music\Slipknot - Sulfur"
```

Repita `--id` se escolheu um ID personalizado. Mantenha o arquivo `.wackenhero-single-track` junto dos três WAVs para o assistente reconhecer a separação e reutilizar os canais. O `--resume` valida os MP3 sem rodar o Demucs novamente. Nas novas separações, o marcador registra o perfil e a assinatura SHA-256 da mixagem. Marcadores antigos são aceitos com aviso e não detectam alterações no conteúdo. Para substituir a mixagem e separar de novo, use uma pasta nova com a partitura, o `song.ini` e o novo áudio original.

### O que o assistente reconhece

- Partituras de cinco pistas com guitarra e bateria. O baixo pode ser derivado da guitarra. O importador preserva Easy, Medium e Expert, usa Hard quando falta Medium e reduz trechos quando faltam dificuldades. Notas abertas usam a pista 1.
- Na guitarra e no baixo, uma mudança de casa entre notas simples em até 1/3 de batida permite ligado. Em `.chart`, `N 5` inverte a regra e `N 6` habilita o ligado. No MIDI, o importador respeita os marcadores de HOPO e de palhetada no início da nota. Acordes, repetições na mesma pista e bateria exigem novos toques. Módulos antigos usam a aproximação de 170 ms até serem reimportados.
- Para um pull-off, mantenha a tecla grave pressionada, toque a aguda e solte-a na janela da próxima nota grave ligada. As pistas usam `A S J K L`, `1 2 3 4 5` ou `L1 L2 X R2 R1` (nomenclatura Roblox, X é o botão esquerdo do grupo frontal).
- Áudio OGG, Opus, WAV, FLAC, MP3 ou M4A. Usa `guitar`, `bass` ou `rhythm`, `drums` ou a soma de `drums_1` a `drums_4`, e `backing` ou `song` com `keys` quando disponível.
- A saída é MP3 estéreo a 320 kbps, em 44,1 kHz para Single Track e 48 kHz para Multitrack. Os canais começam juntos e recebem silêncio no fim para igualar a duração. Pacotes parciais com algum instrumento separado seguem o fluxo Multitrack e recebem silêncio nos canais ausentes.
- O assistente ignora `vocals` e `preview`. O campo de compatibilidade Vocals repete o ID de Backing. O jogo reproduz quatro canais e usa o microfone ao vivo.

### Conferência antes do upload

O assistente atenua os canais juntos quando o pico individual ou a soma ultrapassa −2 dBFS antes da codificação. Isso conserva o equilíbrio relativo. A medição usa picos de amostras com faders em 0 dB. Ela não prevê picos entre amostras, ganho da mesa do engenheiro ou alterações após o upload.

A verificação decodifica os MP3, confere a duração em amostras, rejeita saturação digital e bloqueia canais silenciosos na separação automática. Se a codificação provocar saturação, o assistente tenta novamente uma vez, com ganho menor e a partir dos WAVs, sem repetir o Demucs. Em Multitrack, silêncio gera aviso para permitir pacotes parciais. Cada arquivo precisa ter menos de 20 MB e menos de 7 minutos, conforme os [limites de áudio do Roblox](https://create.roblox.com/docs/audio/assets).

## Remover

```powershell
python tools/add_song.py --remove sulfur
```

Digite o ID novamente para confirmar. O módulo vai para `.cache/removed-songs/`, fora do catálogo e do Git. O terminal informa o caminho para restauração. Os áudios locais e os assets no Roblox permanecem intactos. Reinicie o teste após a sincronização.

## Testar as ferramentas

```powershell
python -m unittest discover -s tools -v
```
