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

# Requisitos

> Esta é a seção mais importante. Se faltar qualquer item, não funciona.

## Lado macOS

| Item | Requisito | Observação |
|---|---|---|
| Sistema | **macOS 13 ou superior** | Desenvolvido e validado no **macOS 15.7.9** |
| CPU | Intel ou Apple Silicon | Validado em um Mac Intel |
| Ferramentas | **Xcode Command Line Tools** | Necessário apenas para compilar: `xcode-select --install` |
| Permissão ① | **Acessibilidade** | Obrigatória para capturar eventos globais de teclado. Sem ela, alterna mas não digita |
| Permissão ② | **Rede local** (macOS 15+) | Veja a armadilha abaixo |
| Rede | Alcançar o PC com Windows | **Tailscale obrigatório** — [download](https://tailscale.com/download) |

## Lado Windows

| Item | Requisito | Observação |
|---|---|---|
| Sistema | **Windows 10 / 11** | Validado no Windows 11 |
| PowerShell | **5.1 ou superior** | Já vem com o Windows, **nada a instalar** |
| Privilégios | **Administrador, uma vez** | Só para criar a tarefa agendada; depois não há mais UAC |
| Porta | **UDP 45789 de entrada** | O instalador adiciona a regra de firewall automaticamente |
| Energia | **Desativar suspensão / hibernação** | Um PC suspenso não recebe nada |
| Sessão | **É preciso estar logado na área de trabalho** | A tarefa dispara no logon; tela bloqueada não basta |
| Antivírus | Liberar PowerShell e UDP 45789 | Alguns suítes bloqueiam |

## Rede

| Item | Requisito |
|---|---|
| Conectividade | Mesma rede local, **ou** a mesma tailnet do Tailscale |
| Porta | UDP **45789** |
| Latência | Medido: média 2,4 ms (mín. 1,9 / máx. 5,3); picos de 10–16 ms no Wi-Fi são inofensivos para digitação |
| Banda | 8 bytes por evento — cerca de 1 KB/s com o mouse na velocidade máxima |

## ⚠️ A armadilha da "Rede local" no macOS 15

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

## Checklist antes de instalar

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

# Instalação

Dois caminhos — **o primeiro é o recomendado**:

| Caminho | Para quem | O que você faz |
|---|---|---|
| **Deixar um agente de IA fazer** | Você já usa Claude Code / Codex / Qwen Code no Mac | Quase nada |
| **Manual** | Você quer controlar cada passo | Cerca de 10 minutos |

---

## Resumo: entregue ao agente de IA no Mac

Só existe um pré-requisito: **as duas máquinas com o Tailscale instalado e logadas na mesma conta** ([download](https://tailscale.com/download)).

Copie o bloco abaixo inteiro para o agente de IA que roda no seu Mac:

```text
Instale https://github.com/JesseBa1/kbd-relay neste Mac e conclua toda a preparação:

1. Instale o Xcode Command Line Tools se faltar: xcode-select --install
2. Clone o repositório e entre em mac/
3. Rode tailscale status e encontre o endereço 100.x.y.z da minha máquina Windows
4. Rode ./install-mac.sh <esse endereço>
5. Se avisar que falta a permissão de Acessibilidade: diga exatamente onde clicar,
   espere eu conceder e rode de novo
6. Compacte os 6 arquivos de win/ em um zip e envie para essa máquina Windows com tailscale file cp
   (use o nome do dispositivo que aparece em tailscale status)
7. No fim, informe: o lado Mac está pronto e em qual pasta os arquivos chegaram no Windows
```

Quando o agente terminar, restam só três passos no Windows:
**extrair o zip → duplo clique em `install-autostart.bat` → Sim**.
Depois pressione `⌃⌥Space` no Mac e pronto.

---

## Instalar o Tailscale nas duas máquinas

Página oficial de download: **https://tailscale.com/download**

| Máquina | Baixar | Pronto quando |
|---|---|---|
| **Mac** | versão macOS (`.pkg`) | Duplo clique, instalar, o ícone do Tailscale aparece na barra de menus, entrar com Google / Microsoft / e-mail |
| **Windows** | versão Windows (`.exe`) | Duplo clique, instalar, **entrar com a mesma conta** |

Verifique no Mac:

```bash
tailscale status
```

Se a máquina Windows aparecer (algum nome de host), está certo.
**Anote o endereço `100.x.y.z` no início dessa linha** — você vai precisar dele nos próximos passos.

> **Por que é obrigatório**: o interruptor "Rede local" do macOS 15 bloqueia processos em segundo plano
> de alcançar `192.168.x.x`, enquanto o endereço `100.x` do Tailscale não é afetado.
> Veja a seção "Requisitos" para os detalhes.

---

## Instalar o lado Windows

1. Abra a página de releases: **https://github.com/JesseBa1/kbd-relay/releases/latest**
2. Baixe **`kbd-relay-win.zip`**
3. Leve o zip para o Windows (transferência de arquivos do WeChat, pendrive, pasta compartilhada — qualquer coisa)
4. No Windows, **clique com o botão direito no zip → Extrair Tudo**
5. Abra a pasta extraída e **dê duplo clique em `install-autostart.bat`**
6. No UAC, clique em **Sim**
7. O sucesso aparece assim:

```
Verified: receiver is listening on udp/45789

Done.
```

É só isso no Windows: ele inicia em todo logon, sem UAC e sem janela de console.

---

## Preparar o Mac (uma vez só)

### Instalar o Xcode Command Line Tools

1. Pressione `⌘Espaço`, digite **Terminal** e pressione Enter
2. Cole isto e pressione Enter:

```bash
xcode-select --install
```

3. Clique em **Instalar** na janela e espere alguns minutos
4. Verifique — isto deve imprimir um caminho:

```bash
xcode-select -p
```

### Baixar o projeto

**Opção A (recomendada, poucos cliques)**

1. Abra **https://github.com/JesseBa1/kbd-relay**
2. Clique no botão verde **Code** → **Download ZIP**
3. Dê duplo clique no zip baixado; ele é extraído na pasta Downloads

**Opção B (se você usa git)**

```bash
git clone https://github.com/JesseBa1/kbd-relay.git
```

### Executar o instalador

1. No Terminal, entre na pasta `mac`. **Jeito mais fácil**: digite `cd ` (com um espaço no final),
   depois **arraste a pasta `mac` para dentro da janela do Terminal** — o caminho se completa sozinho — pressione Enter
2. Cole isto, trocando `100.x.y.z` pelo endereço anotado na etapa do Tailscale:

```bash
./install-mac.sh 100.x.y.z
```

3. Se aparecer `Permission denied`, rode isto uma vez e tente de novo:

```bash
chmod +x install-mac.sh build.sh run.command toggle-sound.sh uninstall-mac.sh
```

---

## Conceder a permissão de Acessibilidade (sem ela nada é capturado)

1. O script avisa que falta a permissão. Abra **Ajustes do Sistema › Privacidade e Segurança › Acessibilidade**
2. Encontre **kbdsend** na lista e ligue a chave (pede senha ou Touch ID)
3. **Não está na lista?** Clique em `+`, pressione `⌘⇧G`, cole o caminho completo do `kbdsend` mostrado pelo script e clique em Abrir
4. De volta ao Terminal, **rode o instalador novamente**:

```bash
./install-mac.sh 100.x.y.z
```

Ao ver `✅ 服务已就绪`, está pronto.

> ⚠️ **Não rode `build.sh` depois disso.** A permissão de Acessibilidade está vinculada ao binário;
> recompilar invalida e você precisa marcar de novo.

---

## Depois de instalar

```bash
launchctl list | grep kbdsend
```

Você deve ver `com.local.kbdsend` e `com.local.kbdsend.sound`.
Depois pressione **`⌃⌥Space`** no Mac para assumir o Windows.


# Uso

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

# Limitações conhecidas

| Limitação | Observação |
|---|---|
| Tailscale é necessário | O modo em segundo plano depende do endereço Tailscale; caso contrário a Rede local do macOS bloqueia |
| Sem sincronização de área de transferência | Use Deskflow / Synergy se precisar |
| Mouse apenas relativo | Não transmitimos coordenadas de tela, então o cursor não "salta" para uma posição |
| Jogos podem não funcionar | Jogos com anti-cheat ignoram `SendInput`; trabalho de escritório não é afetado |
| Estado do IME é independente | Trocar de método de entrada (chinês) é responsabilidade do Windows |
| Apenas uma sessão de usuário | Tela bloqueada e prompts de UAC não recebem entrada |
| Gestos bloqueados durante a tomada | Pinça, rotação e deslize com três dedos não vão nem para o Mac nem para o Windows |

---

# Solução de problemas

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

# Desinstalação

## Mac

```bash
cd mac && ./uninstall-mac.sh
```

## Windows

Dê duplo clique em `uninstall-autostart.bat` e apague a pasta `%LOCALAPPDATA%\KbdRelay`.

---

# Estrutura do repositório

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

# Contribuidores

| | Contribuição |
|---|---|
| **JesseBa1** | Requisitos, validação em máquina real (macOS 15.7.9 / Windows 11), publicação |
| **DeepSeek v4.1** | Colaboração em código |
| **Qwen Code** | Colaboração em código |

---

# Licença

[MIT](LICENSE)
