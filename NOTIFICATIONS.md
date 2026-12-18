# Cue Studio — Notificações e descoberta de ferramentas

Como o Cue chama o criador de volta para terminar um trabalho de verdade e conhecer ferramentas que ele ainda não usou. Só **notificações
locais** (`UserNotifications`): nada de servidor, push, APNs, chave de API ou SDK novo. Leia com `ARCHITECTURE.md`, `SHARING.md` (o que
"compartilhado" e "postado" significam) e `DESIGN_PROJECT.md` §27 (as telas).

Toda notificação tem um motivo real, um benefício claro, uma ação e um destino específico. Nada de culpa, urgência falsa, "sentimos sua
falta", comentário sobre aparência ou promessa de views e seguidores.

## 1. Onde está o código

| Parte | Onde |
|---|---|
| Valores (categoria, campanha, destino, payload, lembrete, rotina, estado…) | `Models/Notifications/` |
| Regras puras: `ProjectCampaigns`, `NotificationPlanner`, `NotificationPolicy`, `PlanningContext` | `Managers/Notifications/Planning/` |
| Descoberta: `FeatureCatalog` (dados), `DiscoveryRules`, `FeatureAdoption`, `FeatureID+Copy`, `WhatsNewCatalog` | `Managers/Notifications/Discovery/` |
| Serviço: `NotificationService` (+`Reconcile`, `+Plan`, `+Reminders`, `+Discovery`, `+Opening`, `+Invite`, `+Metrics`) | `Managers/Notifications/` |
| Fatos lidos do app: `AppNotificationFacts` (atrás de `NotificationFactsSource`) | `Managers/Notifications/` |
| Sistema: `NotificationCenterClient` → `SystemNotificationCenter`; `NotificationCenterDelegate`; `NotificationRouter` | `Managers/Notifications/Center/` |
| Textos: `NotificationCopy`, `FeatureID+Copy`, `FeatureIntro.Note.text` | idem |
| Navegação: `NotificationNavigator`; gatilhos: `NotificationTriggers` | `Screens/Main/Support/` |
| Telas: Settings › Notifications (com `NotificationPermissionRow`), `ReminderSheet`, `FeatureIntroSheet`, `NotificationInviteSheet`, menu "Post later" | `Screens/Settings/Notifications/`, `Screens/Shared/{Reminders,Discovery,Notifications}/`, `ShareQueueStep` |

O serviço é criado em `AppServices.makeNotifications` e injetado no ambiente; o delegate do sistema é registrado em `CueStudioApp.init`, antes do
fim do lançamento, para um toque que abriu o app chegar.

## 2. Campanhas

Prioridade 1 é a primeira. "Automática" = o Cue decide a hora, sob os limites (§6).

