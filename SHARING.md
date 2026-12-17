# Cue Studio — Compartilhar e contar exportações

Como um vídeo sai do Cue, quando uma das 3 exportações grátis é descontada e o que cada plataforma permite de verdade. Leia com
`ARCHITECTURE.md` e `DESIGN_PROJECT.md` (a tela "Share to" não mudou de layout).

## 1. A regra de contagem

Uma exportação grátis é descontada **uma vez por operação** (um arquivo exportado), na primeira vez que o vídeo **comprovadamente sai do Cue**
(`DeliveryEvidence`):

| Acontece | Desconta? |
|---|---|
| Salvo na biblioteca de fotos (**Save video**, ou a cópia que TikTok/“salvar e abrir” precisam) | **Sim**, mesmo que nunca seja publicado |
| Uma atividade da folha de compartilhamento terminou (`completed == true`) | **Sim** (qualquer atividade: o arquivo saiu do Cue) |
| Instagram: vídeo na área de transferência **e** o compositor abriu (`pasteboardHandoff`) | **Sim**: o vídeo saiu da mão do Cue. Se o Instagram não abre, a área de transferência é limpa e **não** desconta |
| O Share Kit do TikTok respondeu sucesso (ou “salvo como rascunho”) | **Sim** (na prática já descontado pelo salvamento em Fotos) |
| Só abrir o app da plataforma, sem vídeo (salvar e abrir já contou pela cópia em Fotos) | Não |
| Preparar o arquivo (renderizar), reaproveitar um arquivo | Não |
| Cancelar antes da entrega, fechar a folha, erro | Não |

- **Uma vez só:** `ExportLedgerService` guarda cada operação (`ExportOperation`, JSON em Application Support) com `countedAt`. Salvar e depois
  compartilhar o mesmo arquivo, callbacks repetidos, tentativas e a volta do app depois de fechado não descontam de novo. O razão é gravado
  **antes** da cota (Keychain): se o app morrer entre os dois, no pior caso uma exportação deixa de ser contada, nunca é contada duas vezes.
- **Mesmo vídeo:** `ExportFingerprint` (SHA-256 do take, da edição inteira (cortes, legendas, áudio, mídias, efeitos), do formato, das legendas
  queimadas, da qualidade e do arquivo gravado; o destino não entra) decide se é o mesmo vídeo. Qualquer mudança é outro vídeo, que segue a
  cota normal. A edição entra com as chaves em ordem e os conjuntos (camadas travadas, passos, destaques, as outras gravações de uma montagem)
  ordenados (`ExportFingerprint.text(of:)`): a mesma edição dá a mesma impressão em qualquer abertura do Cue, que embaralha a ordem deles. Um arquivo que o sistema apagou é refeito **na mesma operação** quando o criador compartilha de novo a partir de "Ready to
  travel"; em qualquer outro caminho, o arquivo refeito é uma operação nova que já nasce contada.
- **Um vídeo já contado nunca pede a cota de novo**, com o arquivo ainda lá ou não: salvar hoje e compartilhar amanhã (a revisão fechou, o
  arquivo foi apagado) é uma exportação só, e com 0 grátis sobrando o paywall não abre para ele; uma edição diferente abre (corrigir um vídeo já
  exportado custa outra exportação, decisão do dono, 06/11/2026). **Mesmo vídeo, não mesmo take:** a conferência é pela impressão digital, feita
  **antes de qualquer trabalho** (`TakeReviewViewModel.costsNothing`): sem exportações, uma edição nova de um take já exportado abre "Your video is
  ready" sem começar a exportação (nada de "Exporting your video", render ou legendas ouvidas). Uma edição que ainda precisa ouvir as legendas
  nunca saiu (as legendas estariam no take). A conferência se repete depois das legendas feitas, que mudam o vídeo.
- **4K é Pro** (decisão do dono, 06/11/2026): sem o Pro, todo caminho exporta em 1080p (`exportQuality`, que entra na impressão digital pelo
  `shortSide`); a gravação e a edição não mudam. Um vídeo exportado em 4K por quem era Pro, refeito depois que o plano acabou, sai em 1080p: é
  outro vídeo e segue a cota. A conferência e a
  marca são um passo só na main actor (`recordDelivery`): duas entregas ao mesmo tempo de cópias do mesmo vídeo descontam uma vez.
