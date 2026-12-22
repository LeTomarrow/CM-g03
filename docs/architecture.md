# Arquitetura da aplicação

Este documento descreve a arquitetura atual da aplicação **What Did You Press?**, os padrões utilizados, os fluxos entre jogadores e as decisões que devem orientar a implementação futura.

O objetivo principal é manter uma separação clara entre:

- interface Flutter;
- estado da aplicação;
- regras de domínio;
- transporte entre jogadores;
- infraestrutura externa, como Firebase, WebRTC e sensores.

## 1. Visão geral

A aplicação tem dois modos principais:

1. **Partida em sala**, com troca de papéis e possibilidade de revanche.
2. **Modo mundo**, com bombas geolocalizadas, papéis fixos e pontos.

Os jogadores assumem papéis diferentes:

- **Defuser / Operador**: vê e interage com a bomba.
- **Manual**: consulta o manual e orienta o defuser.

No jogo normal, os papéis podem ser trocados na lobby. No modo de bomba do mundo, o jogador que reclamou a bomba é sempre o defuser e os papéis ficam bloqueados.

## 2. Princípios arquiteturais

### 2.1 Separação de responsabilidades

Cada componente deve ter uma responsabilidade principal:

| Componente | Responsabilidade |
|---|---|
| View / Widget | Renderizar estado e encaminhar ações do utilizador |
| Controller / Notifier | Coordenar eventos, estado e casos de uso |
| Repository | Representar uma fonte de dados da aplicação |
| Service | Encapsular uma API ou recurso externo |
| Protocol | Validar e interpretar mensagens |
| Engine | Executar regras determinísticas do jogo |
| Isolate | Executar o engine fora do isolate da UI |

Os nomes das classes devem refletir a responsabilidade. O nome do padrão não deve ser adicionado artificialmente quando não descreve o comportamento da classe.

### 2.2 Fluxo unidirecional de dados

O estado deve seguir uma direção previsível:

```text
ação do utilizador / rede / isolate
              ↓
           evento
              ↓
       controller / reducer
              ↓
       estado imutável
              ↓
             UI
```

A UI não deve alterar diretamente o estado de uma partida nem tomar decisões sobre o resultado do jogo.

### 2.3 Autoridade única

Cada tipo de estado tem uma autoridade definida:

| Estado | Autoridade |
|---|---|
| Reserva da sala | Firestore, através de transações |
| Papéis e início da lobby | Host da sala |
| Timer, strikes e módulos da bomba | Defuser |
| Estado mostrado ao manual | Snapshot enviado pelo defuser |
| Bombas do mundo | Firestore, com regras de segurança |

O manual nunca deve calcular um segundo timer nem decidir se a bomba foi defusada.

## 3. Camadas da aplicação

```text
┌────────────────────────────────────────────┐
│ Presentation                               │
│ Pages, widgets, navegação, interação        │
├────────────────────────────────────────────┤
│ Application                                │
│ Riverpod Notifiers, controllers, casos      │
│ de uso e coordenação de eventos             │
├────────────────────────────────────────────┤
│ Domain                                     │
│ GameState, Room, GameMessage, regras e      │
│ máquinas de estados                         │
├────────────────────────────────────────────┤
│ Data / Infrastructure                      │
│ Firebase, Firestore, WebRTC, sensores,      │
│ isolate e permissões da plataforma          │
└────────────────────────────────────────────┘
```

### Presentation

Contém as páginas e widgets Flutter:

- `features/lobby.dart`
- `features/game/bomb.dart`
- `features/manual/manual.dart`
- widgets dos módulos da bomba

As Views devem limitar-se a:

- observar estado;
- apresentar estado;
- enviar ações para um controller;
- tratar navegação e confirmação de saída.

### Application

É a camada de coordenação. Atualmente o jogo já possui:

- `GameController`;
- `GameState`;
- `GameEvent`;
- `gameControllerProvider`.

O controller coordena o `BombEngine`, recebe eventos e publica o estado que a UI observa.
As transições de estado vivem em funções puras em `game_reducer.dart`.

Os services chegam às páginas por providers (`services/service_providers.dart`):
`bombServiceProvider` e `roomServiceFactoryProvider`. Como cada `RoomService` é
uma sessão descartável, a lobby recebe uma fábrica e cria um service por sala.
Os testes substituem estes providers por fakes.

A lobby e o mundo têm ViewModels próprios: `LobbyController` (`LobbyState`,
um por página através de `lobbyControllerProvider(bombId)`) e
`WorldController` (`WorldState`). As páginas só observam o estado, chamam
métodos e tratam de UI: campo de texto, diálogos, snackbars e navegação.
Quando o jogo começa, `LobbyController.handOff()` entrega a sessão
(`RoomService`, papel e resolução da bomba do mundo) aos ecrãs de jogo e
deixa de a fechar.

