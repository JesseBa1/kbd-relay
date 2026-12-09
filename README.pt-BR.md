# kbd-relay

[中文](README.md) · [English](README.en.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · **Português**

Use o **teclado e o trackpad do seu Mac** para controlar um **PC com Windows** na mesma rede local ou na mesma tailnet do Tailscale.

Nada é instalado no Windows — só o PowerShell, que já vem com o sistema. Um duplo clique em um `.bat` e ele roda.

```
┌──────────────── Mac ────────────────┐          ┌──────────── Windows ────────────┐
│  teclado / trackpad                 │          │                                 │
│        │                            │          │                                 │
│        ▼  CGEventTap (Acessibilidade)│         │                                 │
│   kbdsend  ─── UDP de 8 bytes ──────┼─────────▶│  kbdrecv.ps1                    │
│        ▲                            │  :45789  │        │                        │
│        └──── PONG (batimento 0,5s) ─┼──────────│        ▼ SendInput (scancodes)  │
└─────────────────────────────────────┘          └─────────────────────────────────┘
     agente launchd                                  tarefa agendada (privilégios máximos)
```

## Recursos

- **Baixa latência**: ida e volta medida em **2,4 ms** na rede local; latência de tecla ponta a ponta abaixo de 5 ms
- **Zero instalação no Windows**: sem driver, sem serviço — apenas um script PowerShell
- **Scancodes físicos, não caracteres**: IME, layout de teclado e maiúsculas são tratados pelo próprio Windows
- **Os dois lados iniciam no login**: LaunchAgent no macOS, tarefa agendada no Windows
- **Recuperação automática**: sem resposta por 3 segundos, o teclado volta para o Mac, sem teclas presas
- **Retorno sonoro**: um "ping" agudo ao assumir, um "pop" grave ao devolver

---

# 1. Requisitos

> Esta é a seção mais importante. Se faltar qualquer item, não funciona.

## 1.1 Lado macOS

| Item | Requisito | Observação |
|---|---|---|
| Sistema | **macOS 13 ou superior** | Desenvolvido e validado no **macOS 15.7.9** |
| CPU | Intel ou Apple Silicon | Validado em um Mac Intel |
| Ferramentas | **Xcode Command Line Tools** | Necessário apenas para compilar: `xcode-select --install` |
| Permissão ① | **Acessibilidade** | Obrigatória para capturar eventos globais de teclado. Sem ela, alterna mas não digita |
| Permissão ② | **Rede local** (macOS 15+) | Veja a armadilha abaixo |
| Rede | Alcançar o PC com Windows | **Tailscale fortemente recomendado** |

## 1.2 Lado Windows

| Item | Requisito | Observação |
|---|---|---|
| Sistema | **Windows 10 / 11** | Validado no Windows 11 |
| PowerShell | **5.1 ou superior** | Já vem com o Windows, **nada a instalar** |
| Privilégios | **Administrador, uma vez** | Só para criar a tarefa agendada; depois não há mais UAC |
| Porta | **UDP 45789 de entrada** | O instalador adiciona a regra de firewall automaticamente |
| Energia | **Desativar suspensão / hibernação** | Um PC suspenso não recebe nada |
| Sessão | **É preciso estar logado na área de trabalho** | A tarefa dispara no logon; tela bloqueada não basta |
| Antivírus | Liberar PowerShell e UDP 45789 | Alguns suítes bloqueiam |

## 1.3 Rede

| Item | Requisito |
|---|---|
| Conectividade | Mesma rede local, **ou** a mesma tailnet do Tailscale |
| Porta | UDP **45789** |
| Latência | Medido: média 2,4 ms (mín. 1,9 / máx. 5,3); picos de 10–16 ms no Wi-Fi são inofensivos para digitação |
| Banda | 8 bytes por evento — cerca de 1 KB/s com o mouse na velocidade máxima |

## 1.4 ⚠️ A armadilha da "Rede local" no macOS 15

O macOS 15 introduziu um **interruptor de privacidade de Rede local** com um comportamento difícil de diagnosticar sozinho:

> **Um binário puro iniciado pelo launchd tem o tráfego para `192.168.x.x` bloqueado silenciosamente.**

Sintomas:

- Pressionar `⌃⌥Space` **emite som** (o atalho está sendo capturado)
- Mas o log mostra `◀ 已放回（Windows 无响应）` a cada 3 segundos
- `nettop -P -x -l 1 -p <pid>` mostra `bytes_in / bytes_out = 0`
  — **nenhum pacote saiu da máquina**
- Marcar o app em *Privacidade e Segurança › Rede local* **não resolve**; o log do sistema diz
  `Failed to find <bundle-id> in LaunchServices` / `Failed to find UUIDs`
  — ele não consegue resolver a identidade de um binário puro

**Solução adotada neste projeto: apontar o serviço em segundo plano para o endereço do Tailscale (`100.x.y.z`).**
Tráfego pela interface utun não é classificado como "rede local", então o interruptor não se aplica.
A latência é praticamente a mesma (~3 ms).

**Portanto: instalar o Tailscale nas duas máquinas e entrar na mesma conta é pré-requisito
obrigatório para a configuração padrão (em segundo plano).**

> Executar manualmente no terminal (`./run.command`) normalmente evita isso, pois a permissão
> fica atribuída ao terminal. Ainda assim, recomenda-se usar o endereço do Tailscale em tudo.

## 1.5 Checklist antes de instalar

```
Mac
[ ] Xcode Command Line Tools instalado (xcode-select -p retorna um caminho)
[ ] Tailscale instalado e logado; tailscale status lista o PC com Windows
[ ] Você sabe o IP do Tailscale do Windows (100.x.y.z)

Windows
[ ] Windows 10 / 11
[ ] "Energia e suspensão" definido como "Nunca"
[ ] Pronto para clicar em um UAC como administrador

Rede
[ ] ping <IP Tailscale do Windows> funciona a partir do Mac
[ ] A porta UDP 45789 não está ocupada por outro programa
```

---

# 2. Instalação

## Passo 1 — Windows (faça primeiro, ~2 minutos)

1. Coloque estes arquivos de `win/` em uma mesma pasta:
   `kbdrecv.ps1`, `install-autostart.bat`, `uninstall-autostart.bat`,
   `launch-hidden.vbs`, `start-receiver.bat`
2. **Dê duplo clique em `install-autostart.bat`**
3. No UAC, clique em **Sim**
4. O sucesso aparece assim:

```
Verified: receiver is listening on udp/45789

Done.
```

Ele copia o programa para `%LOCALAPPDATA%\KbdRelay\`, adiciona a regra de firewall para UDP 45789,
cria uma tarefa agendada "no logon / privilégios máximos" e a executa uma vez.

Log: `%LOCALAPPDATA%\KbdRelay\kbdrecv.log`

## Passo 2 — Mac (~2 minutos)

```bash
cd mac
./install-mac.sh 100.x.y.z        # o endereço Tailscale do Windows
```

O script compila, instala os dois LaunchAgents e informa o que ainda falta.

Na primeira execução, abra **Ajustes do Sistema › Privacidade e Segurança › Acessibilidade** e marque **kbdsend**
(se não aparecer, clique em `+` e use `⌘⇧G` para colar o caminho completo do `kbdsend`), depois rode o script novamente.

Ao ver `✅ 服务已就绪`, está pronto.

> ⚠️ **Nunca recompile depois disso.** A permissão TCC é vinculada ao binário; recompilar invalida
> e você precisa marcar a permissão de novo.

---

# 3. Uso

Pressione **`⌃⌥Space`**:

| Ação | Som | Resultado |
|---|---|---|
| Uma vez | **ping** agudo | Assume: teclado e trackpad controlam o Windows |
| De novo | **pop** grave | Devolve: o controle volta ao Mac |

Outra pista: **durante a tomada, o ponteiro do Mac não se move** (os eventos são engolidos — é intencional).

## Mapeamento de teclas

| Mac | Windows |
|---|---|
| ⌘ Command | **⊞ Win** |
| ⌥ Option | **Alt** |
| ⌃ Control | Ctrl |
| ⇧ Shift | Shift |
| Trackpad | Mouse (clique / clique direito / rolagem com dois dedos) |

Para o ⌘ funcionar como Ctrl (assim `⌘C` copia no Windows), adicione
`<string>--cmd-to-ctrl</string>` em `ProgramArguments` no
`~/Library/LaunchAgents/com.local.kbdsend.plist` e execute:

```bash
launchctl bootout   gui/$(id -u)/com.local.kbdsend
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.local.kbdsend.plist
```

## Comandos do dia a dia

```bash
tail -5 ~/Library/Logs/kbdsend.log                                              # mudanças recentes
launchctl list | grep kbdsend                                                   # está rodando?
launchctl bootout   gui/$(id -u)/com.local.kbdsend                              # parar temporariamente
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.local.kbdsend.plist  # iniciar de novo
```

---

# 4. Limitações conhecidas

| Limitação | Observação |
|---|---|
| Tailscale é necessário | O modo em segundo plano depende do endereço Tailscale; caso contrário a Rede local do macOS bloqueia |
| Sem sincronização de área de transferência | Use Deskflow / Synergy se precisar |
| Mouse apenas relativo | Não transmitimos coordenadas de tela, então o cursor não "salta" para uma posição |
| Jogos podem não funcionar | Jogos com anti-cheat ignoram `SendInput`; trabalho de escritório não é afetado |
| Estado do IME é independente | Trocar de método de entrada (chinês) é responsabilidade do Windows |
| Apenas uma sessão de usuário | Tela bloqueada e prompts de UAC não recebem entrada |

---

# 5. Solução de problemas

| Sintoma | Causa / solução |
|---|---|
| Sem linha `connected` no log do Windows | Endereço errado no Mac, ou o Windows não está escutando. Rode `./kbdsend --selftest --host <ip>` no Mac |
| **O atalho bipa mas nada é digitado** | Veja se o log do Mac alterna `▶ 已接管` / `◀ 已放回（**Windows 无响应**）`. Se sim, é a permissão de Rede local — confirme que o plist usa um endereço `100.x` |
| O atalho não faz nada | `launchctl list \| grep kbdsend`; veja no log se aparece `缺少「辅助功能」权限` |
| O macOS diz que não pode capturar teclas | Marque **kbdsend** em Acessibilidade (quando iniciado pelo launchd é esse o item, não "Terminal") |
| Sem som | Confirme que `com.local.kbdsend.sound` aparece em `launchctl list` |
| Não funciona após reiniciar o Windows | Abra o Agendador de Tarefas, ache `KbdRelay` e veja "Último resultado da execução" |
| Tudo parou após recompilar | Esperado — o TCC é vinculado ao binário; conceda Acessibilidade de novo |
| Nada logo após ligar | Espere o Tailscale conectar (ícone na barra de menus) e pressione de novo |

**Ordem de diagnóstico**:

```bash
# 1. o serviço existe
launchctl list | grep kbdsend

# 2. o processo realmente move bytes (0 significa bloqueado)
nettop -P -x -l 1 -p $(pgrep -f "kbdsend --host" | head -1)

# 3. o sistema recusou algo
log show --last 10m --style compact --info 2>/dev/null | grep -i "kbdsend"

# 4. lado Windows
#    %LOCALAPPDATA%\KbdRelay\kbdrecv.log
```

---

# 6. Desinstalação

## Mac

```bash
cd mac && ./uninstall-mac.sh
```

## Windows

Dê duplo clique em `uninstall-autostart.bat` e apague a pasta `%LOCALAPPDATA%\KbdRelay`.

---

# 7. Estrutura do repositório

```
kbd-relay/
├── mac/
│   ├── kbdsend.swift          captura, empacotamento, envio, batimento
│   ├── build.sh               compila (swiftc + assinatura ad-hoc)
│   ├── install-mac.sh         instala como agente de login de uma vez
│   ├── uninstall-mac.sh       remove tudo
│   ├── toggle-sound.sh        sons de alternância (monitora o log)
│   └── run.command            executa em primeiro plano, para depurar
├── win/
│   ├── kbdrecv.ps1            receptor: UDP → SendInput
│   ├── install-autostart.bat  cria a tarefa agendada (sem UAC ao iniciar)
│   ├── uninstall-autostart.bat
│   ├── launch-hidden.vbs      inicia sem janela de console
│   └── start-receiver.bat     executa em primeiro plano, para depurar
└── docs/
    └── protocol.md            protocolo de 8 bytes
```

## Notas de implementação

- O Mac intercepta eventos em **nível de sessão** com `CGEventTap`; durante a tomada retorna `nil`
  para engoli-los
- As teclas modificadoras são deduzidas por mudança de bits em `flags` (mais resistente do que
  alternar por tecla); modificadoras já pressionadas no momento da troca têm o key-up liberado,
  para o Mac não ficar com Ctrl/Option presos
- O Windows injeta com `SendInput` + **`KEYEVENTF_SCANCODE`**, mantendo `wVk` em 0
- O event tap se reativa sozinho se o sistema o desativar por timeout
- O Mac envia PING a cada 0,5 s e o Windows responde PONG; 3 s sem PONG devolvem o controle

Veja [`docs/protocol.md`](docs/protocol.md) para o formato.

---

# 8. Contribuidores

| | Contribuição |
|---|---|
| **JesseBa1** | Requisitos, validação em máquina real (macOS 15.7.9 / Windows 11), publicação |
| **DeepSeek v4.1** | Colaboração em código |
| **Qwen Code** | Colaboração em código |

---

# 9. Licença

[MIT](LICENSE)