| Campanha (`NotificationCampaign`) | Categoria | Prior. | Elegibilidade (estado real) | Espera | Destino | Texto (chaves) |
|---|---|---|---|---|---|---|
| `reminder` | My reminders | 1 | O criador escolheu Tonight / Tomorrow / data e hora (script, take, ou rede deixada para depois) | a hora escolhida | script → página; take → Takes, na metade do vídeo, que vem à vista e acende por um momento (DESIGN_PROJECT §6.2; um lembrete já entregue por um build anterior ainda abre a revisão); rede → passo da fila daquela rede | "Back to your script" / "Back to %@", "Back to your take", "Time for %@" + corpo; o de uma take de vídeo em partes diz "Back to your video" / "Your parts are ready to put together.", e, com palavras do roteiro ainda por gravar (uma parte só também), as do `partsToRecord`: "Record what’s left of your video" / "Your parts are safe in Takes. Pick up where you stopped." |
| `exportReady` | Continue my projects | 2 | Uma exportação terminou com o app fora da tela | imediata (1 s) | revisão da take | "Your video is ready" / "Saved to Photos. Share it from Cue and light up a new star." |
| `incompleteSharing` | Continue my projects | 3 | Uma `ShareQueue` com redes `pending` ou `later` | 24 h desde `ShareQueue.updatedAt` | próximo passo da fila (`.continueQueue` / `.postLater(rede)`) | "Next stop: %@" / "Your video is ready for the platforms you picked. Tap for the next one." |
| `firstRecording` | Continue my projects | 4 | O primeiro script pronto (READY) e nenhuma take no app | 48 h | página do script (botão Record; nada liga a câmera) | "Your first script is ready to read" / "Read it on the teleprompter and record. Your first star is one take away." |
| `readyToRecord` | Continue my projects | 4 | Script READY sem take (o criador já gravou antes) | 48 h | página do script | "Ready to say out loud" / "Your script is written. All it needs now is your voice." |
| `unfinishedScript` | Continue my projects | 4 | Rascunho com ≥ 8 palavras (`meaningfulWords`) | 72 h desde `updatedAt` | página do script, editando | "Your script has a beginning" / "The first lines are written. Open it and see where they go next." |
| `recordingToFinish` | Continue my projects | 4 | Take(s) com trabalho restante (estágio ≠ shared) e nada exportado | 48 h desde a gravação | estágio edit → Quick edit; senão revisão | "Your take is safe in Takes" / "Add captions or a trim, or share it just as it is." |
| `recordingToFinish` · partes separadas | Continue my projects | 4 | Um vídeo em partes ainda não juntado (`TakeFact.partsApart`), sem edição aberta, e nada do roteiro por gravar | 48 h desde a última parte | revisão da parte mais nova (Edit video · N parts) | "Your %lld parts are safe in Takes" / "Put them together in one tap, then share." |
| `recordingToFinish` · partes por gravar | Continue my projects | 4 | Um vídeo em partes ainda não juntado (uma parte só parada no meio do roteiro também, `TakeParts.lonePart`) com trechos do roteiro que nenhuma parte diz (`TakeFact.partsToRecord`) | 48 h desde a última parte | revisão da parte mais nova (Next part grava o que falta) | "Record what’s left of your video" / "Your parts are safe in Takes. Pick up where you stopped." |
| `savedIdea` | Continue my projects | 4 | A nota mais antiga do Logbook ainda esperando | 7 dias | Logbook, com a nota em destaque | "An idea from your Logbook" / "You caught it for later. See if it’s ready to become a script." |
| `returnAfterInactivity` | Continue my projects | 4 | Sempre planejada: 7 e 21 dias após a última atividade, sobre o melhor projeto real (ou "+") | 7 d e 21 d | o do projeto, ou "+" | os do projeto, ou "Room for one more star" |
| `routine` | My creation routine | 5 | O criador escolheu dias e hora | semanal, repetida | o próximo passo decidido no toque (`.nextAction`) | "It’s your creation time" / "You set this time to create. Cue opens on your next step." |
| `feature` | Discover tools and ideas | 6 | `FeatureCatalog` (§4) | 24 h após a última atividade | a introdução da ferramenta, depois a ferramenta | `FeatureID.notificationTitle` / `.notificationBody` |
| `availableIdea` | Discover tools and ideas | 6 | Uma ideia do modelo guardada e ainda não vista (`IdeaSuggestionService.unseenModelIdeas`) | 24 h | a ideia no campo do dock (`IdeaKey`), nada é escrito | "A fresh idea for your next video" / "Cue has an idea about %@ for you. Nothing is written until you pick it." (tema só com títulos permitidos e só nome do Cue) |
| `yearInReview` | What’s new in Cue | 7 | O Year in Review está pronto (regras do universo: 3+ vídeos, a partir de 1º de dezembro), uma vez por ano | imediata | Your universe com a história aberta | "Your year in review is here" / "Every star you lit this year, in one story to watch and share." |
| `whatsNew` | What’s new in Cue | 7 | Uma entrada de `WhatsNewCatalog` da versão instalada, só para quem **atualizou** | 24 h | o destino da entrada | "Something new in Cue" / … |

**Um passo por projeto:** um script e suas takes são um projeto (`ProjectKey`); vale o passo mais adiantado (fila > takes > pronto > rascunho).
**Registros de demonstração:** em produção não existem; os de exemplo só existem com `-uiTestSeedSamples` (Debug).

## 3. Consentimento e permissão