### Domain

Contém conceitos independentes da UI e da infraestrutura:

- `PlayerRole`;
- `ModuleType`;
- `GameState`;
- `Room`;
- `RoomMessage`;
- `GameMessage`;
- estados e regras da partida.

O domínio não deve depender de widgets Flutter, Firestore ou WebRTC quando não for necessário.

### Data e Infrastructure

Contém integrações externas:

- `RoomService`: orquestra uma sessão de lobby e implementa `GameTransport`;
  - `RoomSignaling` / `RoomMailbox`: documento `rooms/{code}` no Firestore (SDP e ICE);
  - `PeerLink`: `RTCPeerConnection` e DataChannel `room-v1`, só transporta texto;
  - `RoomProtocol`: máquina de estados da lobby;
- `GameTransport`: interface mínima de mensagens de jogo usada pelo `GameController`;
- `BombService`: Firestore e bombas do mundo;
- `BombEngine`: timer e regras autoritárias da bomba;
- `flutter_webrtc`: ligação peer-to-peer;
- `geolocator` e `sensors_plus`: dados da plataforma.

## 4. Padrões utilizados

### 4.1 MVVM na aplicação

A app segue MVVM; o jogo é a exceção (ver 4.2):

| Ecrã | ViewModel |
|---|---|
| Perfil, Definições | `ProfileController`, `SettingsController` |
| Lobby | `LobbyController` |
| Mundo | `WorldController` |
| Módulo da bússola | `CompassController` |
| Bomba e Manual | `GameController` (MVI) |

Os minijogos gyro, morse, símbolos e desenho guardam apenas estado local de
interação e devolvem sucesso ou falha; a `BombPage` converte esse resultado
num evento MVI.

Estrutura:

```text
View ───── observa ───── ViewModel / Controller
  │                             │
  │ ações                       │
  └─────────────────────────────┘
                                │
                         Repository / Service
```

Em Flutter, o ViewModel é representado por um `Notifier` Riverpod. A View não conhece os detalhes do Firebase, do WebRTC ou do isolate.

### 4.2 MVI no jogo

O jogo utiliza uma variante de MVI:

```text
View ── GameEvent ──► GameController.dispatch ──► reducer puro ──► GameState ──► View
                              │
                              └── efeitos: BombEngine (comandos), GameTransport (mensagens)
BombEngine ── EngineStateReceived ──┘
GameTransport ── RemoteMessageReceived ──┘
```

A maioria das entradas passa por `dispatch(GameEvent)`:

- intents do operador: `SolveModuleRequested`,
  `StrikeRequested`, `DrawingChanged`, `DrawingCompleted`, `GameEndAnnounced`;
- intents do manual: `HackCountered`;
- ambos: `PlayerNameSet`;
- sistema: `EngineStateReceived`, `RemoteMessageReceived`, `HeartbeatTick`, `SoundSampled` e `LinkStatusChanged`.

As Views enviam eventos de jogo. O botão do microfone chama diretamente `toggleMicrophoneMute()`. Os
reducers (`reduceEngineState`, `reduceSnapshot`, `reduceEnded`,
`reducePeerCommand`) são funções puras e devolvem a mesma instância quando
ignoram a entrada. O controller coordena os efeitos e algumas alterações diretas do estado, como a ativação dos ataques. `start()` continua a ser
um método de ciclo de vida, porque cria o isolate e liga o transporte.

O `BombEngine` não é um segundo MVI: é um actor num isolate. Recebe comandos
(`solve`, `strike`, `explode`, `abandon`) e devolve o estado completo a cada 200 ms.

O desenho remoto continua num `ValueNotifier` global (`liveDrawing`) e não
no `GameState`; é estado de apresentação de alta frequência.

Este modelo é apropriado para o jogo porque facilita:

- testes determinísticos;
- sincronização entre jogadores;
- reconstrução de estado a partir de snapshots;
- controlo explícito da autoridade;
- prevenção de alterações acidentais feitas por widgets.

### 4.3 Repository

Um repository representa dados da aplicação, não uma API específica.

Exemplos de nomes adequados para a evolução:

- `RoomRepository`: estado e operações da sessão;
- `BombRepository`: bombas do mundo;
- `GameRepository`: estado persistido ou sincronizado da partida, se vier a ser necessário.

Os repositories podem usar services, mas não devem expor detalhes de Firestore diretamente à UI.

### 4.4 Service

Services encapsulam recursos externos:

- Firebase Auth;
- Firestore;
- WebRTC;
- sensores;
- GPS.

Um service deve ser substituível em testes e não deve conter regras de apresentação.

### 4.5 State machine

A lobby e o protocolo de jogo são máquinas de estados explícitas.

