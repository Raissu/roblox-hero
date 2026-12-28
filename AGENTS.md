# Wacken Hero

## Escopo e qualidade

- Comece todo arquivo Luau próprio com `--!strict`. Tipar contratos públicos e validar dados externos em tempo de execução.
- Crie módulos e pastas apenas quando a fase atual precisar deles. Evite placeholders e dependências especulativas.
- Todo componente que assume recursos deve oferecer `Destroy` ou `Cleanup` idempotente. Desconecte eventos antes de destruir instâncias. Tipos, constantes e funções puras dispensam ciclo de vida.
- Use logs com prefixo `[WackenHero]`, contexto e evento. Evite logs por nota ou frame.

## Fronteiras

- `src/shared` → `ReplicatedStorage.Shared`. Contratos, tipos, configuração pública e lógica determinística de timing e julgamento. Receba o tempo como argumento. Não dependa de client ou server nem exponha segredos.
- `src/server` → `ServerScriptService.Server`. O servidor define sessões, instrumentos, início global via `Workspace:GetServerTimeNow()`, pontuação e recompensas. Valide tipos, valores, sessão, jogador, sequência, janela temporal e frequência de inputs. Rejeite duplicatas. Nunca aceite pontuação declarada pelo cliente.
- `src/client` → `StarterPlayer.StarterPlayerScripts.Client`. Captura de entrada, previsão de feedback, áudio, câmera, esteira, efeitos e UI. Reconcilie resultados com o servidor. Calcule a posição das notas pelo tempo absoluto da música, sem acumular deslocamento por frame. Julgue a entrada pelo instante capturado.
- Festival e Garagem compartilham o motor musical. Transmita ações e mudanças de estado pela rede. Mantenha a apresentação local.
- O Rojo gerencia somente as três raízes de código. Preserve os objetos irmãos e deixe cenário, Lighting e SoundService sob autoria do Studio.

## Áudio

- Use a Audio API. Converta o início global em um instante futuro de `SoundService:GetMixerTime()` no cliente. Agende os quatro AudioPlayers prontos no mesmo instante local. Não transmita o relógio do mixer entre máquinas.
- Use Guitar, Bass, Drums e Backing alinhados na origem. Somente Guitar, Bass e Drums têm partitura, esteira e pontuação. Vocals usa o Voice Chat nativo, respeitando as permissões e o mute do jogador. Músicos e engenheiro usam monitor 2D e a plateia ouve as torres em 3D. Atenue apenas o canal afetado com AudioFader e restaure no próximo acerto sem interromper a reprodução. O engenheiro não pode silenciar a banda.

## Interface

- Construa componentes modulares em Luau nativo estrito, com estado reativo simples e Design Tokens centralizados. Não adicione Fusion ou outras bibliotecas externas de UI.
- Adote a estética brutalista industrial, tipografia legível e hierarquia clara. Use Carvão `#111111`, Aço `#242424`, Marfim `#E8E1D2`, Vermelho Ferrugem `#C73326` e Amarelo Segurança `#F1B735`.
- Evite gradientes neon genéricos e excesso de cantos arredondados. Não use emojis na UI. Priorize a leitura das notas e ofereça pistas visuais além da cor.
