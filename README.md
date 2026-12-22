# What Did You Press?

Jogo cooperativo para dois jogadores, desenvolvido em Flutter pelo grupo CM-g03. O **operador** vê a bomba e usa os sensores do telemóvel. O **manual** consulta os livros de instruções e explica o que fazer pelo chat de voz. A equipa tem cinco minutos para desarmar a bomba. Ao terceiro erro, a bomba explode.

[Descarregar o APK Android](https://github.com/LeTomarrow/CM-g03/releases/latest) · [Arquitetura](docs/architecture.md) · [Configurar Firebase](docs/firebase-setup.md) · [Protocolo de salas](docs/firebase-rooms.md)

## Jogar

1. Em cada telemóvel, escolhe um nome e, se quiseres, uma fotografia de perfil.
2. Em **Jogar**, cria uma sala. O segundo jogador entra com o código de seis algarismos ou lê o código QR.
3. Autoriza o microfone. Confirma os nomes e papéis na sala. Podes silenciar o microfone no topo do ecrã e trocar os papéis antes de começar.
4. O anfitrião inicia a partida. O operador abre um módulo e descreve o que vê. O manual abre o livro correspondente. No módulo de desenho, o traço aparece em direto no manual.
5. No fim, os dois veem as fotografias lado a lado, o tempo restante e os erros. Se a ligação continuar ativa, podem voltar à sala para outra partida.

Há oito tipos de módulo, incluindo ângulo, bússola, Morse, símbolos, desenho, interruptores e dois desafios com câmara. Os ataques podem bloquear o operador, apagar o manual ou interromper a voz. No desafio de silêncio, **só o operador vê o aviso** e tem três segundos para pedir ao parceiro que fique em silêncio durante dez segundos.

### Modo mundo

Usa o radar para plantar bombas ou encontrar uma bomba próxima. Quem a reclama joga como operador e convida um parceiro para o manual. O operador recebe **5 pontos** se a desarmar. Se explodir, quem a plantou recebe **10 pontos**. O prazo predefinido é de três dias. A partida termina com a opção de voltar ao mapa.

## Executar em Android

Usa o SDK Flutter e as ferramentas Android. A integração contínua usa Flutter 3.47.9 e Java 17. Para testar uma partida completa, usa dois dispositivos com identidades distintas, acesso à rede e permissões de microfone. A câmara e a localização são necessárias nas funcionalidades que as utilizam.

A partir da raiz do repositório, executa os comandos seguintes. Substitui `DEVICE_ID` pelo identificador apresentado em `flutter devices`.

```bash
cd what_did_you_press
flutter doctor
flutter pub get
flutter devices
flutter run -d DEVICE_ID
```

**Por predefinição a aplicação usa o projeto Firebase real.** Para testar com dados locais, segue o [guia dos emuladores](docs/firebase-setup.md) e passa `--dart-define=USE_FIREBASE_EMULATORS=true` aos dois clientes.

### Pré-visualizações num só dispositivo

Dentro de `what_did_you_press/`, escolhe um dos comandos. Estes ecrãs dispensam uma sala. Os níveis de áudio são simulados.

| Ecrã | Comando |
|---|---|
| Livros do manual | `flutter run -d DEVICE_ID -t tool/manual_preview.dart` |
| Operador com o sensor de som | `flutter run -d DEVICE_ID -t tool/voice_preview.dart` |
| Manual com a voz bloqueada | `flutter run -d DEVICE_ID -t tool/voice_preview.dart --dart-define=MANUAL=true` |
| Medidor de som com controlo deslizante | `flutter run -d DEVICE_ID -t tool/sound_meter_preview.dart` |

Para testar a recuperação da voz, abre o terminal do manual e escreve `voz --repor`.

## Desenvolvimento

- **Flutter e Riverpod** gerem a interface e o estado. A aplicação usa MVVM no lobby, perfil e radar, e um fluxo MVI durante a partida.
- **Dart Isolate** executa o motor da bomba no dispositivo do operador. O manual recebe o estado da partida.
- **WebRTC** transporta a voz, os perfis e as mensagens de jogo. O Firebase trata da autenticação anónima, da sinalização e dos dados persistentes do mundo.
- **SharedPreferences** guarda localmente o perfil, as estatísticas e as definições.

Executa `flutter analyze` e `flutter test` dentro de `what_did_you_press/`. Os testes com dois jogadores simulados não validam a ligação WebRTC, os sensores nem a sensibilidade dos microfones em dispositivos reais.

## Publicação

O [workflow Android](.github/workflows/release.yml) é acionado por um push para `main`, incluindo o merge de um PR, ou por execução manual em `main`. Valida o código, escolhe a versão e publica um APK assinado. A versão de correção avança automaticamente. Consulta os [detalhes de publicação](docs/architecture.md#releases-e-atualização-automática).