Estados da sala:

```text
waiting → ready → starting → playing
    └────────────────────────→ closed
```

Transições inválidas, como trocar papéis durante `starting` ou `playing`, devem ser rejeitadas pelo domínio, não apenas desativadas visualmente na UI.

## 5. Estado da aplicação

### 5.1 Estado imutável

O estado apresentado pela UI deve ser imutável. Para criar uma alteração, usa-se `copyWith` ou uma nova instância.

Exemplo conceptual:

```dart
state = state.copyWith(
  strikes: next.strikes,
  timeLeft: next.timeLeft,
);
```

Não se deve alterar diretamente uma coleção que já esteja dentro do estado. Coleções recebidas do engine são convertidas para estruturas imutáveis antes de serem publicadas.

### 5.2 Estado da bomba

O `GameState` atual contém:

- tempo restante;
- número de strikes;
- módulos resolvidos;
- estado da bomba;
- estado de ligação, presença e nomes dos jogadores,
- ataque ativo, preferência do microfone e leitura de som no operador,
- indicação de que a partida foi iniciada.

O estado é criado pelo `GameController`, que coordena o `BombEngine`.

### 5.3 Composição da bomba e estado dos módulos

Uma bomba não é apenas uma lista de tipos. O `BombLoadout` representa a
composição sorteada da partida:

```text
BombLoadout
  ├── seed
  └── modules
       ├── id
       ├── type
       ├── variant
       ├── status
       └── failureCount
```

O `type` identifica a família do módulo e `variant` identifica a variante
concreta que calhou nessa bomba. O `failureCount` pertence ao módulo, enquanto
o número global de strikes pertence ao `GameState`.

O loadout é gerado no defuser e enviado explicitamente no snapshot inicial. O
manual não deve fazer um sorteio local, mesmo que conheça a seed.

### 5.4 Ciclo de vida

O `gameControllerProvider` é `autoDispose` porque o estado da bomba pertence a uma única partida.

Ao sair da página:

1. o provider deixa de ser observado;
2. o controller cancela a subscrição do engine;
3. o isolate é encerrado;
4. uma nova partida começa com estado limpo.

## 6. Fluxo de criação e entrada numa sala

### Criar sala

```text
Jogador
  ↓
RoomService.createRoom()
  ↓
Firebase Auth anónimo
  ↓
Firestore transaction
  ↓
rooms/{codigo}
  ↓
WebRTC offer
  ↓
Lobby pronta para receber convidado
```

O documento de Firestore contém apenas dados necessários para signaling:

- sessão;
- host;
- guest;
- offer e answer;
- candidatos ICE;
- expiração.

Não contém timer, papéis, módulos, strikes ou resultados de jogo.

### Entrar numa sala

```text
Jogador introduz código
  ↓
RoomService.joinRoom(code)
  ↓
Firestore transaction reclama guestUid
  ↓
Guest recebe offer
  ↓
Guest cria answer
  ↓
Troca de candidatos ICE
  ↓
DataChannel aberto
  ↓
Sala ready
```

O Firestore é apenas um mailbox temporário. Depois do início do jogo, a comunicação passa para o DataChannel.

## 7. Fluxo da lobby

O host é a autoridade das decisões da lobby.

```text
Guest                        Host
  │                           │
  │──── hello ───────────────>│
  │<─── state ────────────────│
  │                           │
  │──── swap request ────────>│
  │<─── state atualizado ─────│
  │                           │
  │<─── prepare ──────────────│
  │──── ack ─────────────────>│
  │<─── start ────────────────│
```

O host pode ser o manual numa sala normal. Por isso, a autoridade da lobby não deve ser confundida com a autoridade do jogo.

### Perfis e voz na sala

O `ProfileController` guarda o nome e a fotografia em `SharedPreferences`.
Ao abrir o canal, o `RoomService` envia um comando `profile` com o nome e
uma miniatura PNG quadrada de 64 píxeis. A fotografia original fica no
dispositivo. A sala associa os perfis aos jogadores pela identidade da
sessão. Trocar papéis preserva essa associação.

O botão do microfone chama `LobbyController.toggleMicrophoneMute()`.
O `RoomService` guarda a preferência e o `PeerLink` aplica-a à faixa local
de áudio. A partida e a revanche reutilizam a mesma ligação.

## 8. Fluxo de início do jogo

```text
Host pressiona COMEÇAR
  ↓
Host entra em starting
  ↓
Host envia prepare
  ↓
Guest valida revisão e papéis
  ↓
Guest envia ack
  ↓
Host remove mailbox de signaling
  ↓
Host envia start
  ↓
Ambos entram na View correspondente ao papel
```

O `start` só é válido se corresponder à revisão e aos papéis preparados. Isto evita começar com papéis diferentes em dispositivos diferentes.

