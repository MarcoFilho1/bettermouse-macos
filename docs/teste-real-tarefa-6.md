# Teste real da Tarefa 6 (motor de rolagem)

Este teste confere duas coisas no Mac real:

- O clique durante a rolagem no WhatsApp não faz a tela voltar e não se perde.
- Um passo da roda anda a mesma distância em todos os apps.

## 1. Preparar

ATENÇÃO: dois programas no mesmo evento dão resultado falso. Feche o LinearMouse antes de abrir o BetterMouse.

1. Clique no ícone do LinearMouse na barra de menus e escolha "Quit".
2. Abra `build/BetterMouse.app` (dois cliques no Finder).
3. Se o macOS pedir Acessibilidade, abra Ajustes do Sistema → Privacidade e Segurança → Acessibilidade.
4. Ligue a chave do BetterMouse.
5. Se você ligou a chave agora, saia do BetterMouse e abra o app de novo.
6. Confirme que o ícone de mouse aparece na barra de menus.
7. Role uma página no Safari. Confirme que a rolagem fica suave.

## 2. Teste do clique no WhatsApp (20 vezes)

Os testes automáticos não provam a ordem real dos eventos no macOS. Só este teste prova que o fim da rolagem chega ao WhatsApp antes do clique.

1. Abra uma conversa longa no WhatsApp.
2. Gire a roda um passo e clique numa mensagem durante a animação.
3. Observe a tela logo depois do clique.
4. Repita o passo 2 e o passo 3 até completar 20 vezes.
5. Faça 5 das 20 vezes com vários passos rápidos da roda antes do clique.
6. Faça 5 das 20 vezes com o clique logo junto do passo da roda, o mais rápido possível. Confirme que a página não anda depois do clique.
7. Anote cada vez que a tela voltar ou que o clique não funcionar.

## 3. Teste da rolagem com botão segurado

1. Segure o botão esquerdo sobre um texto no Safari.
2. Gire a roda enquanto segura o botão.
3. Confirme que a página rola e que a seleção cresce.

## 4. Teste da distância

1. Abra uma página longa em cada app: Safari, Chrome, WhatsApp, Finder, Terminal e VS Code.
2. Coloque uma régua de tela (ou uma linha de texto) como referência.
3. Gire a roda um passo para baixo.
4. Meça quanto a página andou.
5. Gire a roda um passo para cima e confirme que a página volta ao mesmo lugar.
6. Repita os passos 3 a 5 em cada app.

## 5. O que anotar

- A tela volta depois do clique.
- Um clique se perde (não seleciona, não abre).
- A página dá um pulo ou um "quique" no topo ou no fim.
- A direção fica errada (roda para você deve descer a página, como no Windows).
- A distância de um passo muda de um app para outro.

## 6. Sair e voltar ao LinearMouse

1. Clique no ícone de mouse do BetterMouse na barra de menus.
2. Escolha "Sair do BetterMouse".
3. Abra o LinearMouse de novo (Aplicativos → LinearMouse).
4. Confirme que a rolagem do LinearMouse voltou.

## 7. Resultados

| App | Cliques com tela voltando (de 20) | Cliques perdidos | Distância de 1 passo | Quique nas bordas | Direção certa |
|---|---|---|---|---|---|
| WhatsApp | | | | | |
| Safari | — | — | | | |
| Chrome | — | — | | | |
| Finder | — | — | | | |
| Terminal | — | — | | | |
| VS Code | — | — | | | |

Rolagem com botão segurado (Safari): ____

Observações:
