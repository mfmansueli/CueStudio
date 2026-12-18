# Cue Studio

App SwiftUI (projeto Xcode com pastas sincronizadas: a pasta no disco é o grupo no Xcode).

## Arquitetura

Todo código novo ou alterado segue os padrões de @ARCHITECTURE.md: MVVM + Services organizado por
feature, um tipo por arquivo, Design System com tokens, strings localizadas, testes (Swift Testing +
XCUITest) na mesma entrega. Consulte o checklist da seção 8 ao terminar cada feature.

Se algum código existente divergir do documento, vale o documento; ao tocar num arquivo fora do
padrão, corrija-o.

## Design

A fonte de verdade do design é `design/cue-v30/handoff-telas/`: comece por `LEIA-ME.md` e `docs/09-Decisions.md` (vale mais que os outros
documentos); as telas em `screens/*.html` são a referência visual e `ANIMACOES.md` / `docs/motion-README.md` têm o movimento. Pacotes antigos
(protótipo `Cue App v30.dc.html`, documentos 01–08, `handoff-hoje`, `handoff-atualizacao`) só existem no histórico do git (commit `bb39f35`).

`DESIGN_PROJECT.md` diz **como o app está hoje** e as decisões do dono que divergem do quadro, por tela. **Leia a seção da tela antes de mexer
nela** (não é carregado automaticamente) e atualize-a na mesma entrega, descrevendo o estado atual (sem histórico: o que saiu, sai do texto).

O protótipo clicável do app inteiro, com o movimento rodando, está em `design/cue-prototype/` (`README.md`; `screens.json` liga cada tela aos arquivos
Swift que a implementam). **Só é atualizado quando o dono pede** (decisão do dono, 25/10/2026): uma entrega que muda uma tela não mexe no
protótipo. Para saber o quanto ele está atrás, `scripts/check-prototype.py --report`; para redesenhar, quando pedido, `design/cue-prototype/REFRESH.md`.
O protótipo mostra, não decide: as decisões do dono seguem em `handoff-telas/docs/09-Decisions.md` e em `DESIGN_PROJECT.md`.

## Contraste (WCAG 2.2 AA, HIG da Apple)

Toda tela, componente ou cor nova **precisa passar** no contraste antes de ser entregue; ao tocar numa cor existente, confira também:

- **Texto:** pelo menos **4,5:1** contra o que realmente está atrás dele (texto grande, de 18 pt ou mais, ou 14 pt em negrito ou mais, **3:1**). Isso vale para textos pequenos, rótulos mono, placeholders, textos legais e para texto sobre vidro, aurora, céu ou vídeo: o fundo é o **pior ponto** da superfície, não o token médio.
- **Partes de controle, ícones que informam e bordas de campo:** **3:1** (WCAG 1.4.11). Só o que é decorativo (setas de disclosure, separadores, pontos) pode ficar abaixo.
- **Use os tokens de texto de `Palette`** (`ink`, `inkSoft`, `ink2`, `accText`, `aiText`, `warnText`, …); eles já são medidos em `PaletteContrastTests` com e sem Aumentar Contraste. `ink3` é só para o que não precisa ser lido (nunca para texto). **Não invente** `Color.white.opacity(x)`, `Palette.Flight.ink.opacity(x)` etc. para texto: se um token não serve, crie ou ajuste o token e meça.
- **Meça de verdade:** um token novo entra em `PaletteContrastTests`; uma tela com fundo translúcido (dock, cartões sobre o céu, vidro, onboarding) é conferida na imagem renderizada (`UserReportCaptureTests` / `HandoffCaptureTests` gravam o PNG e a hierarquia; `tools/contrast/audit.py` mede cada texto). Qualquer par abaixo do mínimo é corrigido na mesma entrega, e o relatório final diz o que foi medido.

## Build e testes

- **Build settings em `Config/*.xcconfig`** (`Project`, `App`, `UnitTests`, `UITests`), nunca no `project.pbxproj`: mude o
  arquivo de texto, não o editor de Build Settings do Xcode (ele grava no projeto, e `scripts/check-project.sh` acusa).