- **Categorias** (Settings › Notifications, redesenho de 22/10/2026): a página mostra **três interruptores** (`NotificationGroup`): *Help me finish
  what I start* (`projects`), *Tools and news* (`discovery` + `whatsNew`) e *Remind me to create* (`routine`). *My reminders* não é mais escolha: os
  lembretes que o criador marca **sempre** chegam (`NotificationState.isOn(.reminders)` é sempre verdadeiro). Antes do iOS deixar, *projects* e
  *routine* começam ligadas e **Tools and news desligada**, e a rotina só toca depois que o criador a liga (seus dias e hora ficam à vista na linha do
  interruptor). O **sim do iOS liga só o que foi tocado** (decisão do dono, 30/10/2026; `allow(turningOn:)`): o interruptor da permissão não liga nenhuma
  categoria; um interruptor de baixo tocado antes da pergunta liga só ele. O convite e os lembretes pedem a permissão sem ligar ferramentas e novidades.
  O consentimento de descoberta é **só das notificações**: as introduções dentro do app não dependem dele (cada uma tem Not now, 30 dias, no máximo 2 em
  90 dias, e "Don’t suggest this", que Settings › Personalize › Hidden suggestions desfaz com `suggestAgain`).
- **Permissão do iOS é separada** e nunca é consentimento para promoções. O Cue **não pede no lançamento**: pede ao criar o primeiro lembrete, ao
  ligar uma categoria, ao configurar a rotina, quando o criador liga o interruptor da permissão ou diz sim ao convite (abaixo). Com
  `.notDetermined`, nada é agendado. Recusada: o app segue igual, o lembrete fica em Cue ("Kept in Cue") e o Cue **nunca pergunta de novo**.
  `.provisional` agenda (entrega silenciosa) e a página explica. O estado é relido quando o app fica ativo e ao voltar dos Ajustes.
- **Interruptor do iOS** (topo de Settings › Notifications, `NotificationPermissionRow`): mostra o que o iOS deixa (ligado com `.authorized`,
  `.provisional` ou `.ephemeral`). **Quem manda é o iOS:** um app não pode se dar nem se tirar a permissão. Ligar sem nunca ter sido perguntado traz a
  pergunta do sistema (uma vez) e, com o sim, liga só o que foi tocado (acima); qualquer outra mudança abre a página do Cue nos Ajustes
  (`openNotificationSettingsURLString`). O estado é relido ao voltar dos Ajustes; voltar liberado depois de um não liga só o interruptor que levou até lá.
- **Convite antes da pergunta do sistema** (`NotificationService+Invite`, `NotificationInviteSheet`): o iOS pergunta uma vez só, então o Cue a
  gasta num momento em que ela tem motivo. **Primeira vez:** ao fechar o gravador (ou o editor) numa sessão **seguinte** à da primeira gravação
  (`GuidanceGate.mayAsk`; sessão = abrir o app ou voltar depois de 30 min), com um vídeo ainda por compartilhar, "Want Cue to remind you to finish this
  video?"; nunca depois de uma celebração na mesma sessão. **Segunda e última:** só depois de um "Not now", 14 dias depois, ao sair da página de um
  roteiro pronto que não foi gravado ("Want a reminder to record this script?"), conferido de novo antes de abrir; o botão é **Remind me tomorrow**
  (a pergunta do iOS e o lembrete daquele roteiro amanhã às 10h). Nunca no primeiro lançamento nem no primeiro voo, nunca gravando, editando, exportando ou com o remoto,
  nunca no dia de uma dica do My Cue Voice ou de uma introdução de ferramenta, no máximo uma introdução por sessão (o convite conta como uma), e
  só enquanto o iOS não foi perguntado. **Allow notifications** fecha a folha e traz a pergunta do sistema; **Not now** (ou o ✕, ou deslizar) guarda a pergunta.
  Medido como `invite.firstRecording` / `invite.readyScript`: `eligible` (mostrado), `feature_started` (Allow), `feature_completed` (o iOS
  deixou), `snoozed` (Not now). As datas dos convites (`invitesShown`) ficam depois de "Delete my Cue data": apagar os dados não traz o convite
  de volta. Nos testes de UI o convite só existe com `-uiTestNotificationInvite`.
