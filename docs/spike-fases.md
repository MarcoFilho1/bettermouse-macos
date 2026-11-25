# Spike: fases da rolagem

Este spike é descartável. Ele responde a uma pergunta: rolagem "contínua sem fase" causa o bug da tela que volta?

## O que o spike faz

- Abre um event tap de sessão para `scrollWheel` e `leftMouseDown`.
- Troca cada passo discreto da roda por 12 eventos de 100/12 px em cerca de 150 ms.
- Marca os eventos próprios com `eventSourceUserData = 0x424D` e ignora esses eventos no tap.
- Modo `nophase`: `continuous = 1`, sem `scrollPhase` e sem `momentumPhase`. Igual ao LinearMouse com bouncing desligado.
- Modo `phased`: `began` no 1.º evento, `changed` nos seguintes, `ended` com delta 0 no fim.
- No modo `phased`, se você clicar com a animação viva, o spike envia `ended` antes e só depois devolve o clique.
- Os eventos de gesto auxiliares (companion) NÃO foram implementados. Só há eventos de rolagem com fase.
- Auxílio de depuração: no máximo 1 vez por segundo, o spike imprime o delta de linha Y do passo da roda e `isDirectionInvertedFromDevice`.

## Antes de começar

1. Feche o LinearMouse: ícone na barra de menus, depois Quit.
2. Abra o Terminal. Não use `sudo`.
3. Se o spike disser que não abriu o tap, dê Acessibilidade ao Terminal (Ajustes, Privacidade e Segurança, Acessibilidade). Rode de novo.

## Comandos

Compile uma vez:

```
cd ~/Desktop/things/bettermouse-macos
swift build --product spike-phases
```

Rode o modo sem fase (padrão: 120 s; mude com `--seconds N`):

```
.build/debug/spike-phases --mode nophase --seconds 120
```

Rode o modo com fase:

```
.build/debug/spike-phases --mode phased --seconds 120
```

Ctrl+C encerra o spike.

## Procedimento (20 cliques no WhatsApp)

Faça o procedimento uma vez para cada modo.

1. Rode o spike no modo desejado.
2. Abra o WhatsApp numa conversa longa.
3. Role a roda do mouse.
4. Durante a animação da rolagem, clique numa mensagem.
5. Repita os passos 3 e 4 até somar 20 cliques.
6. Conte quantas vezes a tela voltou para trás.
7. Conte quantos cliques se perderam (o clique não abriu a mensagem).
8. Anote outros efeitos, como mola nas bordas (início e fim da conversa).
9. Encerre o spike com Ctrl+C.

## O que olhar na saída do terminal

- `lineDeltaY`: o sinal mostra a direção do passo da roda.
- `isDirectionInvertedFromDevice`: mostra se a rolagem natural está ativa. As próximas tarefas usam esse valor.

## Depois do teste

1. Confirme que o spike parou (`pgrep spike-phases` não mostra nada).
2. Abra o LinearMouse de novo.
3. Se `phased` não zerar o bug, pare e fale com o Marco. Se aparecer mola nas bordas em `phased`, anote: a Tarefa 5 trata disso.

## Resultados

| modo | vezes que a tela voltou | cliques perdidos | observações |
|------|-------------------------|------------------|-------------|
| nophase |  |  |  |
| phased |  |  |  |