- Scheme compartilhado `Cue Studio` (app + `Cue StudioTests` + `Cue StudioUITests`), Swift 6, iOS 27. O app do Apple Watch (`Cue Studio Watch`,
  watchOS 10, `Config/Watch.xcconfig`) compila junto com o do iPhone, mas ainda não vai embutido nele (é uma base; DESIGN_PROJECT §43); código dos
  dois em `Cue Watch Shared/`. Testes por planos
  (`TestPlans/`): **Full** (o padrão do ⌘U: unidade + UI), **Fast** (unidade sem as exportações reais nem o editor numa gravação real: os contêineres `RealExports` e `RealMedia`, que o `scripts/test.sh fast` pula pelo nome) e
  **UISmoke** (um teste de UI por fluxo).
- **Build e testes pelos scripts** (`scripts/`), não por `xcodebuild` solto: um derivedData por checkout (`build/`), pacotes
  compartilhados, **um `xcodebuild` por vez no Mac** (o próximo espera o que está rodando, de outra sessão ou worktree) e só
  erros, warnings e falhas no terminal (o log inteiro fica em `build/logs/`).
  - `scripts/build.sh [tests|app|device|release|mac]` (padrão `tests`: o app e os pacotes de teste no simulador; `mac`: o app para este Mac,
    como o app de iPad que um Mac com Apple silicon roda, DESIGN_PROJECT §66).
  - `scripts/test.sh [fast|smoke|unit|exports|ui|full]`, `scripts/test.sh only "Cue StudioTests/DockFoldTests"`, com
    `--no-build` e `--repeat N`. Durante o trabalho, `fast`, `smoke` (um teste de UI por fluxo, plano `UISmoke`) ou `only`;
    `full` no fim. Se o Xcode matar o processo de teste no meio (um teste passou do tempo), o script acusa: os testes que esperavam
    nele não rodaram (ARCHITECTURE §7). Uma rodada que não rodou nada (o Cue não instalou no aparelho, um filtro sem nenhum teste, tudo pulado)
    também falha, com `✘ NOTHING RAN`, e o `--no-build` num aparelho recusa um build sem assinatura (o do `build.sh device`, que só compila). Testes de aparelho: `CUE_DEVICE=<iPhone>
    scripts/test.sh device <Suite>` (um conjunto por vez; liga a variável `TEST_RUNNER_CUE_…` certa).
  - `scripts/check-warnings.sh`: a conferência de zero warnings (abaixo).
  - `scripts/check-project.sh`: em segundos, confere `project.pbxproj`, os `.xcconfig`, o scheme e os planos de teste (e se cada teste que eles citam existe).
  - `scripts/strings.py`: o String Catalog sem editar o JSON à mão (`add` com os 20 idiomas, `missing`, `stale --remove`; `variants`
    escreve as quatro variantes, `es-419`, `pt-PT`, `en-GB` e `fr-CA`, cada uma com as palavras de `tools/l10n/<variante>.json`: LOCALIZATION.md,
    "Regional variants").
- **Zero warnings.** Todo build termina sem nenhum warning (compilador, SwiftLint, ferramentas do
  Xcode): se um build mostrar um warning, corrija na mesma entrega, mesmo que não tenha vindo da sua
  mudança. Build incremental não repete warnings de arquivos não recompilados: antes de dar por terminado, rode
  `scripts/check-warnings.sh`, que recompila o app e os testes do zero para o simulador, para o aparelho (o SDK dele acusa
  outras coisas, como anotações de concorrência) e em Release.
- **Sessões em paralelo** trabalham cada uma num git worktree (`.claude/worktrees/`), nunca duas na mesma pasta. Os scripts
  já separam o derivedData por worktree e enfileiram os builds.
- **Diagnósticos do editor:** `scripts/lsp-setup.sh` (uma vez por checkout ou worktree; precisa de
  `brew install xcode-build-server`) faz o SourceKit-LSP ler o build de verdade, em vez de acusar os tipos do projeto como
  ausentes.