- **Quiet hours** fixas (21:00–09:00; desde 22/10/2026 não são mais editáveis nem há pausa na página) e **títulos nunca nas notificações** ("your
  script"; `showsTitles` fica falso). Script, comentário e texto importado **nunca** entram numa notificação; o payload só tem tipos e IDs.

## 4. Descoberta (`FeatureCatalog`)

Cada entrada tem: `FeatureID`, `campaignID` versionado (`discover.cleanUp.v1`), ícone, requisitos (`FeatureRequirement`), alvo
(`DiscoveryTarget`: um lugar, um script pronto, uma take adequada ou um vídeo para rede social), canais (notificação / app) e a nota mostrada
antes de "Try it". O cooldown e o limite são os de `NotificationPolicy`; "Not now" adia 30 dias; "Don’t suggest this" é para sempre.

| Ferramenta | Requisitos | Alvo → destino | Uso de verdade (para de oferecer) |
|---|---|---|---|
| My Cue Voice | Apple Intelligence, ≥ 2 scripts, voz ainda sem o mínimo | as perguntas que faltam (`VoiceSetupSheet`) | `hasMinimumVoice` |
| Import my writing | Apple Intelligence, voz configurada, nada importado | `WritingImportSheet` | trechos ou fingerprint salvos |
| Ideas | Apple Intelligence, temas | "Need an idea?" | uma ideia sugerida enviada ou usada (evento) |
| Logbook | ≥ 1 script | Logbook | qualquer nota já anotada |
| Voice Following | prompter em Steady; script pronto num idioma que o iPhone ouve | página do script (Record) | o prompter guardado em Voice |
| Clean Up | take ≥ 10 s, não analisada, idioma ouvido | Quick edit › Pauses (a análise começa só depois do "Try it") | uma sugestão decidida (Keep/Remove) |
| Auto captions | take sem legendas, idioma ouvido | Quick edit › Auto captions (nada é gerado sem "Generate") | legendas na edição |
| Caption translation | take com legendas, par de idiomas suportado (`LanguageCapabilityService.translation`) | Captions + folha de tradução (escolher idioma) | uma tradução salva |
| Studio Voice | take ≥ 3 s | Quick edit › Studio Voice | nível ≠ padrão |
| Covers | take ainda não exportada | Quick edit › Cover | capa escolhida |
| Layers (B-roll) | um vídeo já terminado | folha de mídia (nada entra sem escolher) | uma mídia sobre a take |
| Voice-over | um vídeo já terminado | Quick edit › Voice-over (gravar exige o botão) | um voice-over |
| Backgrounds | gravou; segmentação suportada | Quick edit › Background | um fundo |
| Skin | um vídeo já terminado | Quick edit › Skin em Smooth (tudo começa em 0) | qualquer controle do Skin > 0 |
| Safe zones | vídeo ou script para TikTok/Reels/Shorts/Stories | Settings › Prompter › Social safe zone | zona ligada |
| Remote Control | gravou; **só no app** (sem sinal de segundo aparelho) | Settings › Remote | conexão de controle (evento) |
| Your universe | ≥ 3 vídeos compartilhados | Your universe | visita (evento) |

Nenhuma é paga: as ferramentas do editor são grátis, e nenhuma notificação abre exportação, paywall ou "Your video is ready". Ferramentas
planejadas (correção de olhar, Radar de tendências) **não** estão no catálogo. `WhatsNewCatalog` está **vazio na 1.0** (não há versão anterior
para alguém atualizar); cada versão nova acrescenta só o que é real e usável nela.

**Depois do toque** vem a introdução (`FeatureIntroSheet`: nome, um benefício, a nota — Apple Intelligence, modelo de fala, download de
tradução, segundo aparelho, "Free. Nothing changes until you choose." — **Try it**, **Not now**, **Don’t suggest this**). Nada liga câmera ou
microfone, gera texto, baixa modelo, analisa, traduz, exporta, gasta cota ou posta sozinho.

**No app** (com a categoria ligada): no máximo uma introdução por sessão, depois de sair do teleprompter/editor, ou a de uma notificação que
chegou enquanto o criador estava ocupado; nunca no dia de uma dica do My Cue Voice e no máximo uma descoberta por semana.

## 5. Lembretes, rotina e relógio

- **Hora de parede flutuante** (`LocalDateTime`): "amanhã às 10:00" toca às 10:00 no fuso em que o iPhone estiver. Ao mudar o fuso
  (`.NSSystemTimeZoneDidChange`) tudo é reagendado. Horário de verão: um horário que **não existe** toca no primeiro minuto depois do salto
  (02:30 → 03:00); um que **acontece duas vezes** toca na primeira.
- **Passado:** recusado ("Pick a time in the future"). Um lembrete vencido fica na lista como "Due" por 7 dias e some; aberto, some na hora.
- **Sucesso só com o sistema:** "Reminder set · …" aparece só depois de `UNUserNotificationCenter.add` dar certo. Falha: nada fica e o toast
  diz "Couldn’t set the reminder · Try again". Notificações desligadas: fica em Cue e o toast oferece Settings.
- **Quiet hours** não afetam o que o criador escolheu; dentro delas, a folha explica que vai tocar mesmo assim.
- **Rotina:** um pedido semanal repetido por dia escolhido; ao tocar, abre o melhor próximo passo naquele momento.

## 6. Frequência, prioridade e capacidade (`NotificationPolicy`)

Só para automáticas (lembretes e rotina ficam fora dos limites):

- 1 em qualquer janela de 24 h; 2 em qualquer janela de 7 dias, todas as categorias juntas;
- 1 ferramenta/ideia em 7 dias; nenhuma no dia de uma dica do My Cue Voice (e a dica não aparece no dia de uma introdução);
- a mesma ferramenta no máximo 2× em 90 dias e com 30 dias entre elas; nunca depois do uso de verdade;
- nada a menos de 12 h de um lembrete ou da rotina; quiet hours empurram para o fim delas; pausa segura até acabar;
- a volta após uma pausa de atividade (7 e 21 dias) **substitui** as outras automáticas a partir da primeira tentativa, e nada vem depois da
  segunda até o criador voltar.

`NotificationPlanner` é puro e determinístico: candidatos em ordem de prioridade (depois o mais cedo, depois `rank`); cada um pega o primeiro
momento que respeita tudo, contando o que já foi enviado e o que o plano já reservou. Sem candidato que valha, nada é enviado.

**Capacidade:** no máximo 32 pedidos pendentes (o iOS aceita 64): 7 da rotina, 4 automáticas e o resto (21) para os lembretes mais próximos.
Lembretes além disso ficam em Cue ("Kept in Cue", toast "Saved · Cue schedules it closer to the time") e entram quando abre vaga.

## 7. Agendamento, cancelamento e atribuição

- **Reconciliação** (`NotificationService.reconcile`) ao abrir e ao sair do app, e quando muda algo que o plano lê (scripts, takes, filas,
  Logbook, conta, idioma, fuso, consentimento, pausa, lembretes). Sem polling, sem timer, sem análise de vídeo, sem chamada ao modelo.
- **IDs determinísticos** (`NotificationIdentifier`: `cue.reminder.<id>`, `cue.routine.<dia>`, `cue.auto.<campanha>.<ferramenta>.<projeto>`,
  `cue.done.export.<take>`): o mesmo pedido substitui o anterior; um pedido igual (mesmo texto, hora e payload — JSON com chaves ordenadas) não é
  reenviado; o que não é mais desejado é cancelado.
- **Cancela quando:** o script ou a take somem (o lembrete sai do sistema na hora, mas espera 60 s na memória: o Undo do Delete que traz o
  script ou a take traz o lembrete, agendado de novo; `NotificationService.remindersSetAside`); o projeto muda de passo; a rede é confirmada ou a fila termina/é descartada (lembrete de Post
  later); o criador cancela ou edita; a categoria é desligada; a ferramenta deixa de estar disponível; idioma ou fuso mudam (reescreve);
  "Delete my Cue data" (`DataEraserService` → `eraseAll`: lembretes, rotina, histórico; ficam as escolhas de consentimento, quiet hours e
  "não sugerir"); a conta muda.
- **Enviado ≠ entregue:** um pedido automático cuja hora passou conta como **enviado** para os limites (leitura conservadora) e nunca é chamado
  de entregue ou visto. Ausência de toque não é dispensa.
- **Toque** (`NotificationRouter` → `RootView`): espera o primeiro voo terminar, a estrela de uma ideia sair (a página sob ela pararia de ser
  escrita) e o criador sair da câmera/editor/controle remoto; cada entrega é
  tratada uma vez (memória das últimas 50); payload validado (versão 1, prefixo `cue.`); o objeto é verificado de novo
  (`NotificationNavigator`): script apagado → Scripts + "That script is no longer in Cue"; take apagada → Takes; fila já terminada → revisão +
  "Already shared on the networks you chose"; ideia que sumiu → toast; sem Apple Intelligence → Scripts + motivo.
- **Em primeiro plano:** gravando, no teleprompter, editando, exportando ou no controle remoto → só na Central de Notificações, sem som; uma
  ferramenta fica para uma introdução depois. Ferramentas e novidades chegam como `.passive` (sem som, sem acender a tela).
- **Atribuição:** abrir grava um `AttributionContext` por **24 h**. Nesse período, a ferramenta usada de verdade conta `feature_completed` e o
  projeto que mudou de passo conta `next_action_completed`. Depois, nada é atribuído.

## 8. Limites do segundo plano

Notificações locais são agendadas enquanto o Cue roda e entregues pelo iOS depois. O Cue **não** roda em segundo plano para planejar: o plano é
feito ao sair do app e vale até a próxima abertura. Uma exportação pode terminar com o app fora da tela (o editor pede tempo ao sistema) e só
então é notificada; o Cue não promete que exportação ou IA continuem indefinidamente em segundo plano.

## 9. Medição

`NotificationService+Metrics`: contador local por campanha e resultado (`eligible`, `suppressed` + motivo, `scheduled`, `scheduling_failed`,
`cancelled`, `opened`, `snoozed`, `opted_out`, `feature_started`, `feature_completed`, `next_action_completed`), lido em Settings ›
Notifications › DEBUG. Com **Help improve Cue** ligado, o mesmo evento vai ao Firebase Analytics já existente (`cue_notification`: campanha,
categoria, resultado, motivo). Nunca título, texto, escrita importada, áudio ou identidade social. *Eligible* e *suppressed* contam uma vez por
dia por pedido. Não há contagem de entrega ou impressão (o iOS não informa).

## 10. Persistência

`NotificationState` (JSON em `DefaultsKey.notificationState`), com `schema` e todos os campos lidos com valor padrão; uma entrada ilegível de uma
lista cai sozinha. Estado danificado → recomeça (`.damaged`) sem inventar histórico. **Primeira execução após atualizar:** `startedAt` = agora,
e todo projeto espera a partir daí (ninguém recebe todos os rascunhos antigos de uma vez). `ShareQueue.updatedAt` é novo e opcional.

## 11. Futuro (desligado)

Radar de tendências e qualquer notificação de servidor ficam **fora** até existir fonte de dados e infraestrutura reais: não há Firebase
Messaging, APNs nem backend nesta versão.

## 12. Testes

**Unidade (Swift Testing), `Cue StudioTests/Notifications/`:** `NotificationPlannerTests` (limites diário/semanal/descoberta, histórico,
cooldown e limite por ferramenta, quiet hours, ±12 h, dia da dica, pausa, retorno substitui, um por projeto, prioridade, `rank`, capacidade,
horizonte, determinismo), `ProjectCampaignsTests`, `DiscoveryRulesTests` (requisitos, IA, idioma, par de tradução, canal só-app, uso/recusa/
adiamento, ordem), `FeatureAdoptionTests` (abrir não é usar), `NotificationTimeTests` (salto e repetição do horário de verão, fuso, Tonight/
Tomorrow, passado, quiet hours, rotina), `NotificationStorageTests` (ida e volta, estado antigo/parcial, entrada desconhecida, estado danificado,
payload versionado e estável, What’s new só em atualização, roteador sem duplicata), `NotificationServiceTests` (sem pedido de permissão ao
planejar, padrões, negado nunca pergunta de novo, lembrete agendado/mantido/falha/passado/edição/cancelamento/capacidade, assunto apagado,
Post later cancelado ao postar, rotina, descoberta só com sim, categoria desligada cancela, os três interruptores e o liga-tudo do sim, reenvio só quando muda e com idioma novo,
exportação só fora da tela, apagar dados), `NotificationServiceOpeningTests` (uma abertura por entrega, payload inválido/alheio, introdução
antes da ferramenta, lembrete aberto some, crédito em 24 h e expiração, próximo passo concluído, primeiro plano ocupado, objeto apagado,
introdução no app uma por sessão, Not now/Don’t suggest, Try it ≠ concluído, eventos), `NotificationInviteTests` (só com o iOS sem
resposta, o primeiro depois de uma gravação, o segundo 14 dias depois de um Not now, dois no máximo, nada ocupado/desligado/no dia de outra
introdução, Allow pergunta uma vez e conta a resposta, Not now não pergunta, sobrevive a apagar os dados, estado antigo), e em `VoiceQuestionSchedulerTests` /
`ShareQueueServiceTests` a coordenação com a dica e o carimbo da fila.

**UI (XCUITest), `NotificationsUITests`:** padrões da página, o interruptor da permissão (pergunta uma vez e mostra o sim; negada abre os
Ajustes do iOS e continua desligado), o convite depois de uma sessão (Allow pergunta, Not now não), lembrete pelo script (e listado), lembrete guardado com
notificações desligadas, toque frio abre o script, introdução da ferramenta e Not now, Try it abre Clean Up na take, script apagado, payload
ilegível, toque repetido; `ShareToUITests.testPostLaterCanRemindTheCreatorTomorrow`. Ganchos Debug: `-uiTestNotificationAuth
<notDetermined|refuses|authorized|denied|provisional>` (central em memória, sem prompt do sistema) e `-uiTestNotificationTap
<script|cleanUp|share|deletedScript|invalid|duplicate|routine|logbook|universe|takeReminder|takeReminderShared|takeReminderGone>` e `-uiTestNotificationInvite` (o convite pode aparecer;
sem ele nunca aparece num teste de UI) e `-uiTestFeatureIntro` (a introdução de uma ferramenta depois de uma sessão no teleprompter; sem ele
um teste de UI não a vê, e a pedida por uma notificação aparece do mesmo jeito).

Resultados desta entrega: ver o relatório final do PR (suíte completa e `check-warnings.sh`).

## 13. Conferir num iPhone de verdade

O Simulator agenda, mas a entrega, o Foco e a abertura a frio só se confirmam no aparelho. Para ver **todas** sem esperar o plano (que espalha
as automáticas por dias), um build Debug tem em Settings › Notifications › DEBUG o botão **Preview every notification**: uma de cada tipo, com os
textos reais e apontando para os scripts, takes e ferramentas do aparelho, a cada 6 s a partir de 5 s (limites e consentimento ignorados só
aqui; nada é contado). Ligue antes "Discover tools and ideas" e "What's new" se quiser vê-las com a permissão já dada, toque no botão e bloqueie o
iPhone.


1. Primeiro lembrete (página do script › ••• › Remind me… › Tomorrow): o prompt do iOS aparece **só agora**; aceitar → "Reminder set";
   recusar → "Saved in Cue · notifications are off" e a página mostra Open Settings.
2. Lembrete para daqui a 2 minutos (Pick a date and time): com o app fechado e o iPhone bloqueado, chega; tocar abre a página do script
   (abertura a frio). Com o app aberto em Scripts, aparece como banner.
3. Gravando ou no editor quando um lembrete chega: sem som, só na Central; nada interrompe a take.
4. Foco ativo (ex.: Não Perturbe): lembretes respeitam o Foco do sistema; ferramentas chegam como passivas.
5. Ligar Settings › Notifications › Discover tools and ideas, ter uma take sem legendas e esperar o plano (ou mudar o relógio): a introdução abre
   antes da ferramenta; Not now não abre nada.
6. Mudar o fuso horário do iPhone com um lembrete "amanhã 10:00": continua às 10:00 no novo fuso.
7. Exportar no Quick edit e sair do app antes de terminar: chega "Your video is ready" (se a exportação terminar no tempo que o iOS dá).
8. Delete my Cue data com um lembrete marcado para dali a 2 minutos: ele não chega, e Settings › Notifications fica sem lembretes.
