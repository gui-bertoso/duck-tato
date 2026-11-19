# Brotato Bot — Automação e Auto-Achievement

Um bot autônomo completo para **Brotato** (testado na versão 1.1.15.4 e Godot 3.5), projetado para jogar partidas, tomar decisões de loja/builds, desviar de projéteis e cumprir conquistas da Steam de forma automática.

Disponível como **Mod da Oficina Steam (ModLoader)** ou como **Launcher multi-instâncias no Linux**.

---

## 🎮 Funcionalidades

- **Menu de Controle no Jogo (`F6`):** Escolha de personagem, dificuldade (Perigo 0 a 5, Pesadelo), velocidade da simulação e objetivo.
- **Campanha Automática (*Pursue pending achievements*):** O bot detecta automaticamente conquistas pendentes na Steam, escolhe o personagem adequado e avança de objetivo em objetivo até platinar o jogo.
- **Sincronização Steam ↔ Jogo:** Detecta conquistas já obtidas na Steam e sincroniza as recompensas (personagens e itens desbloqueados) no save local automaticamente.
- **Velocidade Acelerada (0.5× a 30×):** Ajuste a velocidade da simulação em tempo real para vencer runs em menos de um minuto.
- **Visão de Desenvolvedor / Diagnóstico (`F7`):** Exibe previsões de colisão, raios de perigo, candidatos de movimento do planejador vetorial e métricas de desempenho.
- **Pausa Rápida (`F8`):** Interrompe e retoma o controle do bot instantaneamente.
- **Launcher Linux Multi-Janelas (`launch.py`):** Permite rodar até 4 instâncias simultâneas do jogo em paralelo com saves isolados e coordenação de objetivos.

---

## 🚀 Como Usar

### Opção 1: Como Mod da Oficina Steam (ModLoader)
1. Execute `python3 build_workshop.py` para gerar o pacote em `dist/Patolizo-BrotatoBot-0.1.0.zip`.
2. Coloque o `.zip` na pasta de mods do Brotato ou na sua pasta da Oficina Steam (`~/.local/share/Steam/steamapps/workshop/content/1942280/<id>/`).
3. Abra o jogo normalmente pela Steam.
4. Pressione **F6** para abrir o menu do bot, marque **"Pursue pending achievements"** e clique em **Start run**.

### Opção 2: Pelo Launcher Independente no Linux
Com a Steam aberta, basta executar:
```bash
./Abrir-Bot.sh
```
Ou via terminal com opções customizadas:
```bash
python3 launch.py --campaign --autostart --speed 20.0
```

Para rodar múltiplas instâncias simultâneas:
```bash
python3 launch.py --instances 4 --campaign --autostart
```

---

## 🛠️ Atalhos no Jogo

| Tecla | Ação |
|---|---|
| **F6** | Abre / fecha o menu de controle do bot |
| **F7** | Alterna o painel de diagnóstico e visualização vetorial em tempo real |
| **F8** | Pausa ou retoma o bot durante a partida |

---

## 📁 Estrutura do Repositório

- `bot.gd`: Lógica principal do bot, gerenciamento de estado, compras na loja e escolhas de melhoria.
- `planner.gd`: Planejador vetorial de movimentação contínua (evasão de ameaças e perseguição de objetivos).
- `movement.gd`: Atuador de movimentação que injeta as direções no jogador.
- `objectives.gd`: Catálogo de condições de conquistas e estratégias dedicadas.
- `ui.gd`: Interface gráfica integrada aos menus do Brotato.
- `developer.gd`, `debug_world.gd`, `debug_chart.gd`: Painel e ferramentas de depuração em tempo real.
- `launch.py`: Orquestrador de processos independentes no Linux.
- `coordinate.py`: Coordenação de objetivos entre múltiplas janelas.
- `build_workshop.py`: Empacotador para publicação no formato compatível com ModLoader/Workshop.

---

Para documentação em inglês, consulte o [README.md](README.md).