- **SwiftLint** (`brew install swiftlint`) roda em todo build do app (Build Phases › SwiftLint) com
  `.swiftlint.yml`. Corrija o código em vez de afrouxar a configuração; `swiftlint --fix` resolve
  parte, mas revise o formato do que ele muda.
- **Firebase** (projeto `cuestudio-app`, SPM `firebase-ios-sdk`): Analytics (`FirebaseAnalyticsCore`, sem IDFA) e Crashlytics, iniciados em
  `Managers/Telemetry/TelemetryManager.swift`, que só coletam (eventos e non-fatal inclusive) com **Help improve Cue** ligado (desligado de fábrica pelo
  Info.plist; a DebugView também precisa dele), e o App Check da Ultra AI (`UltraAppCheck`, só pede token quando a Ultra chama). O **servidor do Cue**
  (`server/`, Cloud Functions no mesmo projeto) guarda a chave da Anthropic e é o único caminho do Claude no app: `server/setup.sh` configura e publica,
  `npm test` em `server/functions` testa, modelo e esforço em `server/functions/.env` (DESIGN_PROJECT §57). Testes, `-uiTestInMemory` e previews não enviam nada
  (`TelemetryPolicy`). Upload dos dSYMs só em archive. DebugView: `-FIRAnalyticsDebugEnabled`. Falhas do Apple Intelligence (`AIFailureReport`):
  cada uma vai ao Console (`studio.cue` / `ScriptAI`) com o motivo do framework e as condições do aparelho; a que chega ao criador vira non-fatal
  (`AppleIntelligence.<operação>.<motivo>`). Nunca o texto. Falhas do editor e da exportação que o criador vê (`EditorFailureReport`:
  `noteFailure` no Quick edit, `reportFailure` na revisão) vão ao Console (`studio.cue` / `Editor`) e viram non-fatal
  `Editor.<operação>.<motivo>`, com o tamanho da edição em contagens e as condições do aparelho (`DeviceFacts`). Nunca nomes, textos ou imagens.
- O build Release também precisa compilar: previews usam dados de `SupportFiles/Debug/` e ficam em `#if DEBUG`.
- **Launch arguments** (só Debug; a lista completa e o que cada um faz está em `SupportFiles/LaunchOptions.swift`). Os mais usados:
  - Estado: `-uiTestInMemory` (+ `-uiTestKeepsDefaults`: guarda o que o lançamento anterior deixou, para testar depois de reabrir), `-uiTestSeedSamples`, `-uiTestPro`, `-uiTestSampleVideo`, `-uiTestAppLanguage <lproj>`, `-uiTestExportsLeft <0…3>`,
    `-uiTestUniverse sample|newYear|newAccount`, `-uiTestTopics …`, `-uiTestSky off|serene|adrift|interstellar` (off nos testes).
  - Fluxos: `-uiTestOnboarding` (+ `-uiTestOnboardingStep <capítulo>`, `-uiTestPermissions granted|denied`), `-uiTestVoyage` (sem ele nenhum teste vê
    as dicas da primeira viagem), `-uiTestVoiceTip`, `-uiTestNotificationInvite`, `-uiTestFeatureIntro`, `-uiTestNotificationAuth <estado>`, `-uiTestNotificationTap <destino>`
    (`NOTIFICATIONS.md`), `-uiTestShareQueue`, `-uiTestFakeShareSheet`, `-uiTestAppsInstalled` (`SHARING.md`), `-uiTestRemoteConnects`.
  - IA de teste: `-uiTestStubAI`, `-uiTestSlowWriting`, `-uiTestWriterStalls`, `-uiTestIdeasSlow`, `-uiTestIdeasFail`; Ultra AI sem rede:
    `-uiTestUltra` (+ `-uiTestUltraAllowed`, `-uiTestUltraReviewFails`, `-uiTestUltraSlow`, `-uiTestUltraScriptsLeft <0…3>`,
    `-uiTestUltraInvite`; DESIGN_PROJECT §57).
  - Tempo e animação: `-uiTestFastAnimations` (padrão do `CueApp.launch`; `animations: true` pede as reais), `-uiTestStarTransition`,
    `-uiTestWelcomeOpening`, e os que congelam uma cena num segundo (`-uiTestWelcomeAt`, `-uiTestProAt`, `-uiTestChapterAt`, `-uiTestStoryAt`,
    `-uiTestSendOffAt`, `-uiTestFirstStar`, `-uiTestMilestone <n>`).
  - `-uiTestCatalogue <seção>` (transition, writing, universe, sky, inspire…) e `-uiTestSceneCapture on|off` (`DESIGN_PROJECT.md` §26).
  - Acessibilidade: `-uiTestDifferentiateWithoutColor` (Diferenciar sem Cor ligado em todas as telas, folhas e capas inclusive; também sem `-uiTestInMemory`).