## 9. Fluxo do jogo e autoridade do defuser

### Inicialização

```text
BombPage
  ↓
GameController.start()
  ↓
BombEngine.start()
  ↓
Dart Isolate do defuser
  ↓
EngineStateReceived
  ↓
GameState
  ↓
BombPage
```

O timer não é gerido por `Timer` dentro do widget. O widget apenas apresenta o estado publicado pelo controller.

### Resolver um módulo

```text
Defuser interage com módulo
  ↓
Módulo devolve sucesso/erro
  ↓
BombPage envia SolveModuleRequested ou StrikeRequested
  ↓
GameController.dispatch → BombEngine.solveModule() ou registerStrike()
  ↓
Engine produz novo estado
  ↓
GameController atualiza GameState
  ↓
Snapshot enviado ao Manual
```

### Manual e resultados

Cada jogador vê o seu próprio nome no topo. A `ManualLibrary` ordena os
livros pelos módulos da partida, pelo anexo de ataques e pelos restantes
módulos de referência. Os gestos horizontais seguem essa mesma ordem.
`BookOpening` anima a capa e as folhas. `ManualChapter` apresenta as regras
e o desenho recebido em direto.

Ambos os papéis usam `ResultPage.show` para substituir a partida e qualquer
módulo ou terminal aberto. A página mostra o operador à esquerda e o manual
à direita, com fotografias, nomes, tempo restante e erros. `PeerSession`
transfere a ligação para a página de resultados quando é possível voltar
a jogar. As bombas do mundo dão acesso ao mapa em vez de uma revanche.

### Abandono da partida

A saída do parceiro ou a perda de ligação chega ao `GameController` como uma
mensagem `ended`. No operador, o controller pede `BombEngine.abandon()`; o
engine cancela o timer, passa ao estado terminal `abandoned` e ignora novos
inputs. O estado final regressa pelo fluxo habitual `EngineStateReceived →
GameState → BombPage`. A View apresenta a `ResultPage` com o motivo da saída,
sem decidir o estado do engine. Eventos de ligação repetidos não substituem
um resultado concluído e os snapshots deixam de ser publicados após a saída.

As estatísticas continuam a ser registadas apenas no perfil do operador.
Uma partida abandonada não conta como bomba desarmada ou explodida. No modo
mundo, a bomba é resolvida como `abandoned` e volta a ficar armada para outros
jogadores; só a saída voluntária do operador a faz explodir.
O manual mantém o diálogo de fim de sessão e regresso ao menu.

### Snapshot para o manual

```text
BombEngine
  ↓
GameController do defuser
  ↓
GameTransport / RoomService
  ↓
WebRTC DataChannel
  ↓
GameController do manual
  ↓
ManualPage
```

O manual recebe snapshots através do `GameController` em modo réplica. A
primeira versão já mostra tempo, strikes, módulos, variantes e falhas. Os
comandos específicos dos módulos ainda devem ser adicionados sem permitir que
o manual se torne autoridade do jogo.

O módulo de desenho já usa uma mensagem `drawing` separada: os strokes
normalizados são enviados com limitação de frequência e o manual atualiza o
desenho em direto. O desenho é estado de apresentação, não estado autoritário
da bomba.

## 10. Protocolos de comunicação

### Lobby protocol

As mensagens de lobby usam `RoomMessage` e incluem:

- versão;
- sessão;
- tipo;
- revisão;
- papel do host;
- indicação de papéis bloqueados.

Tipos atuais:

- `hello`;
- `state`;
- `swap`;
- `prepare`;
- `ack`;
- `start`;
- `closed`.

### Game protocol

As mensagens de jogo usam `GameMessage`, com um `scope` separado:

```json
{
  "scope": "game",
  "version": 1,
  "session": "...",
  "type": "snapshot",
  "revision": 12,
  "payload": {
    "timeLeftMs": 120000,
    "strikes": 1,
    "solvedModules": [],
    "seed": 42,
    "modules": [{"id":"gyro","type":"gyro","variant":0,"status":"pending","failureCount":0}],
    "activeHack": null,
    "status": "running"
  }
}
```

Regras importantes:

- mensagens de jogo não são aceites como mensagens de lobby;
- a sessão deve coincidir;
- a revisão não pode ser negativa;
- mensagens têm limite de tamanho;
- gameplay não é persistido no Firestore;
- snapshots são produzidos pelo defuser.

## 11. Bombas do mundo

As bombas do mundo são diferentes da bomba de uma partida.

```text
Jogador planta bomba
  ↓
BombService.plantBomb()
  ↓
Firestore bombs/{uid}_{slot}
  ↓
Outro jogador encontra bomba por geohash
  ↓
BombService.claimBomb()
  ↓
Claim lease de 10 minutos
  ↓
Lobby criada automaticamente
  ↓
Planteador/claimer joga como defuser
```

O Firestore impõe as regras de segurança de:

- máximo de três slots ativos por jogador;
- uma reclamação por lease;
- resolução apenas pelo jogador que reclamou;
- transições válidas de estado.

A distância GPS é validada no cliente, porque as Firestore Rules não têm acesso à localização física do dispositivo.

## 12. O que não deve acontecer

Evitar:

- escrever gameplay em `rooms/{code}`;
- usar Firestore como canal de tempo real para módulos;
- criar um timer independente no manual;
- decidir `defused` no widget;
- deixar `BombPage` conhecer detalhes do isolate;
- fazer o `RoomService` conter regras de strikes ou módulos;
- duplicar o estado da partida em vários `StatefulWidget`;
- confiar apenas em botões desativados para impedir transições inválidas;
- reutilizar uma sala antiga depois de uma ligação falhada.

## 13. Estado atual e dívida técnica

Já implementado:

- criação e entrada em salas;
- signaling Firestore;
- DataChannel WebRTC;
- troca de papéis;
- handshake seguro de início;
- protocolo de jogo separado;
- `BombEngine` no isolate do defuser;
- `GameState`, `GameEvent` e `GameController` com Riverpod;
- publicação de snapshots da bomba;
- resolução de bombas do mundo (uma partida abandonada pelo parceiro volta a
  armar a bomba, através de `worldOutcomeFor`);
- `GameTransport` independente do `RoomService`;
- `RoomService` dividido em `RoomSignaling`, `PeerLink` e `RoomProtocol`;
- services injetados por providers Riverpod;
- reducers puros do jogo com testes isolados (`test/game_reducer_test.dart`).

Ainda por implementar:

- comandos de jogo versionados para cada módulo;
- confirmação e deduplicação de comandos;
- testes de integração entre dois peers reais (WebRTC).

### Reconexão durante o jogo

O mailbox `rooms/{code}` é apagado no início do jogo, por isso a reconexão usa
um documento próprio, `reconnects/{session}`, cujo id é o segredo de sessão
que os dois jogadores já partilham.

- Quando o `RTCPeerConnection` passa a `disconnected` ou `failed` durante o
  jogo, o `RoomService` não termina a sessão: abre uma janela de 30 s e emite
  `linkStatus = false`.
- O anfitrião (que fez a offer original) chama `restartIce()` e escreve uma
  tentativa nova (`attempt + 1`, offer, answer e candidatos vazios). Repete a
  cada 8 s enquanto a ligação estiver em baixo.
- O convidado observa o documento durante todo o jogo e responde a cada
  tentativa nova, mesmo que do seu lado não tenha notado a quebra.
- O ICE reinicia no mesmo `RTCPeerConnection`, por isso o DataChannel (SCTP)
  sobrevive: as mensagens enviadas durante a quebra são entregues quando a
  ligação volta, e o estado do jogo continua sem ressincronização.
- Ao voltar a `connected`, emite `linkStatus = true`. Se a janela fechar sem
  recuperar, injeta `ended` com `connection_lost`, como antes.

No `GameController`, `linkStatus = false` mostra "A tentar voltar a ligar…" e
suspende o heartbeat: enquanto o transporte recupera a ligação, é a janela dele
que decide, não o limite de silêncio.

Limites: só recupera quebras de rede com as duas apps vivas. Se o processo
de um dos jogadores morrer, o motor da bomba (isolate do operador) e o
`RTCPeerConnection` perdem-se, e isso exigiria persistir o estado do jogo.
Qualquer jogador que conheça o segredo de sessão enquanto a sala está aberta
pode criar `reconnects/{session}` primeiro e bloquear a reconexão (não a
sessão); como o segredo só é visível a quem tem o código da sala, aceita-se.

## 14. Próximos passos recomendados

### Fase 1 — completar a vertical do jogo

1. ~~Criar `GameTransport` como abstração sobre o DataChannel.~~ Feito.
2. Criar comandos de input específicos de cada módulo.
3. ~~Validar revisões e ignorar snapshots antigos.~~ Feito: o manual ignora
   snapshots com revisão menor ou igual à última aplicada. O timer é publicado
   uma vez por segundo, mas módulos resolvidos, falhas e strikes são
   publicados de imediato.
4. ~~Testar o mesmo cenário em dois controllers independentes.~~ Feito em
   `test/game_two_peers_test.dart`, com um DataChannel em memória que codifica
   e valida cada mensagem.

### Fase 2 — migrar a lobby

Feito, em MVVM (`LobbyState` + `LobbyController`, sem `LobbyEvent`): a
lobby tem poucas ações, todas locais, e não precisa de reducer.

### Fase 3 — separar infraestrutura

