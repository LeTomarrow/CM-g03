# What Did You Press? · Flutter

Esta pasta contém a aplicação. O [README do projeto](../README.md) explica como jogar, configurar o ambiente e abrir as pré-visualizações sem um segundo dispositivo.

```bash
flutter pub get
flutter analyze
flutter test
```

| Diretório | Responsabilidade |
|---|---|
| [lib/core](lib/core) | Modelos partilhados, regras, tema e componentes visuais |
| [lib/features](lib/features) | Ecrãs, controladores e estado de cada funcionalidade |
| [lib/services](lib/services) | Firebase, WebRTC, sensores, notificações e atualizações |
| [tool](tool) | Pré-visualizações do manual e dos ataques de voz |
| [test](test) | Testes de lógica, widgets e partidas simuladas |

Antes de executar a aplicação, confirma o ambiente. O ponto de entrada [lib/main.dart](lib/main.dart) usa Firebase real por predefinição. Consulta o [guia de configuração](../docs/firebase-setup.md) para usar os emuladores.