- **Idiomas:** `LOCALIZATION.md` (três idiomas independentes, terminologia, RTL). Todo texto novo entra nos 20 idiomas dos String Catalogs e em `pt-PT` sempre; `es-419`, `en-GB` e `fr-CA` quando a região diz diferente.
- Compras são testadas localmente com `Cue StudioTests/Fixtures/CueStudio.storekit` (selecionado no scheme; `StoreManagerTests` o usa num `SKTestSession`). Em Debug, uma instalação nova volta a ter as 3 exportações
  grátis (o contador fica no Keychain; `UsageQuotaService` o zera no primeiro lançamento, `DefaultsKey.installLaunched`). Release não zera.

### Testes no aparelho (opt-in)

Sempre `CUE_DEVICE="<iPhone>" scripts/test.sh device <Suite>`: um conjunto por vez, iPhone desbloqueado e com a tela acesa (o modelo da Apple é
limitado em segundo plano e dois conjuntos de fala disputam os 5 idiomas; bloqueado, o script para na hora, senão o `xcodebuild` esperaria o
desbloqueio para sempre). O script liga a variável `TEST_RUNNER_CUE_…` certa. Um teste de
aparelho tem 5 minutos, por isso os conjuntos pegam poucos casos por execução (variáveis `TEST_RUNNER_CUE_…` de cada suíte). Um idioma que o
aparelho não roda aparece como **não validado** (teste cancelado), nunca aprovado.