- O contador no Keychain (3 grátis, `UsagePolicy.freeExports`) não foi tocado: o uso existente vale, e reinstalar não devolve exportações.
- **Limpeza:** `leave()` (ao fechar a revisão sem nada em andamento) apaga o arquivo temporário; ao abrir o app, arquivos com mais de 24 h somem,
  e registros de vídeos nunca entregues com mais de 7 dias também. Um vídeo que uma exportação interrompida (o Cue encerrado no meio) deixou
  no tmp com o nome do exportador (`Cue-` e 8 hexadecimais, arquivo ou pasta) sai 10 s depois da abertura, se tem mais de 24 h e o razão não o
  nomeia (`ExportLedgerService.removeLeftovers`; com o razão ilegível, nada sai). **O registro de um vídeo contado não expira**: fica enquanto o take existir
  (é pequeno; o arquivo de vídeo é que sai). O arquivo fica enquanto a folha de compartilhamento, a celebração ou uma exportação precisam dele.
  Um take apagado de vez (pela revisão, depois do Undo, ou pela aba Takes) leva os arquivos exportados dele, os registros dele no razão
  (`ExportLedgerService.forget`) e a fila de "Share to universe" (`TakeLibraryService.takeGone`); "Delete my Cue data" apaga tudo o que o Cue deixou no tmp com o nome `Cue-` (`DataEraserService.removeTemporaryFiles`).
  A capa salva em Fotos não fica no tmp: o arquivo sai assim que o Fotos tem a cópia dele.