1. ~~Extrair signaling Firebase~~ — feito em `RoomSignaling`.
2. ~~Extrair WebRTC~~ — feito em `PeerLink`.
3. Criar `RoomRepository` para compor os dois (hoje o `RoomService` faz esse papel).
4. Manter regras de domínio fora dessas implementações.

### Fase 4 — robustez

1. ~~Adicionar estados de erro e reconexão.~~ Feito: ver *Reconexão durante o jogo*.
2. ~~Definir comportamento quando o app vai para background.~~ Feito: ao
   esconder a app, o jogador envia `command: presence` (`away: true`) e o
   parceiro vê um aviso. O timer da bomba não para, porque o relógio do
   operador é a autoridade. Se a ausência durar mais do que o limite de
   silêncio, a partida termina como `connection_lost`.
3. ~~Adicionar timeout de snapshots e desconexão visível.~~ Feito: os dois
   peers enviam `ping` a cada segundo (`HeartbeatTick`). Sem mensagens do
   parceiro durante 4 s, `GameState.linkWarning` mostra um aviso nos dois
   ecrãs; aos 15 s, o controller trata a sessão como `connection_lost`, sem
   esperar que o DataChannel falhe (o que pode demorar cerca de 30 s). O
   controller conta ticks em vez de ler o relógio, para ser testável com
   tempo simulado (`test/game_heartbeat_test.dart`).
4. Testar TURN em redes que não suportam ligação direta.
5. Validar lifecycle de isolate, rota e provider em Android, iOS e web.

## 15. Regra prática para novas funcionalidades

Antes de adicionar uma funcionalidade, responder:

1. Quem é a autoridade deste estado?
2. É estado de UI, domínio ou infraestrutura?
3. Deve ser um evento, uma mensagem ou uma chamada local?
4. Quem pode alterar o estado?
5. Como se testa sem renderizar widgets?
6. O que acontece se a mensagem chegar atrasada, duplicada ou fora de ordem?

Se estas respostas estiverem claras, a funcionalidade deve encaixar naturalmente nas camadas existentes sem aumentar a responsabilidade dos widgets.

## Bússola: sensor e alinhamento

O package `precise_compass` 0.2.0 requer Flutter >=3.44.0 e Dart >=3.12.0;
o `pubspec.yaml` declara `sdk: ^3.12.0` para o erro ser explícito.

`CompassService` encapsula o package `precise_compass` e publica amostras
imutáveis com rumo magnético, precisão estimada e indicação de calibração.
Não pede localização para obter norte magnético. Android e iOS são suportados;
web e desktop apresentam o estado de sensor indisponível.

`compassHeadingProvider` gere a subscrição do sensor. `CompassController`
captura o rumo apenas enquanto o jogador mantém **MANTER PARA ALINHAR**
premido; ao soltar ou cancelar o gesto, fixa a amostra. O ponteiro e a resposta
usam essa mesma amostra, mesmo que o telemóvel se mova depois. Os providers
são `autoDispose`, libertando o sensor ao fechar o módulo.

A confirmação exige uma amostra válida e o botão de alinhamento solto.
Se o sensor indicar calibração ou uma incerteza superior à tolerância de 15°,
a confirmação fica desativada até o jogador captar uma leitura melhor.
Dispositivos sem estimativa de precisão podem usar o rumo disponível.
O resultado segue o fluxo existente do módulo para o `GameController` e o
`BombEngine`; não se transmite nem persiste o stream do sensor.

Teste num telemóvel real: abrir BÚSSOLA, manter o botão premido, rodar o
telemóvel na horizontal e soltar. Rodar novamente deve manter o ponteiro
fixo; voltar a premir permite ajustar. A calibração física (movimento em 8,
afastado de ímanes/metal) é distinta de fixar a resposta.

## Ângulo: sensor e alinhamento

`TiltService` encapsula o `sensors_plus` e calcula a rotação do telemóvel no
plano do ecrã a partir da gravidade medida pelo acelerómetro
(`atan2(-x, y)`, sentido horário, 0° = vertical em retrato). Usa-se o
acelerómetro e não a integração do giroscópio porque dá um ângulo absoluto,
sem deriva. O vetor é suavizado com um filtro passa-baixo antes de calcular o
ângulo, para a passagem 0°/360° não causar saltos. Com o telemóvel quase
deitado (gravidade no plano < 5 m/s²) não há leitura válida. Web e desktop
apresentam o estado de sensor indisponível.

`tiltProvider` e `GyroController` seguem o mesmo padrão da bússola: o ângulo
só é captado enquanto **MANTER PARA ALINHAR** está premido e fica fixado ao
soltar. A tolerância é de 10°.

## Morse: vibração