| Assunto | Suítes | Onde ficam os resultados |
|---|---|---|
| Fala (o Simulator não roda o reconhecimento) | `VoiceFollowingSpeechTests` (inclui `availabilityOnThisDevice()`), `VoiceFollowingRelockDeviceTests` (numa take, o dedo para trás e para a frente, ⤒, Pause e ▶, Selfie ⇄ Studio: em quanto tempo o Voice acha a voz de novo; `TEST_RUNNER_CUE_PROMPTER_LOOK=firstUse|smallest|largest`), `VoiceFollowingJumpBackDeviceTests` (ler até o meio, ⤒ ou o dedo ao topo, reler: quantas vezes o texto voltou ao lugar antigo; `_JUMP_TRIES`, `_JUMP_CUTOFF=off` mede sem o corte, `_SPEECH_TRACE=1` imprime cada resultado), `VoiceFollowingScriptEndDeviceTests` (ler até o fim, falar 10 s fora do roteiro, silêncio, falar de novo, silêncio: o "Stop when script ends" só conta depois que o criador para de falar), `VoiceFollowingLatencyTests`, `CaptionSpeechTests`, `SpokenLanguageDeviceTests` (idioma falado num vídeo sem roteiro), `SpokenLanguageScoresDeviceTests` (as notas de cada reconhecedor, de onde saem os limites), `CaptionLanguageDeviceTests` e `CaptionRegionDeviceTests` (legendas pedidas como um criador pede, com o iPhone em outro idioma ou região; `TEST_RUNNER_CUE_REGIONS=en-TR`), `SpontaneousSpeechDeviceTests` (pessoas falando sem roteiro; os áudios do Mozilla nunca entram no repositório: ficam em `Documents/SpokenEval` durante a rodada, `TEST_RUNNER_CUE_SPONTANEOUS_LANGUAGES=tr,en`), `RecognizersAtOnceDeviceTests` (quantos reconhecedores o iOS deixa ouvir ao mesmo tempo), `SpeechModelDownloadDeviceTests` (o primeiro download de um modelo; `TEST_RUNNER_CUE_MODELS=ru-RU`), `EditByTextDeviceTests`, `SpeechResultsDeviceTests` (o que os dois reconhecedores dão, resultado a resultado). Voz: `TEST_RUNNER_CUE_SPEECH_VOICE=synthetic` (padrão, vozes do sistema), `human` (4 leituras de pessoas por idioma, `Fixtures/Speech/Human`: FLEURS; en-GB do OpenSLR 83, pt-PT e fr-CA do Common Voice 27.0; es-MX lê as de es_419) ou `both`; `TEST_RUNNER_CUE_SPEECH_LANGUAGES=ko-KR,pt-BR` roda só esses | `LOCALIZATION.md` §5 |
| Legendas como um criador usa | `FirstVideoCaptionsDeviceUITests` (`device-ui`, `TEST_RUNNER_CUE_FIRST_VIDEO=1`: do primeiro voo às legendas do primeiro vídeo, com alguém ou o Mac lendo o roteiro em voz alta quando o log diz `CUE SPEAK`); `SpeechWithoutPermissionDeviceUITests` (`device-ui`, `TEST_RUNNER_CUE_SPEECH_PERMISSION=1`); `CaptionTranslationDeviceUITests` (`device-ui`, `TEST_RUNNER_CUE_TRANSLATION=es-ES,ja-JP`: cada idioma traduzido duas vezes; o log diz quais o iPhone tem e quais baixaria); Ajustes › Desenvolvedor › Enable UI Automation | `LOCALIZATION.md` §5, `DESIGN_PROJECT.md` §41 |
| Apple Intelligence | `LanguageModelDeviceTests`, `ScriptGenerationFlowDeviceTests`; o estudo da Ultra de 04/11 escrito pelo Apple Intelligence: `AppleStudyDeviceTests` (pedidos em `CUE_APPLE_STUDY_JOBS`, por `tools/ultra/study/apple_run.py`) | `LOCALIZATION.md` §5 |
| My Cue Voice e roteirista | `VoicePersonaDeviceTests` (`tools/voice/collect_runs.py`, `make_pairs.py`), `PromptBudgetDeviceTests`, `WritingImportDeviceTests`, `PlatformLengthDeviceTests`, `LengthVariantsDeviceTests`, `ScriptToolsDeviceTests`, `ScriptToolsQualityDeviceTests` (o Improve em 23 roteiros reais da Ultra AI, do Apple Intelligence e à mão, no aparelho e no PCC; `TEST_RUNNER_CUE_TOOLS_QUALITY_TOOLS`, `_SCRIPTS`, `_ROUTES`, `_KINDS` (whole, selection, version), `_RUN`; `tools/script_tools/collect.py`, `report.py`), `IdeaRelevanceDeviceTests`, `IdeaSuggestionsDeviceTests`, `CreatorDayDeviceTests`, `InspirationDeviceTests`; a biblioteca de ideias sem IA, escrita uma vez pela Ultra AI: `IdeaLibraryDeviceTests` (`TEST_RUNNER_CUE_IDEA_LIBRARY_LANGUAGES=pt`; `tools/ideas/collect_library.py`, depois `stage`, `IdeaLibraryBuildTests` e `install`, como diz o arquivo) | `DESIGN_PROJECT.md` §4, §23, §30 |
| Qualidade de roteiros e ideias (PT/EN/ES/FR e as quatro variantes, voz completa, meia e sem voz) | `ScriptQualityDeviceTests` (`TEST_RUNNER_CUE_QUALITY_RUN=<nome>`; as variantes pelo nome em `_LANGUAGES`, `_LOCALE_PHRASE=off` tira a linha de região; `tools/quality/collect.py`, `report.py`; reaplicar a lógica pura nos textos: `QualityReplayTests`) | `DESIGN_PROJECT.md` §4.1 |
| Quick edit | `RealTakeCopyWorkflowUITests` (`device-ui`, `TEST_RUNNER_CUE_REAL_TAKE=<arquivo em Takes>`, `_UNSCRIPTED=1` como take sem roteiro, `_LANGUAGE=pt` confere o idioma das legendas: uma cópia em memória, do Clean up ao Done, sem exportar); `QuickEditPreviewLatencyTests`; `TextEffectDeviceTests` (os seis efeitos de texto: pintura, cada quadro da entrada, a imagem que um gesto pega, a alça lateral, três ao mesmo tempo em tempo real); `LongTakeDeviceTests` (take de 30 min com 600 legendas: editor, rascunho, prévia, Studio Voice); `SkinSmoothingDeviceTests` e `BackgroundDeviceTests` (Vision de verdade; foto de retrato em `Documents` do app via `xcrun devicectl device copy to … --domain-identifier com.cuestudioteleprompter`, `TEST_RUNNER_CUE_SKIN_MEDIA=Documents/skin.jpg`) | `DESIGN_PROJECT.md` §20, §29, §31, §42 |
| Desempenho | `PerformanceDeviceUITests` (`TEST_RUNNER_CUE_PERF=1`, `device-ui`: abertura a frio, rolagem sobre o céu, editor pronto, universo; métricas do XCTest); `EditorExportDeviceTests` (tempo da exportação de uma montagem em 1080p e 4K e um quadro de transição em cada tamanho); `ContinuedTaskDeviceTests` (se o iOS dá a GPU em segundo plano à tarefa de processamento continuado do Cue); `SplitScreenDeviceTests` (quadros por segundo da prévia com tela dividida e o pior caso, exportação; links das takes mais novas, só lidas) | `DESIGN_PROJECT.md` §42, §51 |
| Movimento | `MotionAnalysisDeviceTests` (a análise de movimento) e `EditorMotionDeviceTests` (custo e suavidade da exportação com Follow face e Stabilize), em cópias das takes mais novas | `DESIGN_PROJECT.md` §39 |
| Máscara e Desfocar área | `BlurAreaDeviceTests` (`TEST_RUNNER_CUE_BLUR_E2E=1`: quadros por segundo da prévia com 3 áreas e uma máscara, velocidade do tracking de um rosto, exportação 1080p com áreas; links das takes mais novas, só lidas); `BlurTrackingDeviceTests` (o mesmo script liga a variável; com `TEST_RUNNER_CUE_REAL_TAKE`: ovais sobre o nariz, um olho e a boca seguidas pelo Vision e conferidas quadro a quadro contra os pontos do rosto, quantos quadros diriam "coberto" sem estar); `RealFaceBlurUITests` (`device-ui`, `TEST_RUNNER_CUE_REAL_TAKE=<arquivo em Takes>`: uma cópia da take em memória, Blur area passo a passo com fotos; Ajustes › Desenvolvedor › Enable UI Automation) | `DESIGN_PROJECT.md` §54 |
| Áudio (Fase 8) | `AudioMixDeviceTests` (`TEST_RUNNER_CUE_AUDIO_E2E=1`: Text to speech em PT/EN/ES nas quatro velocidades ouvido pelo reconhecedor do aparelho, palavras e tempo de cada efeito de voz, tempo para abrir e decodificar cada música da biblioteca) | `DESIGN_PROJECT.md` §56, `AUDIO_LIBRARY.md` |
| Biblioteca e fontes próprias | `CustomFontStoreTests` (registro no Core Text, desenho da exportação), `MediaLibraryStoreTests` (links físicos), sem variável; `ScriptFontDeviceTests` (`TEST_RUNNER_CUE_FONT_E2E=1`, na rede: as 58 famílias de outras escritas baixadas, a espera da exportação, memória, e legendas ouvidas em 8 idiomas desenhadas em todo estilo, família e efeito; folhas em Documents/ScriptFontSheets) | `DESIGN_PROJECT.md` §52, §59 |
| Auditoria de integração (01/11) | `CameraFormatDeviceTests` (a take pedida em 4K60 na frontal e na traseira diz o formato que o arquivo tem de verdade); `CameraMountDeviceTests` (num iPhone novo: a imagem da frontal e da traseira em pé e inteira na prévia e na take; a frontal do iPhone 17 em diante é montada em pé, 0° em vez de 90°); `IntegrationAuditDeviceUITests` (`device-ui`, `TEST_RUNNER_CUE_AUDIT_UI=1`, em memória: contagem e Home, sair da revisão exportando, Save com edição aberta; com `TEST_RUNNER_CUE_REAL_TAKE` (um take com fala; um vídeo em Documents vale, com som PCM, como diz o arquivo), legendas ouvidas com um rascunho aberto e a fila depois do Edit first; Ajustes › Desenvolvedor › Enable UI Automation) | `reports/auditoria-integracao-2026-11-01.html` |
| Gravador sobre a câmera real | `RecorderDeviceUITests` (`device-ui`, `TEST_RUNNER_CUE_RECORDER_UI=1`, em memória: fotos e hierarquia da legenda do quadro, zona segura, recomendação, Aa e microfones sobre a câmera, para `tools/contrast/audit.py`; uma take de verdade gravada para a rede do chip entra em Takes sob ela; Ajustes › Desenvolvedor › Enable UI Automation); `RetakeAudioDeviceTests` (uma take, a revisão tocando-a, Retake: o som da segunda take e os níveis do microfone, em Documents/RetakeAudio.txt); `CameraLifecycleDeviceTests` (a câmera fechada enquanto abre, reaberta, e uma take quando a sessão falha; apaga os próprios clipes); `PrompterSoakDeviceUITests` (`device-ui`, `TEST_RUNNER_CUE_PROMPTER_SOAK=1`, em memória: o gravador aberto e fechado 50 vezes, 20 partes em Selfie e Studio, Steady e Voice, cada passo respondido em 2 s; o texto chegando ao fim de uma parte, uma interrupção (Siri) no meio dela e 4 partes em 4K exportadas com o Cue fora; com `--no-build` e `CUE_DEVICE_OWN_LOCK=1` roda num iPhone enquanto outro roda; compare os `systemCrashLogs` antes e depois) | `DESIGN_PROJECT.md` §22, §28, §63.1 |
| Gravar em partes e emendas | `TakeContinuationDeviceTests` (o script liga `TEST_RUNNER_CUE_TAKE_CONTINUATION=1`: um roteiro em quatro partes lido pela voz do sistema no reconhecimento do aparelho, Stop logo depois da última palavra e um fôlego depois; cada take tem que começar na primeira palavra da parte seguinte; não grava nada nem toca nos takes, roteiros e ajustes do aparelho; linhas `TAKE CONTINUATION`); o laboratório das emendas (o script liga `TEST_RUNNER_CUE_JOIN_E2E=1`; links das takes do aparelho, só lidas, folhas e clipes em Documents/JoinLab): `JoinProbeDeviceTests` (formato de cada take, pausas, quais dividem um roteiro, o que os processadores de quadros do VideoToolbox aceitam; `probe/probe.txt`), `MorphCutDeviceTests` (os quadros do morph cut comparados com quadros reais: SSIM do rosto, nitidez, fluxo óptico, custo; `morph`), `CutFrameDeviceTests` (o par de quadros que `CutFramePicker` escolhe numa pausa contra o corte de hoje: salto do rosto, SSIM, cortes num piscar; `cut-frames`), `ColorMatchDeviceTests` (ΔE2000 da pele e do fundo numa emenda dentro de uma take e entre takes de dias diferentes, e o ganho por canal de `ColorMatch`; `color`), `JoinSoundDeviceTests` (o som na emenda: o corte de hoje, o corte seco e o tom da sala, `RoomTone`, medidos sem ouvir; `sound`), `MorphCutExportDeviceTests` (quanto custam as emendas numa exportação de 30 s em 1080p com 10 e 40 pausas cortadas: sem nada, decididas antes como no editor e decididas na exportação, e o que o `MorphCutGate` diz das pausas reais; `morph-export/export.txt`), `MirroredTakeDeviceTests` (uma gravação guardada espelhada e deitada, feita de 3 s de uma take com rosto numa pasta temporária, fica em pé para as emendas e o rosto é achado) | `DESIGN_PROJECT.md` §5.4, `reports/plano-1-0-3/join-lab` |
| O gravador e o dia de um criador, abusados | `RecorderAbuseDeviceTests` (o script liga `TEST_RUNNER_CUE_RECORDER_ABUSE=1`: a câmera de verdade, 30 takes seguidas, Stop no instante em que o Record chega e duas vezes de uma vez, uma take de três minutos; cada take termina num clipe tocável do tamanho segurado, com as mesmas trilhas, e a câmera nunca fica gravando; cada clipe é apagado na hora; só contagens e tempos, linhas `RECORDER ABUSE`); `CreatorAbuseDeviceUITests` (`device-ui`, `TEST_RUNNER_CUE_ABUSE_UI=1`, em memória: takes paradas no meio e refeitas em Voice e Steady, o obturador tocado duas vezes, 30 takes com duas apagadas e trazidas de volta, o Cue deixado no meio da take, uma take de três minutos, ferramentas do editor empilhadas e Undo/Redo seguidos, exportações em 4K e 1080p com o Cue fora e Share tocado duas vezes, folhas abertas e fechadas rápido, e o maior tamanho de texto com a auditoria de acessibilidade; com `TEST_RUNNER_CUE_REAL_TAKE` e `TEST_RUNNER_CUE_ABUSE_TAKES=<arquivo>,<arquivo>` (nomes em Takes), cópias das takes do dono; o Fotos e a biblioteca nunca são tocados; linhas `ABUSE · <teste> · …`; Ajustes › Desenvolvedor › Enable UI Automation) | `DESIGN_PROJECT.md` §5.4, §22 |
| Diferenciar sem Cor | `ColorCuesDeviceUITests` (`device-ui`; o script liga `TEST_RUNNER_CUE_DWC_UI=1`, também no Simulator com `only`; em memória: cada estado das tarefas comuns, do primeiro voo ao Settings, como o app é por padrão e com `-uiTestDifferentiateWithoutColor`, foto e hierarquia; `tools/contrast/color_cues.py <xcresult>` faz as folhas em cinza, deuteranopia e protanopia e aponta pares selecionado/não abaixo de 3:1 em cinza; Ajustes › Desenvolvedor › Enable UI Automation) | `DESIGN_PROJECT.md` §65 |
| Mídia como um criador | `CreatorMediaUseUITests` (`device-ui`, sem variável: toca as miniaturas do Fotos da galeria do aparelho nos quatro lugares e na biblioteca, na edição de demonstração em memória; Ajustes › Desenvolvedor › Enable UI Automation) | `DESIGN_PROJECT.md` §51 |