Caminhos de exportação (todos passam pelo razão): **Take Review** (`TakeReviewViewModel`: Save video, tiles de plataforma, More, "Ready to
travel" › Share to / Other apps, "On its way" › Share again, e o "download" do fim do editor). O editor não exporta: as respostas do fim dele
("Yes, share", "Download video") voltam à revisão, que exporta; um Done cuja edição não foi salva no take volta como "Not yet" (a edição fica
rascunho), nunca exporta o vídeo como estava. `saveCoverIfChosen` salva só uma imagem e nunca conta. O compartilhamento de roteiros (texto) e do universo (imagem) não é
exportação de vídeo.

## 1.1. "Share to universe": uma exportação por envio, uma rede por vez

O botão amarelo da revisão renderiza o arquivo uma vez (`ExportAction.render`: nada sai, nada conta) e a fila (`ShareQueue`) leva o **mesmo arquivo** a cada rede escolhida, pela rota
dela (`ShareRouteResolver`: o hand-off do Instagram para Reels de 3 a 60 s **sem texto de post**, a folha de compartilhamento do sistema nas outras redes e no
Reels com texto). Conta **uma** exportação: quando o arquivo sai (salvo em Fotos pela opção "Also save to Photos", ou a primeira atividade
concluída), nunca por rede; editar e reexportar dentro da fila herda a contagem (`ExportLedgerService.begin(inheritingCountFrom:)`), também com 0
grátis sobrando (a fila já contou: não abre "Your video is ready"). Herda só o que é da fila: começá-la de novo (`prepare`, que dá a contagem ao
arquivo do Ready to travel reaproveitado, `inheritCount`) e o arquivo que ela leva adiante (`continuing:` a operação dela). Save, Share e o Download do editor
de outra edição, com uma fila pausada guardada, são outro vídeo e seguem a cota. Legendas ouvidas numa take nunca editada, mostradas nem queimadas não,
deixam o vídeo o mesmo (`ExportFingerprint`: "no-edit"). **Toda rota pergunta "Posted on {rede}?" na volta** (`ShareHandoffResult`): a folha concluída
num app que não é do iOS, o Instagram aberto com o vídeo, o Share Kit recebido (ou um rascunho) ou o app aberto. Só **Yes, it's live** marca a rede como postada,
grava o `ShareRecord` (plataforma, data, tema) e acende o planeta; **Not yet** volta ao passo; cancelar também. Uma atividade do iOS (AirDrop, Mensagens, Salvar em
Arquivos: `com.apple.*`) conta a exportação, mas não é a rede: volta ao passo com "Shared · {rede} still waits". O Cue nunca afirma que algo foi publicado sem a
resposta do criador. O hand-off do Instagram troca o que estava copiado pelo vídeo, e o Instagram esvazia a área de transferência (todos os itens) menos de
meio segundo depois de ler o vídeo: o texto do post que o passo disse copiado sumiria. Escrever o texto de volta só funciona com o Instagram já aberto e sem o
pedido "Allow Paste": com o Instagram frio, o pedido aparece, e quando o criador responde o Cue já está em segundo plano, onde o iOS não deixa escrever na área
de transferência (medido no iPhone 15 Pro, 21/11/2026: aberto, o Colar trouxe o texto; frio, com "Allow Paste" tocado 10 s depois, só AutoFill). Por isso um
vídeo com texto de post vai ao Reels pela folha (`TakeReviewViewModel.route(for:)` passa `hasPostText`): na extensão do Instagram, Reel abre o Instagram com o
vídeo, sem pedido de colar, e o **Colar** da legenda traz o texto (conferido com o Instagram frio). O hand-off direto fica para o vídeo sem texto. A extensão do
Instagram nunca conclui: abre o Instagram e continua aberta no Cue. Por isso a folha da revisão observa a saída do Cue (`ActivityEnding`): se o Cue foi para o
fundo com a folha aberta, a folha que termina sem concluir é `ActivityResult.wentToAnotherApp`, e a fila pergunta "Posted on {rede}?"
(`ShareHandoffResult.handedOff`). Para o Instagram (`ShareDestination.keepsItsExtensionOpen`) a folha se fecha sozinha 0,6 s depois que o Cue volta para a frente,
se a extensão não concluiu nesse meio tempo: o Cue a tira inteira (com a extensão aberta nela) e só conta o fim depois que ela saiu, como uma folha que
conclui faz (dita enquanto a folha saía, a pergunta abria em tela cheia no iPhone 15 Pro). Ir ao Instagram por ela conta a exportação, como o hand-off direto (`ActivityResult.deliveryEvidence`); as outras
folhas ficam abertas, porque a extensão do LinkedIn, por exemplo, escreve o post dentro da folha, e voltar de outro app por elas não conta nada, a não ser
o Instagram escolhido nelas: na folha comum (o **Other apps** no fim das redes de "Ready to travel"), a folha diz a atividade escolhida
(`com.burbn.instagram.shareextension`), e ir ao Instagram por ela conta a exportação como pela fila (`ActivityResult.wentToAnotherApp(activityType:)`).
"Post to {rede} later" na revisão abre essa rede, mesmo com a fila pausada em outra.
Sem exportações grátis, "Share to N networks" abre "Your video is ready"; o Pro comprado dali segue com a fila (`TakeReviewViewModel.queueResumes` chama
`ShareFlow.start` de novo: uma cópia em Fotos, o passo da primeira rede), nunca um salvamento solto que deixaria as redes esperando.

## 2. Estados (`ExportPhase`) e mensagens

`idle → preparing → savingToPhotos → delivering(destino?) → delivered(evidência) | cancelled | failed`. **Não existe estado "publicado"**:
nenhuma plataforma avisa o momento da publicação, então nenhuma mensagem diz "postado". "Ready to post on X" fala do vídeo (salvo e pronto), "Shared
with X" diz que o app recebeu, "Opened X with your video · Cue can't see if you post it" diz que só abriu. A tela de envio ("On its way") só
aparece quando há entrega comprovada **para aquele app** (Share Kit; ou uma atividade da folha cujo identificador é do app tocado). Abrir o
app (salvar e abrir, Instagram) mostra "Ready to travel" (salvo) ou só o aviso, nunca a celebração do envio. Os marcos (`recordShare`) contam só
envios com entrega.

## 3. Rotas por destino (`ShareRouteResolver`, puro e testado)

| Destino | Rota | Evidência de entrega | Sem configuração / app ausente |
|---|---|---|---|
| TikTok | **Share Kit** (`TikTokShareManager`, só no teste de sandbox em Debug, §4): salva em Fotos, manda o `localIdentifier` do asset | callback do Share Kit (`errorCode == 0` e `shareState` 20000/20015) | produção e testes sem a flag: folha do sistema; sem app: folha do sistema |
| Instagram Reels | `instagram-reels://share` + vídeo na área de transferência (`com.instagram.sharedSticker.backgroundVideo`, expira em 5 min), **só sem texto de post** (o Instagram esvazia a área de transferência; com texto, a folha do sistema › Instagram › Reel) | **nenhuma** (a Meta não dá callback). O vídeo vai para a área de transferência local (`.localOnly`: não passa para os outros aparelhos pela Área de Transferência Universal) e o compositor abre com ele; **não sobe para a rede** até a pessoa tocar em compartilhar lá. Conta como saída do Cue (`pasteboardHandoff`), sem celebração | sem Meta App ID, vídeo fora de 3–60 s: salvar e abrir |
| Instagram Stories | `instagram-stories://share?source_application=<ID>` + o mesmo item | **nenhuma** (idem) | sem Meta App ID, vídeo > 20 s: salvar e abrir |
| YouTube / Shorts | folha do sistema (a extensão de compartilhamento do app do YouTube, quando a versão instalada tem) | atividade concluída | app ausente: folha do sistema |
| LinkedIn | **só salvar em Fotos** e avisar "Saved to Photos · Open LinkedIn to post it" (não há integração documentada que receba um vídeo; o app não é aberto) | — (a cópia em Fotos conta) | sem Fotos: folha do sistema |
| More | folha do sistema | atividade concluída | — |

Permissões de Fotos: o Cue só tem **adicionar** (`NSPhotoLibraryAddUsageDescription`). O identificador do asset vem do placeholder da própria
criação, que não precisa de leitura; quem lê o vídeo pelo identificador é o **app do TikTok**, com a permissão dele (o SDK responde
`noPhotoLibraryPermission` se faltar). O SDK não toca a biblioteca. **Não pedimos acesso de leitura**; se a validação em aparelho mostrar que o TikTok não
acha o asset com acesso só de adição, a mudança é pedir `.readWrite` apenas na rota do Share Kit. Sem acesso a Fotos, os destinos usam a folha do
sistema, que recebe o arquivo direto.

## 4. Configuração externa e validação

O hand-off de **Reels** está ligado com o App ID da Meta em `SupportFiles/Info.plist`: em 16/11/2026 o dono confirmou no iPhone que o Instagram abriu
com o vídeo de teste, sem publicar. Vídeos fora de 3 a 60 s usam a folha do sistema. O Cue não recebe confirmação de que o vídeo foi publicado.
TikTok e as demais redes seguem na folha em produção. Stories ainda não aparece no seletor e não foi validado. Em Debug,
`-testInstagramShare` permite testar as duas rotas Instagram; `-testTikTokShare` ativa apenas o Share Kit do sandbox e mantém Reels.

1. **TikTok Share Kit** (TikTok for Developers):
   - o app Cue Studio e o sandbox **Cue Studio - Testes** foram criados na organização Appolium Labs; o Share Kit e uma conta de teste foram
     configurados no sandbox. A chave pública do sandbox é usada só em Debug (`CUE_TIKTOK_CLIENT_KEY`); o esquema está em `Info.plist`.
   - o SDK 2.x (`TikTokOpenSDKCore`, `TikTokOpenShareSDK`) está no projeto; sua implementação só compila em Debug, com `TIKTOK_SHARE_KIT`.
     `-testTikTokShare` escolhe a rota real para o sandbox. O callback passa por `onOpenURL`/`onContinueUserActivity` em `RootView`.
   - o redirect de teste é `https://appoliumlabs.firebaseapp.com/cue`; o domínio já fornece associação para o bundle do Cue e consta no
     entitlement **apenas Debug**. A associação pública cobre todo o domínio alternativo, não apenas esse caminho.
   - em 17/11/2026, no iPhone, o TikTok abriu o vídeo e voltou ao Cue; em um retorno o Cue mostrou “Compartilhado com o TikTok”. Em outro,
     após salvar como rascunho, o dono viu “Back to Cue” e o Cue mostrou “O TikTok não aceitou o vídeo”. Os códigos dessa resposta não foram
     capturados: a causa ainda não está confirmada. O diagnóstico Debug registra somente os códigos numéricos do callback, sem conteúdo do criador.
     O TikTok verificou a propriedade de `https://appoliumlabs.web.app/`, que cobre as URLs da política e dos termos.
     O arquivo público de verificação foi adicionado à versão publicada do site; sua cópia está em `tools/tiktok/`. Integrá-lo ao build do site
     na raiz em próximos deploys para não perder a verificação (o projeto do site tem alterações em andamento e não foi modificado nesta entrega).
   - **Pendente:** capturar os códigos reais do retorno de rascunho, corrigir a interpretação comprovada, validar a fila com mais de uma rede,
     gravar uma demonstração completa, enviar para revisão e obter aprovação. A produção precisa da chave e esquema próprios, de um universal link adequado e da rota habilitada depois da validação.
     O TikTok pede que apps móveis estejam disponíveis nas lojas; em 17/11/2026, a consulta pública pelo Apple ID do Cue não retornou resultado
     nas lojas dos EUA, Brasil, Itália e Reino Unido. Há uma avaliação excepcional para apps ainda não lançados, a critério do TikTok.
2. **Instagram Reels / Stories** (Meta for Developers):
   - o app Meta Cue Studio foi criado e o **App ID** configurado em `MetaAppID`. Confirmar no painel da Meta se há requisitos de publicação para o compartilhamento e testar com uma conta Instagram independente antes de afirmar disponibilidade para outros criadores.
   - A página de Stories lista vídeo de fundo na tabela de formatos mas só mostra código iOS para imagem; usamos a mesma chave `backgroundVideo`
     do Reels por analogia. **Confirmar em aparelho.**
3. **YouTube**: o app do YouTube voltou a ter extensão de compartilhamento de vídeo na versão 19.47.7 (relatado pela imprensa, **não** pela
   documentação do Google). Confirmar em aparelho; se não aparecer na folha, o destino precisa virar "salvar e abrir".
4. **LinkedIn**: nenhuma integração pública aceita um vídeo de outro app; o vídeo é só salvo em Fotos e o Cue recomenda postar pelo app.
5. O Info.plist declara os esquemas consultados pelo SDK do TikTok. Fora do SDK, o Cue não pergunta se um app está instalado: tenta abrir e,
   se não abre, oferece a folha do sistema.

**Validação em aparelho:** Reels abriu com o vídeo de teste no iPhone, conforme confirmação do dono em 16/11/2026. TikTok, Stories, YouTube e LinkedIn
continuam pendentes: só um iPhone com esses apps instalados e as credenciais acima mostra a
entrega de verdade. Os testes automáticos cobrem a contagem, as rotas, o mapeamento dos códigos do TikTok e o que o Cue escreve na área de
transferência; **eles não provam que a plataforma recebe o vídeo** (`DemoVideoSharing`, usado por `-uiTestAppsInstalled`, só existe para ver a tela
de envio no Simulator).

## 5. Limites conhecidos

- Instagram não reporta nada: a contagem vale quando o vídeo foi para a área de transferência e o compositor abriu; o Cue não sabe se o Instagram leu o vídeo nem se a pessoa postou (a mensagem diz só "Opened X with your video · Cue can't see if you post it"). Se a pessoa fecha o Instagram sem usar o vídeo, a exportação já foi contada.
- Qualquer atividade concluída conta (AirDrop, Salvar em Arquivos…), porque o arquivo saiu do Cue; só a atividade do próprio app do destino
  dispara a tela "On its way".
- Uma nova exportação do mesmo take sem mudar nada, depois que o arquivo foi apagado (ao fechar a revisão), é uma exportação nova e desconta.
- O callback do TikTok pode nunca chegar (o criador volta sozinho); a fase fica em `delivering` e nada trava (a UI não espera por ele).
- **O que o aparelho mostrou (iPhone 15 Pro, iOS 27, 21/11/2026, posts reais privados):** na folha do sistema o TikTok **não aparece na fileira de apps**
  (fica em Mais › Sugestões; o passo diz "Don’t see TikTok? Swipe to the end, tap More"); a extensão do TikTok abre o editor dele com o vídeo, e a legenda copiada
  cola. O caminho de volta é o **"◀ Cue Studio" do iOS**, pequeno, sob o relógio no alto à esquerda (sem cápsula). No Reels direto, o iOS pergunta "Cue Studio
  wants to open Instagram" (só na primeira vez) e depois o Instagram pede para colar ("Allow Paste", com "Don't Allow Paste" em destaque: o passo diz qual
  tocar; num iPhone com "Paste from Other Apps" liberado para o Instagram, não pergunta); o Instagram ainda mostra uma propaganda do Edits por cima do vídeo e
  **esvazia a área de transferência** ao ler o vídeo: na legenda dele o menu só tinha AutoFill, sem Colar (com o Instagram aberto, uma escrita de volta do Cue
  funcionou; com ele frio, não). Pela folha, o Instagram fica em Mais › Sugestões (ou na fileira, depois de usado; como o TikTok e o YouTube); a extensão dele
  oferece Reel, Post, Story e Message, abre o app com o vídeo sem pedir para colar, e o Colar da legenda traz o texto; ela continua aberta no Cue, e a folha se
  fecha sozinha na volta, com "Posted on Reels?". O TikTok pede acesso ao Fotos por conta própria ao postar. Na volta, "Posted on TikTok?" e "Posted on Reels?"
  aparecem pelos dois caminhos.