O módulo Morse usa o package `vibration` para vibrar com a duração real de
cada símbolo (ponto = 1 unidade, traço = 3 unidades), em sincronia com o LED,
para que o sinal possa ser lido sem olhar para o ecrã. Se o dispositivo não
suportar vibração, recorre a `HapticFeedback`. A vibração é cancelada ao
fechar o módulo.

## Módulos: puzzles gerados

O `variant` de cada módulo é uma seed (`0 … 2^30`), não um índice de tabela.
Cada módulo gera o puzzle a partir dela com as funções de
`core/manual_data.dart`, que também validam a resposta; o manual mostra só as
regras. Assim os puzzles não se decoram e o manual não vê a variante.

| Módulo | O operador vê | O manual tem |
|---|---|---|
| Ângulo | 4 símbolos | valores por símbolo + bónus por repetidos seguidos e extremos iguais (`solveAngle`) |
| Bússola | 4 números (1–9) | soma módulo 8 → ponto cardeal, oposto se o último > primeiro (`solveCompass`) |
| Morse | sinal (LED + vibração) | 8 palavras em pares parecidos (FIO/FIM, BOMBA/BOMBO…) → frequência |
| Símbolos | 6 símbolos coloridos (`symbolBoard`) | 5 regras por prioridade (`solveSymbols`) |
| Desenho | símbolo + 4 fios em ordem aleatória (`drawingPuzzle`) | 9 símbolos em 3 famílias quase iguais, cada um com uma regra de fio (`WireRule`) |
| Interruptores | 5 interruptores coloridos, para cima ou para baixo (`switchPuzzle`) | regras por cor, da esquerda para a direita, com exceção para cores seguidas (`solveSwitches`) |

| Sala de controlo (AR) | 8 painéis à volta, sobre a câmara, um com ALARME (`arPanelPuzzle`) | sentido pela luz do alarme, passos pela forma, +1 se a cor repetir (`solveArPanels`) |
| Detetor (AR) | BASE, visor (símbolo + 2 números) e sinal que só apita perto (`arDetectorPuzzle`) | rumo pelo símbolo + 1.º número × 10°, altura pela paridade do 2.º (`solveArDetector`) |

Cada bomba tem 5 módulos, para caber nos 5 minutos (`BombLoadout.generate`):

- 1 módulo AR (Sala de controlo ou Detetor). Obrigam a andar à volta e são
  os mais lentos, por isso nunca há dois;
- 1 de Ângulo/Bússola, que se jogam da mesma forma (sequência, conta,
  orientar o telemóvel). Fica separado do AR para não juntar módulos de
  sensores no mesmo sorteio;
- 3 dos 4 clássicos (Morse, Símbolos, Desenho, Interruptores).

No Desenho, cada ponto do traço do operador desaparece 800 ms depois de ser
desenhado, como um rasto atrás do dedo, mesmo sem o levantar
(`DrawingPad.inkFade`): só o manual vê o desenho completo. As regras de fio
podem ser por cor, por posição ou relativas a outra cor, e as duas últimas
obrigam o operador a descrever a ordem dos fios.

## Hackers

O operador é a autoridade dos ataques, tal como do timer. O `HackScheduler`
corre no heartbeat do operador: o primeiro ataque surge entre 40 e 70 s, e os
seguintes entre 50 e 90 s depois de o anterior ser travado. Há no máximo um
ataque ativo, e só enquanto a bomba está ativa (`GameState.hack`).

| Ataque | Efeito |
|---|---|
| Ecrã a piscar | o ecrã do operador fica bloqueado: um véu claro absorve todos os toques até o manual travar o ataque (`HackShield`; pulsa entre 80% e 97% de opacidade, menos de 1 vez/s, sem piscar de apagado para aceso, por causa da fotossensibilidade) |
| Manual às escuras | O manual decifra a senha com o avanço indicado e escreve `energia --repor <senha>`. |
| Comunicações bloqueadas | Ambos os microfones ficam bloqueados até o manual escrever `voz --repor`. A preferência anterior de cada jogador é preservada. |
| Sensor de som | Só o operador vê o medidor. Tem três segundos para avisar o manual antes de começar o desafio de dez segundos. |

Nos ataques resolvidos pelo terminal, o operador envia `hack` e inclui
`activeHack` nos snapshots. O terminal observa o estado mesmo quando já está
aberto. O comando para desbloquear o ecrã é `bloquear --ecra`. A resposta
`countered` tem de corresponder ao ataque em curso.

O sensor de som é local ao operador. O `PeerLink` lê `audioLevel` das
estatísticas WebRTC de áudio recebido do manual. `SilenceChallenge` converte
a amplitude em dBFS, uma medida digital relativa. O aviso começa em −30 dBFS.
Acima de −15 dBFS durante a fase ativa, o operador manda o motor explodir
a bomba. O período de preparação começa com a primeira leitura. A voz do
operador não entra diretamente no cálculo. Se faltarem leituras durante o
desafio ou o manual silenciar o microfone, a monitorização termina sem
penalização. Os testes simulam o áudio. A sensibilidade deve ser verificada
com dois telemóveis.