## Espaço em disco (não encher o Mac)

Sessões do Claude Code já deixaram dezenas de GB de lixo em builds e simuladores. Para não repetir:

- **Nunca chame `xcodebuild` direto nem crie DerivedData fora de `build/DerivedData`.** Nada de pastas `dd-*`, scratchpad ou
  `/tmp` para builds: use sempre `scripts/build.sh` e `scripts/test.sh` (eles já usam o `build/DerivedData` do checkout).
- **Não crie simuladores nem baixe runtimes de iOS** (`xcrun simctl create`, Xcode › Components). Use o simulador que os
  scripts já definem.
- **Testes em paralelo criam clones de simulador** em `~/Library/Developer/XCTestDevices` (o `du` mostra ~18 GB cada, mas são
  cópias APFS que dividem dados com o original; mesmo assim crescem a cada rodada). `scripts/test.sh ui` e `full` usam **2 clones**
  (decisão do dono, 21/10/2026: a UI caiu de ~113 para ~45 min neste M3 de 16 GB) e os apagam ao terminar (uma rodada parada na fila não toca nos clones da que está rodando); não use mais de 2, e
  `--parallel 1` roda num simulador só. Fora do script, ao terminar uma rodada, rode `xcrun simctl --set testing delete all`.
- **Ao fim de cada sessão, apague o que você criou fora do repositório** (pastas temporárias, capturas, logs grandes) e o
  `build/DerivedData` de worktrees descartados.
