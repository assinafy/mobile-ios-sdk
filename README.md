# Assinafy SDK para iOS

SDK Swift 6.3+ (modo de linguagem 6) sem dependências externas para a API Assinafy v1. Compatível com iOS 16+ e macOS 12+, com APIs `async/await` e adaptadores Objective-C que retornam na fila principal.

[English](README.en.md) · [Referência completa](docs/API_REFERENCE.md) · [Payloads JSON](docs/PAYLOADS.md) · [API Assinafy](https://api.assinafy.com.br/v1/docs)

## Instalação

No Xcode, adicione este repositório como Swift Package, ou declare:

```swift
.package(url: "https://github.com/assinafy/mobile-ios-sdk.git", from: "1.24.0")
```

O produto é `Assinafy`. Importe-o com `import Assinafy`.

## Autenticação

Use uma credencial por cliente. Nunca distribua uma API key em um aplicativo de terceiros.

```swift
let workspaceClient = AssinafyClient(
    apiKey: apiKey,
    defaultAccountId: accountId
)

let userClient = AssinafyClient(
    token: accessToken,
    defaultAccountId: selectedAccountId
)
```

O transporte exige HTTPS/TLS 1.2+, não segue redirecionamentos de token ou revogação e nunca repete uma requisição automaticamente. Respostas são recebidas em partes e limitadas a 50 MiB; use `AssinafyClientConfiguration.maximumResponseSize` quando um ZIP esperado precisar de um limite maior.

## OAuth 2.1 com PKCE

Apps de marketplace são clientes públicos: callback HTTPS exato, PKCE S256, sem `client_secret`. OAuth está disponível somente em produção.

```swift
let publicClient = AssinafyClient(configuration: AssinafyClientConfiguration())
let resource = try await publicClient.oauth.protectedResourceMetadata()
guard let issuer = resource.authorizationServers.first else { throw URLError(.badServerResponse) }
let server = try await publicClient.oauth.authorizationServerMetadata(issuer: issuer)
let request = OAuthAuthorizationRequest(
    clientId: clientId,
    redirectURI: "https://app.example.invalid/oauth/callback",
    scopes: [.documentsRead, .documentsWrite, .accountRead, .openID, .offlineAccess],
    resource: resource.resource
)
guard let authorizationURL = request.authorizationURL(endpoint: server.authorizationEndpoint) else { throw URLError(.badURL) }
```

Abra `authorizationURL` com `ASWebAuthenticationSession` e guarde `request` com o verificador PKCE, o estado e o nonce. A descoberta verifica o emissor. Antes de trocar o código, valide `state`, `iss` e a URL exata de retorno, incluindo os parâmetros fixos da consulta.

```swift
guard let callback = OAuthCallback(callbackURL: callbackURL) else { throw URLError(.badServerResponse) }
let code = try callback.validate(against: request, issuer: server.issuer)
let token = try await publicClient.oauth.exchangeAuthorizationCode(
    .authorizationCode(
        code: code,
        redirectURI: request.redirectURI,
        codeVerifier: request.pkce.codeVerifier,
        clientId: clientId,
        resource: resource.resource
    )
)
```

Se usar `id_token`, valide assinatura, `iss`, `aud`, `exp` e o `nonce` de `request`. Como alternativa, leia identidade com `oauth.userInfo()`. O endpoint de introspecção publicado exige credencial confidencial e não pertence ao app móvel.

Depois da troca:

1. Salve tokens no Keychain.
2. Consulte `userClient.workspaces.list()` e use o ID do workspace autorizado como `defaultAccountId`.
3. Renove uma vez por conexão, sem concorrência. Cada renovação gira o refresh token: persista o novo antes de usar o access token.
4. Se o resultado da renovação for incerto, não reutilize o token enviado; reconecte o usuário.
5. Ao desconectar, revogue o refresh token mais recente uma única vez e apague o armazenamento local.

Tokens OAuth respeitam escopos e não acessam cobrança, ciclo de vida da conta, administração ou API keys.

## Equipes e identidade do workspace

Use `teams.list()` com `OAuthScope.teamsRead` em `scopeStrings`. Proprietários gerenciam equipes e membros com `OAuthScope.teamsWrite`. O alcance das credenciais e a identidade fiscal (`workspaces.identity` e `updateIdentity`) exigem credencial direta do proprietário.

Para restringir o acesso desde o início, defina `teamId` nas opções de upload ou de criação por template. Sem equipe, todo o workspace vê o documento. Use `moveToTeam` em documentos, envelopes e templates. Novos documentos herdam a equipe do template. Para descartar um upload sem cancelar uma assinatura, use `documents.delete(documentId:unassignedOnly:)` com `true`. Uma atribuição existente impede a exclusão com HTTP 409. Um envio agendado ainda pendente não impede a exclusão.

## Fluxo completo de assinatura

O formato padrão é PDF. Para Word ou OpenDocument, defina `options.format` como `.doc`, `.docx` ou `.odt` antes do upload. Aguarde a conversão antes de posicionar os campos. O limite é de 25 MB e 2.000 páginas.

```swift
let options = AssinafyClient.UploadOptions(signers: [
    .init(name: "Pessoa Exemplo", email: "signer@example.invalid")
])
let result = try await workspaceClient.uploadAndRequestSignatures(
    documentData: pdfData,
    options: options
)
```

O helper cria uma atribuição virtual por email. Para controle completo, use `documents.upload`, `documents.waitUntilReady`, `signers.create`, `assignments.estimateCost` e `assignments.create`. Uma falha depois do upload não desfaz recursos já criados. Criação idempotente de signatário pode reutilizar um email sem atualizar seus dados; atualize-o explicitamente.

Para exigir a leitura até o fim, defina `requireScrollToEnd = true` na atribuição. Consulte `signers.getSigningDocument` com `expand: ["require_scroll_to_end"]`. Só passe `scrolledToEnd: true` para `assignments.sign` ou `signers.signMultipleDocuments` após o signatário chegar ao fim de cada documento.

Nos planos pagos, defina `approvers` na atribuição antes da estimativa. Após a verificação, consulte `signers.workflow`. Cada aprovador usa `signers.approve` ou `assignments.decline`. A assinatura começa quando todos aprovam. Uma recusa encerra o processo.

Defina `allowHandoff` na atribuição ou no envelope para permitir uma transferência por signatário elegível. Confira `workflow.handoff` antes de chamar `signers.handoff`. O remetente usa `assignments.previewSignerReplacement` e `assignments.replaceSigner`. Preserve a [ordem dos documentos](docs/API_REFERENCE.md#approvals-and-signer-transfers) e confirme de novo após HTTP 409.

### Métodos de verificação e notificação

| Verificação | Requisitos | Experiência |
| --- | --- | --- |
| `Email` | Exatamente uma notificação Email | OTP validado por `signers.verifyEmail` antes da assinatura nativa |
| `Whatsapp` | Recurso habilitado, telefone e uma notificação Whatsapp | OTP pelo canal Whatsapp |
| `IdDocumentFaceMatchBasic` | Recurso habilitado, CPF e Email ou Whatsapp | Consentimento explícito, documento e selfie; pode exigir revisão do workspace |
| `DigitalCertificate` | Recurso habilitado, CPF/CNPJ, atribuição virtual e signatário sozinho na etapa | Certificado ICP-Brasil A1 ou A3 via página web e Web PKI |

Omita o canal ou passe `[]` para que a API o deduza. Sem os dois métodos, a API usa Email. Calcule o custo com `assignments.estimateCost` antes do envio. Whatsapp, biometria e certificado podem consumir créditos. A1/A3 nunca envia chave privada ao SDK: abra a URL de assinatura no navegador.

No fluxo biométrico, o signatário consulta `signers.identityVerification` e só chama `startIdentityVerification` após consentimento e `canStart`. Preserve o fragmento da URL e trate-a como segredo. `pending_identity_review` permite assinar, mas retém a certificação. O workspace consulta `assignments.identityReview`; imagem e decisão exigem credencial direta do workspace.

Com o código de acesso, consulte `signers.getSelf` para conferir o método de verificação e as imagens salvas. Quando necessário, valide o OTP com `signers.verifyEmail`. Confirme os dados com `documents.confirmSignerData` e chame `signers.acceptTerms` só após o aceite. Essas chamadas omitem a credencial do workspace.

Defina `requireSignatureImage = true` na atribuição, no envelope ou nas opções de template ou de upload para exigir uma imagem na assinatura virtual. Em caso de `SignatureMissing` ou `InitialsMissing`, envie o PNG ou JPEG escolhido pelo signatário com `signers.uploadSignature` e peça nova confirmação. As [regras de imagem](docs/API_REFERENCE.md#signature-images) também valem para envios agendados.
Nos planos pagos, defina `hideSigners = true` nesses mesmos tipos para que os signatários não vejam uns aos outros. Use também `hideSignerCount = true` para ocultar quantos são. A opção não aceita signatários com certificado. Veja [privacidade dos signatários](docs/API_REFERENCE.md#signer-privacy).

Após a confirmação, chame `assignments.sign`. O signatário pode interromper lembretes com `signers.stopReminders`. Acompanhe `signer_signed_document` e `document_ready`. Depois da certificação, chame `documents.downloadArtifact(documentId: id, artifact: .certificated)` com o cliente do workspace.

Para assinar em ordem, numere as etapas de todos a partir de 1, sem lacunas. A mesma etapa permite assinaturas em paralelo. Em `collect`, cada signatário listado precisa ter um campo; `AssignmentField.fieldName` e `fieldRequired` ajustam o campo em um só documento. Use `copyReceivers` para enviar a cópia final a outros contatos.

Em planos elegíveis, defina `reminder` como `.daily` ou `.weekly` na atribuição ou no envelope para até cinco lembretes por email. Antes da verificação, o signatário pode escolher `pt-BR` ou `en` com `signers.setLanguage`. A escolha vale também para convites futuros no workspace.

## Envelopes e assinatura incorporada

Agrupe de 1 a 20 documentos processados com `envelopes.estimateCost` e `envelopes.create`. Cada documento mantém atribuição, status e certificação próprios; cada signatário recebe um convite para o grupo. Não use etapas ordenadas em envelopes. `envelopes.update` altera nome, mensagem ou ordem; `addDocument`, `removeDocument`, `cancel` e `delete` controlam o ciclo de vida. Remover cancela o documento; excluir o envelope exige todos fechados e preserva os documentos.

Defina `idempotencyKey` ao criar uploads, atribuições, envelopes, documentos de template, signers, fields, tags, teams ou workspaces. Salve-o com o payload antes do envio e reutilize ambos após resultado incerto. `maxTotalCredits` limita gastos em atribuições, envelopes, inclusão de documentos e templates; ultrapassar o teto rejeita a operação.

Para um signer incorporado, marque seu ID em `embeddedSignerIds` (ou `TemplateSigner.embedded`), cadastre a origem HTTPS com `workspaces.addEmbedOrigin` e obtenha `assignments.createEmbedSession`. Abra a URL única em iframe na origem cadastrada em até cinco minutos; mantenha credenciais no backend. Não interprete `signing_urls` como códigos: convites por email solicitam acesso, enquanto Whatsapp/incorporados podem ter `url: null`.

Use `getSigningDocument(..., expand: ["envelope"], documentId: ...)` para navegar pelo grupo e `signMultipleDocuments` para assinatura em lote. Quando `isSignerAccessClosed` for verdadeiro, mostre somente status e `certifiedCopy`; `resendCertifiedCopy` envia ao contato original. `downloadCertifiedCopy` usa o token do novo link; links expirados retornam erro 302. O download por código de signatário fornece somente `original`; certificados usam o token de download.

A política do workspace pode suprimir alertas pessoais. Use `auth.getNotificationPreferences` e `auth.updateNotificationPreferences` com `signerEmailFailed` para configurar alertas de falha na entrega do convite por email. Consulte `auth.getPushPreferences` para notificações push. Proprietários controlam `planLimitNear` e `planLimitReached` e podem exigir MFA com `UpdateWorkspacePayload.requireMFA`. Consulte `workspaces.get(..., expand: ["signing_features"])` antes de oferecer um método de assinatura. O consumo exige credencial direta.

## Agendamento e acompanhamento

Use `assignments.schedule` ou `envelopes.schedule` com `sendAt` entre uma hora e 90 dias no futuro. Liste, cancele ou envie agora pelas operações de `assignments`; o envio usa os preços atuais e respeita `maxTotalCredits`. Após resposta incerta, consulte a lista antes de criar outro agendamento.

Use `signerCapacities` na atribuição ou no envelope e `TemplateSigner.signAs` no template. Para assinar em duas capacidades na mesma atribuição, informe também `secondSignerCapacities` para o mesmo ID. Em `collect`, defina `signAs` em cada campo desse contato. `documents.setWatchers` registra até dez contatos para receber o resultado sem assinar. Consulte `documents.signerCapacities` e `documents.notificationHistory`; abertura de email não comprova leitura humana. `envelopes.estimateResendCost` estima um lembrete antes do envio.

## Templates, contratos e campos

- Mapeie os papéis com `TemplateSigner`, estime com `documents.estimateCostFromTemplate` e envie com `documents.createFromTemplate`.
- Em `fields`, defina `choices` e `display` para campos `choice`. Para `checkbox`, use `SignAssignmentField` com `checked:`. Organize documentos com `tags`: associe por `tagIds`, ou por `tagNames` para criar as que faltam.
- `contracts` gerencia termos, renovações, encerramentos e instrumentos de alteração. Envie `updated_at` para controle otimista e preserve a requisição após resultado incerto.
- `documents` expõe atividades paginadas e artefatos `original`, `certificated`, `certificate-page`, `pades` e `bundle`; `documents.cancel` encerra o fluxo sem apagar o documento e seu histórico.

## Retenção de documentos

O proprietário pode consultar `workspaces.documentRetention` e configurar o prazo com `updateDocumentRetention`. Use `documents.keep` para preservar um documento. **Desativar a retenção não recupera documentos ocultos.** Consulte `workspaces.hiddenDocuments` e use `restoreHiddenDocument` antes da eliminação, normalmente 30 dias após a ocultação. [Regras e prazos](docs/API_REFERENCE.md#document-retention).

## Webhooks assinados

Crie endpoints com `webhooks.createEndpoint`. Quando `signing_enabled` estiver ativo, salve o `secret` retornado uma única vez no servidor receptor. Verifique `webhook-id`, `webhook-timestamp` e `webhook-signature` sobre o corpo bruto:

```swift
guard WebhookSignature.verify(
    body: rawBody,
    id: headers["webhook-id"] ?? "",
    timestamp: headers["webhook-timestamp"] ?? "",
    signatureHeader: headers["webhook-signature"] ?? "",
    secret: secret
) else { throw AssinafySDKError("Invalid webhook signature") }
```

`webhooks.testEndpoint` envia um evento de teste sem alterar o estado do endpoint e retorna a tentativa de entrega.

A verificação usa HMAC-SHA256 e janela de 300 segundos. Deduplicate entregas já verificadas por `webhook-id`. Endpoints novos ou alterados exigem HTTPS. A rotação invalida o segredo anterior imediatamente, ou `keepPrevious: true` mantém ambos por 24 horas. Apps OAuth podem rotacionar com `webhooks:write`, mas não ler um segredo existente.

## Objective-C, erros e limites

Todos os métodos públicos assíncronos têm uma forma explícita com completion handler entregue na fila principal. Tipos Swift sem representação Objective-C oferecem overloads por string ou JSON.

Use `APIError.statusCode` e `code` para escolher a próxima ação. Exiba `fieldErrors` junto aos campos afetados. Em caso de `429 FreePlanEmailLimit`, aguarde o prazo de `retryAfter` antes de oferecer novo envio. A estimativa não reserva a cota. Veja [erros e recuperação](docs/API_REFERENCE.md#errors).

## Validação

```bash
swift test -Xswiftc -strict-concurrency=complete -Xswiftc -warnings-as-errors
swift build -c release -Xswiftc -warnings-as-errors
```

Os testes unitários rodam sem rede. Confira os [requisitos dos testes ao vivo](docs/API_REFERENCE.md#live-test-safety-gates) antes de ativá-los. Mantenha credenciais, callbacks privados e destinatários fora do repositório.

## Documentação
- [API_REFERENCE.md](docs/API_REFERENCE.md): todos os métodos, parâmetros, modelos, seletores Objective-C e regras de credencial.
- [PAYLOADS.md](docs/PAYLOADS.md): corpos completos e exemplos sintéticos de resposta.
- [CHANGELOG.md](CHANGELOG.md): histórico de versões.
- [Documentação oficial](https://api.assinafy.com.br/v1/docs): contrato online da API.