## Módulos AR

AR "por sensores", sem ARCore/ARKit: a câmara traseira (`camera`) é o fundo e
os objetos virtuais ficam presos a direções à volta do jogador.

- `ArPoseService` calcula para onde aponta a câmara a partir do acelerómetro e
  do magnetómetro (`arPoseFrom`): rumo e inclinação do eixo −z do telemóvel.
  Não usa o rumo da bússola porque esse é o do topo do telemóvel, instável
  com o telemóvel na vertical, que é como se joga AR. As leituras passam por
  um filtro passa-baixo.
- `ArView` torna o rumo relativo ao do momento em que o módulo abriu (a
  BASE/painel 0 fica sempre à frente), projeta os objetos com um campo de
  visão de 60° (`arProject`) e desenha uma linha do horizonte com marcas a
  cada 15°, sem números.
- Sem sensores (PC, web, testes) arrasta-se para olhar à volta; sem câmara
  (ou sem permissão) o fundo é escuro. Assim o módulo joga-se e testa-se no
  computador.
- `onPose` é entregue fora do build: a leitura pode chegar enquanto a vista
  constrói e o módulo faz `setState` com ela.

Permissões: `CAMERA` no Android (com a câmara marcada como opcional) e
`NSCameraUsageDescription` no iOS. Os testes estão em `test/ar_test.dart`.

## Releases e atualização automática

O [workflow Android](../.github/workflows/release.yml) corre em cada push
para `main`, incluindo merges, ou por execução manual nesse ramo. Usa Java 17
e Flutter 3.47.9. Executa `flutter pub get`, `flutter analyze`, `flutter test`
e os testes da seleção de versão antes de criar o APK assinado.

O [seletor de versão](../.github/scripts/release_version.py) compara a versão
do pubspec com a última tag estável. Se a versão indicada for superior,
usa-a. Caso contrário incrementa a versão de correção, por exemplo de
`v0.1.1` para `v0.1.2`. Um commit com tag estável não volta a ser publicado.
O número de execução fornece o `versionCode`. O ficheiro pubspec não muda.

**Assinatura**: o Android só instala uma atualização assinada com a mesma
chave. No CI a chave vem dos secrets `ANDROID_KEYSTORE_BASE64`,
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` e `ANDROID_KEY_PASSWORD`;
localmente pode vir de `android/key.properties` (ignorado pelo git). Sem
nenhum dos dois, o release usa a chave de debug (só para desenvolvimento).
Perder a chave obriga quem tem a app a desinstalá-la para voltar a atualizar.

**App** (`UpdateService`, `UpdateController`):

- ao abrir o menu, consulta `api.github.com/repos/LeTomarrow/CM-g03/releases/latest`
  e, se houver uma versão maior, propõe atualizar;
- em Definições → Sobre mostra a versão instalada (e o build) e permite
  procurar e instalar atualizações;
- a instalação (`ota_update`) descarrega o APK, valida o SHA-256 que o GitHub
  publica e abre o instalador do Android, que pede confirmação (e, da
  primeira vez, autorização para instalar apps desta origem).

Limites: a app não tem token, por isso **o repositório tem de ser público**
para os releases serem legíveis. No iOS uma app não se pode atualizar
sozinha (só App Store/TestFlight): aí as definições mostram só a versão.

## Pontos e prazo das bombas do mundo

`core/world_rules.dart` define o prazo padrão de três dias e as recompensas:
5 pontos para o operador que desarma, 10 para quem plantou uma bomba que
explode. `settings/world.bombLifetimeSeconds` permite reduzir o prazo de novas
bombas para testes sem recompilar; só Console/Admin SDK pode alterar esse
campo. Cada bomba guarda o prazo e um `roundId` próprios.

`BombService` resolve bomba e recibo `worldRewards/{roundId}` atomicamente.
As regras validam a transição e o valor; os recibos são imutáveis. O saldo
observado é a soma dos recibos do jogador. `WorldController` observa saldo,
configuração, bombas próprias e próximas; verifica expiração a cada cinco
segundos e pede a resolução ao service. `WorldPage` apenas apresenta saldo,
incentivos e prazo restante. Não há alteração aos pontos nos widgets.

A expiração é efetiva no prazo, mas a atribuição é processada quando um cliente
abre o radar ou tenta reutilizar um slot. Processamento à hora exata sem apps
abertas exigiria um job de backend. Ver `docs/firebase-rooms.md` para testes,
limites de confiança e atualização das regras.
