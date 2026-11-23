# Cue no Apple Watch pelo TestFlight: passo a passo

O Series 4 (watchOS 10) não aparece para o Xcode 27, então o relógio não dá para testar com o cabo. O TestFlight resolve: ele instala o app
do relógio pelo app Watch do iPhone, sem parear nada com o Mac.

**O que está pronto:** o branch `feature/watch-testflight`, versão **1.1 (build 1)**, com o app do relógio dentro do app do iPhone. O arquivo
para enviar já está no Organizer do Xcode: `Cue Studio 1.1 (1) 18.43.46.xcarchive`, em `~/Library/Developer/Xcode/Archives/2026-11-23/`.
Para gerar outro: `scripts/build.sh archive` no branch (leva de 5 a 20 minutos e confere o relógio dentro do arquivo no fim).

**A 1.0 não muda.** Ela continua saindo do `main`, versão 1.0, sem o relógio. A 1.1 fica só no TestFlight: nada vai para a App Store
enquanto você não criar a versão 1.1 na App Store e mandar para revisão. O build de teste vale por 90 dias.

## 1. Enviar o arquivo (Organizer do Xcode)

1. Abra o Xcode e vá em **Window › Organizer**.
2. Na aba **Archives**, escolha **Cue Studio** à esquerda e, na lista, o arquivo de 23/11/2026 às 18:48 com a versão **1.1 (1)** (não
   um 1.0).
3. Clique em **Distribute App**, escolha **TestFlight Internal Only** e clique em **Distribute**.
   - Ele só pode ir para testadores internos (você), que é o que queremos, e não precisa da revisão do TestFlight.
   - O arquivo foi assinado para desenvolvimento; no envio, o Organizer assina de novo para distribuição com o certificado que a Apple
     guarda na nuvem para a sua conta. Se ele perguntar como assinar, escolha **Automatically manage signing**.
4. Espere a mensagem de que o envio terminou e clique em **Done**.

## 2. Liberar o build para você (App Store Connect)

1. Em [appstoreconnect.apple.com](https://appstoreconnect.apple.com), abra **Apps › Cue Studio › TestFlight**.
2. O build **1.1 (1)** aparece em **iOS** como "Processing" por 5 a 30 minutos. Você recebe um e-mail quando terminar.
   - A pergunta de criptografia (export compliance) não deve aparecer: os dois apps já dizem no Info.plist que só usam a criptografia da
     Apple. Se aparecer mesmo assim, responda **None of the algorithms mentioned above** (nenhum dos algoritmos).
3. Em **Internal Testing**, clique no **+**, crie um grupo (por exemplo "Eu") e clique em **Invite Testers** para se adicionar.
4. Se o build não entrar no grupo sozinho, abra o grupo, clique em **Add Builds** e escolha o **1.1 (1)**.

## 3. Instalar no iPhone (app TestFlight)

Use o iPhone pareado com o relógio.

1. Instale o **TestFlight** da App Store e entre com o mesmo Apple Account do App Store Connect.
2. Abra o convite do e-mail nesse iPhone (ou o próprio TestFlight) e toque em **Install** no Cue Studio 1.1 (1).
   - Se esse iPhone já tem o Cue instalado pelo Xcode, o TestFlight o substitui pela 1.1. É o mesmo app, então roteiros e takes ficam.

## 4. Fazer o app aparecer no relógio

Deixe o relógio perto do iPhone, de preferência no carregador. Use o primeiro caminho que funcionar:

- **Automático:** se no app **Watch** do iPhone a opção **Geral › Instalação Automática de Apps** estiver ligada, o Cue aparece no relógio
  sozinho alguns minutos depois de instalar no iPhone.
- **Pelo TestFlight:** abra o Cue Studio no TestFlight. Em **App Details** (Informações) aparece um botão para instalar o app do Apple Watch.
- **Pelo app Watch:** **Meu Relógio**, role até **Apps Disponíveis** e toque em **Instalar** ao lado do Cue Studio.

A instalação no relógio pode levar alguns minutos. O ícone é o mesmo do iPhone.

## 5. O que testar no pulso

Antes de começar, ligue as capturas de tela do relógio: app **Watch › Geral › Ativar Capturas de Tela**. Depois, para tirar uma, aperte o
botão lateral e a Digital Crown juntos (a foto aparece no Fotos do iPhone).

O relógio só pede, e a tela dele muda quando o iPhone responde. Para cada item, anote se funcionou e quanto tempo levou:

1. **Sem o gravador aberto:** abra o Cue no relógio. Deve dizer **Prepare no iPhone**.
2. **Pronto para gravar:** no iPhone, toque em **● REC** ao lado de um roteiro da lista (ou abra o roteiro e toque em gravar no pé da
   página), para o gravador ficar aberto, ainda sem gravar. O relógio deve mostrar o nome do roteiro, **Seguir voz** ou **Manual · 1,2×** e o botão vermelho **Gravar**.
3. **Gravar:** toque em **Gravar**. Deve aparecer **Pedindo ao iPhone**, depois a contagem ("Ainda sem gravar") e então **Gravando**, com o
   tempo contando. Confira que o iPhone está mesmo gravando.
4. **Conduzir o texto:** gravando, deslize para a página **Texto**. Teste **Ler/Pausar**, **Voltar 3 linhas**, **Mais devagar/Mais rápido** e a
   Digital Crown para a velocidade exata. O texto no iPhone deve obedecer.
5. **Encerrar:** toque em **Encerrar** duas vezes em até 3 segundos. Deve aparecer **Salvando** e depois **Take salvo**, com o número e a duração.
   A revisão deve abrir no iPhone.
6. **Gravar outro** e **Concluir** na tela de take salvo.
7. **Ensaiar:** na tela de pronto para gravar, toque em **Ensaiar**. O texto deve rolar no iPhone sem gravar; teste pausar e **Concluir ensaio**.
8. **iPhone travado:** com o gravador aberto, trave o iPhone e tente gravar pelo relógio. O relógio nunca pode dizer **Gravando** sem o
   iPhone gravar de verdade. Anote o que aparece (por exemplo **Sem resposta**, **Não começou a gravar** ou **Prepare no iPhone**).
9. **iPhone longe:** deixe o iPhone em outro cômodo (fora do Bluetooth) e abra o Cue no relógio. Deve aparecer **Sem conexão**, com o último
   estado tracejado. Volte para perto e confira se ele se reconecta sozinho.
10. **Vibrações:** uma vibração em cada confirmação (contagem, gravando, encerrado, take salvo, falha). Nada a cada segundo.
11. **Leitura:** os textos e botões do Series 4 são fáceis de ler e de tocar?

## 6. O que me mandar

- O que funcionou e o que não funcionou, pelo número do item acima.
- As capturas de tela do relógio e, se puder, do iPhone no mesmo momento.
- O tempo entre o toque no relógio e a reação do iPhone (mais ou menos, em segundos).
- O modelo do relógio e a versão do watchOS (app Watch › Geral › Sobre).
- Se o app não aparecer no relógio, em qual passo da seção 4 parou e o que a tela mostrava.
