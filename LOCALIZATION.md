# Cue Studio — Languages

Video caption collection: Cue / Impact / Clean / Pop / Editorial (`CaptionTheme`); Brazilian
Portuguese uses **Impacto**, and **Clean** is the collection's proper name in every interface.
The existing text presets and general "Clean" translation are unchanged. Caption settings use
the same 20-language catalog. Bundled font licenses and local glyph fallbacks are documented in
`CAPTION_FONTS.md`; RTL shaping is preserved in the shared renderer.

How Cue handles languages: the architecture, the terminology every translation follows, and what
right to left and longer languages need. Read with `ARCHITECTURE.md` (strings are always localized)
and `DESIGN_PROJECT.md` (Language & Region screen).

## 1. Three languages, kept apart

Cue has three language settings (Settings › Language & Region) and none follows another:

| Setting | What it is | Stored in | Default |
|---|---|---|---|
| **App Language** | Cue's interface | the app's `AppleLanguages` (the list Settings › Cue › Language edits too) | the iPhone's language |
| **Voice Following Language** | what Cue listens for while the creator reads | `DefaultsKey.voiceFollowingLanguage` | Same as Script |
| **Script Language** | what new scripts are written in; each script keeps its own (`Script.language`, ••• › Script Language). A script imported or pasted takes it only when its text is in that language; text clearly in another stays on Auto-detect (`LanguageService.scriptLanguage(forWritten:)`) | `DefaultsKey.scriptLanguage` | Auto-detect |

An iPhone in Italian can run Cue in English for a script in Portuguese (Brazil) read aloud in
Portuguese (Brazil). Changing the app language never changes the other two, never translates a
script and never touches the iPhone's language. `LanguageService` owns the three.

Every language is a `CueLanguage` (`Models/CueLanguage.swift`), the only list of languages in the
app: script/speech locale (`pt-BR`, `zh-CN`, `ar-SA`…, the raw value saved with scripts), interface
localization (`pt`, `zh-Hans`…), native and localized names, English name (for AI instructions),
direction and whether it's written without spaces.

- **Interface:** String Catalogs (`Localizable`, `InfoPlist`, `AppShortcuts`) with
  `String(localized:)` and `LocalizedStringKey`. The pick is written to `AppleLanguages`, so every
  later launch is natively in that language (permission prompts, system sheets, formats, right to
  left). The running app switches at once: `String(localized:)` resolves through
  `String+InterfaceLanguage.swift` in `InterfaceLocale.current` (Foundation's own picks the language
  once per launch and ignores `Bundle` overrides), SwiftUI reads `locale` and `layoutDirection` from
  `RootView`'s environment, and `RootView` rebuilds the screens (`.id`). Navigation that must survive
  lives in `PresentationService` (`settingsPath`), so the creator stays on Language & Region.
  Numbers and dates use `Locale.interface` (interface language, iPhone region, and the digits chosen in Settings ›
  Language & Region › Numbers when the interface writes the iPhone's language: Arabic with Western digits reads « قبل 5
  ساعات » and « 1× », as the system's timers do; `InterfaceLocaleTests`).
- **Voice Following:** `SpeechLanguageRequest` (the Voice Following language, else the script's,
  else detected from the script's text) → `SpeechLocaleResolver` → Apple's on-device
  `SpeechTranscriber` (the original engine, tried first for every language, so English and
  Portuguese are recognized exactly as before), or `DictationTranscriber` from the same
  `SpeechAnalyzer` framework for languages or devices `SpeechTranscriber` doesn't cover. Availability
  is always asked of the device; an unavailable language says so (`SpeechUnavailableReason`) and is
  never swapped for another one: the prompter shows the speed instead of "AUTO" and says the text
  scrolls while the creator talks (`VoiceFollowStatus`). While the one language asked for loads or
  downloads, the prompter says that too. The matching (`ScriptSpeechTracker`) didn't change; the
  words it matches come from `WordTokenizer` (below).
- **Captions and Clean Up:** hear a take in the **script's** language (`LanguageService.captionRequest`:
  the script's own, read from its text on Auto-detect; a take without a script, the Script Language,
  else the iPhone's), through the same resolver and recognizers. Never Voice Following's language:
  when Voice Following listens in another one (picked in Language & Region), Captions say so
  (`SpeechLanguageConflict`) next to the language picker, so the two never disagree silently.
- **The language spoken** (captions and Clean Up, `SpokenLanguageIdentifier`): a take **with a script** is heard in the script's
  language, straight away; a language **picked by hand** always wins. A take **without a script** on Auto is not trusted to be in the
  guessed language: 10 s of its speech are heard in up to four likely ones (`LanguageService.likelySpokenLanguages`: the guess above,
  the language the creator last picked for a video, the iPhone's languages, the interface's, English) and
  `SpokenLanguageJudge` says which was understood, each limit measured on people's voices (§5):
  - *`SpeechTranscriber`'s languages first*: the best understood wins from 0.85, or 0.80 and 0.30 ahead of every other; the guess keeps a
    tie within 0.02 when it was understood itself (0.75). A recognizer writes what it hears in the language it hears it in (Spanish's
    wrote English for an English reading it scored 0.92 against English's 0.91), so one whose text reads as another language drops
    out; Hindi's writes Hindi in Latin letters, which can't be read, so it stays. **English spoken freely** on an iPhone in another
    language wins from 0.50 when the guess's recognizer wrote English too, or from 0.60 when it understood nothing.
  - *Then dictation's* (id, ar, tr, th, vi, nl, sv, da, nb on an iPhone), which rates words on a scale of its own, so each language has
    its own limit (`dictationLimit(for:)`; Indonesian's, which rates none, by the words written). Until 1.0.2 they were never judged.
  - *Nobody understood*: a stretch from the middle is heard (a song, a guest, a greeting at the start), and a likely language's model
    that isn't on the iPhone is downloaded only then. When people talk and no language understood them, captions **ask** in their own
    panel ("Pick the language spoken in this take to caption it."), and the answer is remembered for the next videos. Too little heard to tell
    (music, a few words) keeps the guess.

  The languages compared keep their places among the system's five (`SpeechLocaleReservation`): room is made with the language used
  longest ago, never one being compared nor another variant of the one taking the place (zh-CN and zh-TW share a model), because the
  system's own pick released the language being judged and its model then read as not on the iPhone. The status line says "Finding the
  language you speak…" meanwhile.
- **Two recognizers at once** is all the system runs for an app (iPhone 15 Pro, iOS 27.2, `RecognizersAtOnceDeviceTests`): the third is
  refused (`SFSpeechErrorDomain` 16). Captions open two (the transcriber and the dictation that times its words), so Voice Following
  never listens behind a take's review, and whoever is refused waits for its turn (`RecognizerLimit`). Until 1.0.2 captions asked for
  right after recording with Voice Following failed for that reason.
- **Words:** `WordTokenizer` is the one tokenizer for the script, what Voice Following hears,
  caption transcription and Clean Up. Text with spaces splits at anything that isn't a letter or a
  number (English and Portuguese split exactly as before); Japanese, Chinese and Thai are split
  into dictionary words by `WordSegmenter` (Natural Language), told the language when it's known,
  with digits apart; caption words keep their punctuation ("。" still ends a line). Matching folds
  case, accents and width, Arabic alef/hamza forms, taa marbuta, alef maqsura, vowel marks and
  tatweel, and Hindi nukta and chandrabindu; Thai and Devanagari vowel signs are letters and stay.
  Numbers in digits are spelled out in the language (up to 9999: "3" matches "three", "três",
  "三"). Clean Up keeps accents (Portuguese "é" is a filler, "e" never is).
- **Scripts:** `Script.language` (nil = Auto-detect, read by `LanguageDetector`). The prompter reads
  a script in its own direction whatever the interface's (`ScriptDirection`). Translate creates a
  copy in the new language; the original is never changed. AI writing is told the language by its
  English name (`ScriptPromptBuilder.languageRule`).

Nothing here has a server, an API key or a cost per use: speech recognition, language detection and
word segmentation all run on the device with Apple's frameworks.

## 1.1 What a device does in each language (capabilities)

Six things depend on the language, and the device answers each on its own: **interface** (the String
Catalogs), **Apple Intelligence writing** (generation, rewriting, hooks, ideas, tagging, translating a
script), **dictation**, **Voice Following**, **captions** (and Clean Up) and **translating captions**. None implies another. On a
Mac with Apple Intelligence (macOS 27), `SystemLanguageModel.supportedLanguages` lists 24 locales and
leaves out four of Cue's languages: **Hindi, Indonesian, Arabic and Thai**; all four have speech
recognition. `LanguageCapabilityService` (`Managers/Language`) is the one place that asks, behind
`LanguageCapabilityChecking` (Apple's answers in `AppleLanguageCapabilityChecker`; tests give a list):

- an answer is **supported**, **not installed** (supported; the model downloads or finishes preparing) or
  **unavailable** with a cause (language not supported, device not supported, turned off, interface variant
  not translated: `FeatureSupport`);
- answers are kept, two screens asking at once share one question, "not installed" and "turned off" are
  asked again after 30 s, the rest only when the system version or the iPhone's languages change;
- nothing is ever downloaded to find out. A failed speech-model download isn't retried for 30 s
  (`DownloadCooldown`);
- one feature failing never turns another off: a language without Apple Intelligence still has its
  speech models, and a script in it can still be prompted from the teleprompter.

**Apple Intelligence** (`ScriptAIService`) asks `AIModelPlanner` before anything is sent, with every
language of the request (a translation needs the source *and* the target): the device model's own
`supportsLocale`, never the languages Cue's interface speaks. No model that doesn't write the languages is
tried or fallen back to (`AIPlan`). The failures are told apart: language not written (`unsupportedLanguage`,
or `unsupportedTranslation` naming the pair), model still preparing, device not eligible, Apple Intelligence
off, too long, cancelled (silent). A result that comes back in another language (a polish answered in
English, a translation handed back untouched) is refused and the script left as it was
(`OutputLanguageCheck`; only when the text is long enough and Natural Language is sure). Translating has no
default target. **What can't be drafted is told before anything is sent, and never by opening an empty draft**
(`DraftingAvailability`, `writer.drafting(in:)`): Cue's own Apple Intelligence switch first, then the planner's order (device, Apple
Intelligence off, the language, model preparing). The language is the **script's**: the Script Language when one is set (the
Scripts dock then shows the reason in its note and its "Write it" state, and Language & Region marks the languages the model
doesn't write); on Auto-detect the idea's own, judged only when it is sent (never the interface language as a guess), and then
the idea stays in the field and a toast gives the reason with "Write it". An answered comment is read in the comment's language;
ideas (interface text) in the interface's, and a language the model doesn't write ideas in is never asked. `ScriptAIService`
still builds a format's structured draft when no model can take a `.format` request, but no screen sends one today (every
request from the app is a prompt). **Private Cloud Compute is enabled** for the approved entitlement.
Local tasks defer cloud-language checks until fallback is needed; cloud lookups are bounded to three seconds. Each actual attempt prepares its own
voice payload and context, and generated ideas are checked for their output language before entering the pool.
For route-specific quality measurements, `TEST_RUNNER_CUE_QUALITY_MODEL=onDevice|privateCloud` selects the model; the recorded actual route must match.

The frozen intent benchmark is prepared for later device validation: 24 synthetic PT/EN/ES prompts in
`Cue StudioTests/Fixtures/ScriptQuality/intent-cases.json`, all within the dock's 200-character limit. Simulator contracts verify inputs, not generation quality.
When device execution is authorized, select **one case per invocation**, for example:

```sh
CUE_DEVICE="<iPhone>" TEST_RUNNER_CUE_QUALITY_RUN=intent-baseline \
  TEST_RUNNER_CUE_QUALITY_MODEL=privateCloud TEST_RUNNER_CUE_QUALITY_INTENT_CASE=pt-BR-tutorial \
  scripts/test.sh device 'ScriptQualityDeviceTests/writesAnIntentBenchmarkCase()'
```

Collect with `tools/quality/collect.py`, then run `python3 tools/quality/check_intent.py <quality-run.json>`.
Literal presence is only one deterministic check. Auto direction, distinct points, grounded facts, voice and absence of unwanted CTA require review of the real output.
Missing/failed generation never passes, and the checker always leaves semantic quality `not_validated`. Twenty-eight real PCC outputs are saved in quality-run-pcc fixtures. Eight guarded outputs passed their software checks; exact required wording passed in PT/EN/ES. These checks do not approve semantic quality.
PCC samples leave tokenizer counts empty because this SDK exposes that tokenizer only for the on-device model. Older reports remain `legacy`.
Physical PCC execution is confirmed on iago Lima iphone. Overall content quality remains unapproved: awkward phrasing, weak distinctions and unsupported details still need review. Other languages remain physically unvalidated. See reports/PCC_HANDOFF_2026-10-28.md.

**No dashes in what the model writes** (§2.1). Every instruction (script, rewrite tools and hooks, block lengthening, ideas)
carries `ScriptPromptBuilder.punctuationRule`, and whatever still comes back goes through `DashRewriter`
(`Managers/ScriptAI/Cleaning/`) inside `ScriptPromptBuilder.clean` / `cleanTitle`, which see only model output, before the
language and voice checks: a dash between two parts becomes the language's comma, colon or full stop (connectors, a short head
before it, a list after it, two full clauses), a pair becomes commas, a line-leading mark or dialogue dash is dropped, a range
is said in words (`%1$@ to %2$@` in the text's language), a spaced ASCII " - " between words counts as a dash. Each language's
marks come from `DashPunctuation` (French space before the colon, 、/，/، /। where they belong, no capitals where the script has
none, Thai spaces). Never touched: hyphens in words, `5 - 3`, −, ー, 〜, links, handles, stage cues, and the creator's words the
model had to repeat (`ScriptRequest.preservedPhrases`: catchphrases, a brand's must-say line, link and code, the idea's opening
line; in a rewrite, every sentence of the creator's that holds a dash, so one the model kept word for word keeps it). Parts a
rewrite leaves as written never pass through it; a translation is cleaned in full. Drafts are not shown while they are
written (the page replays the finished, cleaned text). Ideas saved by older versions are cleaned when restored; Logbook
notes are the creator's and stay.

**Regional variants.** The 20 languages above have a translated interface, each localization the language alone
(`es`, `fr`, `pt`…) except the two Chinese scripts: iOS prefers English over a localization whose region doesn't
match, so with `pt-BR` an iPhone in pt-PT with English second opened Cue in English. With the language alone, de-AT,
zh-HK, nn-NO, ar-EG and the rest reach their language (`LocalizationCatalogTests.aRegionalVariantGetsItsLanguage`);
Malay and other languages Cue doesn't have fall back to English.

Four variants have words of their own, each the base language's text except the strings the region says
differently, which `tools/l10n/<variant>.json` keeps with the base text each was written against:

| Variant | Base | For an iPhone in | Its own strings | Written and reviewed |
|---|---|---|---|---|
| **Latin American Spanish (`es-419`)** | `es` (Spain's: « vídeo », « coche », « cuenta atrás ») | es-MX, es-AR, es-US and the rest of the Americas | Agregar for Añadir, Configuración for Ajustes, video, the preterite (« No se pudo ») | Madrid sweep and Mexico City review, 19/11 |
| **European Portuguese (`pt-PT`)** | `pt` (Brazil's) | pt-PT, and pt-AO, pt-MZ… | about 1,930: formal like iOS in Portugal (imperatives, « o seu », never « você »), guião, guardar, partilhar, ecrã, câmara, Definições; lines said to camera in « tu » | Lisbon writer and reviewer, 20/11 |
| **British English (`en-GB`)** | `en`, the catalogs' source language | en-GB, en-AU, en-IN, en-IE, en-NZ (en-CA gets `en`: `aRegionalInterfaceOpensInItsVariant`) | 127: colour, favourite, -ise, trainers, Mum, pounds | London writer and reviewer, 20/11 |
| **Canadian French (`fr-CA`)** | `fr` | fr-CA | 170: courriel, commandité, magasinage, balado, déjeuner/dîner/souper, Soccer, no space before ? ! ; | Montréal writer and reviewer, 20/11 |

Spain keeps `es`, Brazil `pt`, the US `en`, France, Belgium and Switzerland `fr`. iOS doesn't look a string missing
from a variant up in its base (it shows the English), so `scripts/strings.py variants` writes each variant complete
into every catalog it changes a string of (a copy of the base, or its own string), and `scripts/check-project.sh`
fails when one is out of step (a base string changed without its variant). A catalog a variant changes nothing in
has no localization for it, and iOS reads the base's table (fr-CA in InfoPlist, AppShortcuts and the Watch's; en-GB
in AppShortcuts and the Watch's). Each variant is also in `knownRegions` (the project file), so Settings › Cue ›
Language lists it.

**en-GB's base is the source language.** Most entries have no `en`: their English is the key, and an `en-GB` table
without the string returns the key, which is the English. So en-GB holds only its own strings and a copy of every
entry with an explicit `en` (plurals and keys that aren't their English, which would otherwise show the raw key);
for `strings.py` the base text of a key-only entry is the key.

**A new string** (`scripts/strings.py add`) gives the 20 languages **and `pt-PT` always** (it may be the `pt` text:
then it is a copy, not an own string), because European Portuguese differs in more than a third of the strings and
no word list catches that: `tools/l10n/pt-PT.json` says `"requires": true`, and `add` refuses a key without it. The
other three are given only when the region says the string differently, and must be when the base text has one of
their file's `words` (es-419: Añadir, Ajustes, vídeo…; en-GB: color, favorite, center, -ize…; fr-CA: e-mail, podcast,
shopping, a space before ? ! ;…), unless the key is listed in the file's `keep`.

The interface keeps the variant (`LanguageService.interfaceLocalization`), and so do text written in its language
while the interface is in it (`InterfaceLocale.locale(writing:)`) and the idea library, which reads a variant's own
pack when the bundle has one (`IdeaLibrary-es-419.json`, `-pt-PT`, `-en-GB`, `-fr-CA`, each in its region's words;
the pack's `"language"` is the base).
**The four variants are languages of their own** (`CueLanguage.englishUK`, `.spanishMexico`, `.portuguesePortugal`, `.frenchCanada`,
each right after its base; `base`, `isRegionalVariant`). A language the creator picks (Script Language, Voice Following Language, a
script's own, a caption language) is used as picked, and a variant strictly: pt-PT is never written, heard or captioned as pt-BR
(`CueLanguage.accepts`), and a route that doesn't have it says so with the messages every language has ("Apple Intelligence can't
draft in Português (Portugal) yet.", "…isn't available on this iPhone"), never another variant in its place. The twenty languages send
exactly what they sent: `LocaleContractGoldenTests` keeps every prompt, payload, plan and speech request of pt-BR, es-ES, en-US and
fr-FR (`golden-defaults.json`), and what Auto and a regional interface send (`golden-auto-variants.json`, re-recorded and read line by
line whenever a change means to move it).

A language *read from the text* (Auto-detect) keeps the variant of the creator's own language list (en-GB, pt-PT, es-AR:
`CueLanguage.variant(among:)`), else, when the interface is a variant of that language, the interface's (Cue › Language in pt-PT on an
iPhone in English); the device's country never decides. A regional interface stands in for the language the same way (es-419 is
Mexico's Spanish for the `.lproj`, Spanish with the iPhone's own variant for what is written and heard). Route by route:

- **Apple Intelligence**, on the device and in Private Cloud Compute: a picked variant is planned in its own locale; on Auto the
  variant rides on the base (`ScriptRequest.languageVariant`, and `RewriteContext.sourceVariant` for the page's tools) and is kept on
  a route only where its model writes it (`supportsLocale`). The cloud's answer is cached like the device's (`AILocaleSupport`); a
  cloud lookup that doesn't answer is *unknown*, so that route isn't used this time, and when the device can't take the language
  either the creator reads "taking too long" (`AIPlanFailure.cloudUndetermined`), never "can't draft in this language". The
  instructions name the variant ("Portuguese (Portugal)") and, for a variant only, add "The person's locale is pt_PT."
  (`ScriptPromptBuilder.tellsVariantLocale`; the device run measures it with `TEST_RUNNER_CUE_QUALITY_LOCALE_PHRASE=off`). British
  English is English: never told "not in English", paced as English (`ReadTime` reads the base).
- **Ultra AI**: draft, check and review name the variant as they name a language. The fit says "Language: Portuguese (Portugal);
  keep its spelling, vocabulary and form of address." only when the locale's region isn't the language's own (`UltraFitRequest`).
  Spanish outside Spain gets its own address line in the review: one singular form, tú, vos or usted, never mixed; ustedes for the
  group; never vosotros (`UltraInstructions.editor(addressing:)`). The server is unchanged.
- **Ideas**: on a regional interface they are for the creator's own country, the iPhone list's own entry of the language (es-AR:
  Argentina), else the interface's (es-419: Mexico) (`IdeaLocale`); a route that doesn't write that locale gets the language with no
  country, so an es-419 interface never reads "Spain". A brief from a variant's pack carries the variant.
- **Speech**: Voice Following, dictation and captions ask a picked variant's own locale (en-GB accepts only GB; both recognizers are
  tried). On Auto (`.detect`) the iPhone's variant is heard first and the base after, so a take never loses its captions because one
  variant's model is missing. A transcript keeps the region it was heard in (`pt-PT`, as `zh-Hant`), so captions in pt-BR never reuse
  one heard in pt-PT; Clean up's fillers and caption translation read the language alone. es-ES and es-MX are two of the system's
  five places (`SpeechLocaleReservation`).
- **Translate**: a script may be translated into a variant (pt-BR → pt-PT asks the model for both); caption translation keeps the
  bases, because Apple Translation has no reliable variant pairs.
- **Names** (`CueLanguage.nativeName`): each variant sits right under its language and both name their region (English (United
  States) / English (United Kingdom), Español (España) / Español (México), Português (Brasil) / Português (Portugal), Français (France)
  / Français (Canada)); `englishName`, which prompts use, is unchanged. The App language row names the running `.lproj`
  (`LanguageService.interfaceDisplayName`): "Español (Latinoamérica)" for es-419, and "English", "Español", "Français" for the plain
  interfaces, which serve every region without its own.

Chinese is two writing systems: detection, recognition, captions, translation and the check of AI output all keep Simplified
(`zh-Hans`) and Traditional (`zh-Hant`) apart, and a Traditional script is never heard as Simplified.

**Listening** (`SpeechLocaleReservation`): the system lets an app hold five speech languages at once. Every way
of listening reserves the language it needs, and the oldest other one makes room (captions in a sixth language
used to fail after Voice Following had been used in five).

**To add a language:** a `CueLanguage` case, the language in the three String Catalogs (`scripts/strings.py`) and in
`knownRegions`, its idea pack (`IdeaLibrary-<code>.json`), a sweep case (`LanguageSweepCases`), and a Voice Following script with its
system-voice recording (`tools/speech/`). **To add a variant:** a `CueLanguage` case right after its base (`base`,
`interfaceLocalization`, its native name), `tools/l10n/<variant>.json` (`words`, `keep`, and `requires` when no word list can catch
it), the variant in `VARIANTS` of `scripts/strings.py` and `strings.py variants`, `knownRegions`, `IdeaLibrary-<variant>.json`, a sweep
case, a quality profile (`QualityProfiles`), a Voice Following script and recording, and 4 people's readings when a free set has them
(`human-speech.json`); then re-record `golden-auto-variants.json` and read the diff.

## 2. Terminology

One translation per concept, everywhere (buttons, alerts, accessibility labels). Brand and feature
names in **bold** stay in English in every language.

- Brand, unchanged: **Cue**, **Cue Pro**, **Pro**, **Apple Intelligence**, **Private Cloud Compute**,
  **My Cue Voice**, **Selfie**, **Studio**, **TikTok**, **Reels**, **Shorts**, **YouTube**,
  **LinkedIn**, **Stories**, **Instagram**, **Lexend**, and the script page's ✦ **Shape** tool.
- One key, one meaning: a word that means two things gets two English keys (camera *Front* / *Rear* vs. the
  *Back* button; Quick edit's *Ratio* vs. ✦ *Shape*; the apology format's *Closing* section vs. the *Close* button;
  the share sheet's *Post caption* vs. the video's *Caption*), so each language can translate both. When the English must
  stay the same word on screen, the code asks for a key of its own with the English as default
  (`String(inInterfaceLanguage: LocalizedStringResource("step.next", defaultValue: "Next", comment: …))`) and the catalog gives
  that key an `en` value (`scripts/strings.py add` takes `"en"` for such a key). Always through `String(inInterfaceLanguage:)`:
  `String(localized:)` with a resource resolves in the iPhone's language, not Cue's (the SwiftLint rule
  `keyed_string_outside_interface_language` flags it). Split this way (22 Oct 2026):
  - **Format**: the video's frame (Quick edit, Recording setup, Script details) keeps `Format`; the script's format (Scripts
    dock chip, Format sheet) is `format.script`; a file format (HEVC | H.264, Image | video) is `format.file`.
  - **Voice**: the creator's writing voice (dock chip ✦ Voice, My Cue Voice) keeps `Voice`; the prompter's Voice | Steady switch
    (Voice Following) is `scrollMode.voice`.
  - **Quick**: Follow face's pace keeps `Quick`; the prompter's Aa sheet heading (quick settings) is `prompter.quickSettings`.
  - **Line**: the caption animation keeps `Line`; Studio's reading line chip and slider is `studio.readingLine`.
  - **Next**: the button keeps `Next`; the status of the step that comes next (first voyage, onboarding pill) is `step.next`;
    `Next: %@` is My Cue Voice's status heading and Cover studio's button is `coverStudio.next`.
  - **Recording**: the settings (Settings › Recording, the camera sheet's tab) keep `Recording`, a noun (pt-BR *Gravação*, id
    *Perekaman*, nl *Opname*, th *การบันทึก*, vi *Quay video*); a take going on now (the remote's state beside Playing / Paused,
    VoiceOver on the REC pill) is `status.recording`, the live form (pt-BR *Gravando*, it *In registrazione*, nl *Neemt op*, th
    *กำลังบันทึก*), the words the Watch's own `Recording` says during a take (17 Nov 2026, native review).
- Voice: talk to one creator (pt-BR *você*, es *tú*, fr *vous*, de *du*, it *tu*, id *kamu*,
  tr *sen*, vi *bạn*, zh *你*, ar the singular, hi *आप*, nl *je*, sv *du*, da *du*, nb *du*; ja and ko
  polite and neutral), short sentences, no jargon.
- Two pairs never share a word, because they sit on the same screens: **Record / Save** (fr
  *Filmer* / *Enregistrer*, tr *Kayıt* / *Kaydet*, th *อัด* / *บันทึก*) and **Trim / Crop** (es
  *Recortar* / *Encuadrar*, pt-BR *Aparar* / *Recortar*, id *Pangkas Durasi* / *Pangkas Bingkai*, tr
  *Kısalt* / *Kırp*, vi *Cắt độ dài* / *Cắt khung*, ja *トリム* / *クロップ*, ar *تشذيب* / *اقتصاص*). Each word follows what the
  control does: Trim shortens a clip in time, Crop frames the picture, Split divides a clip in two, Cut removes (text, or
  words from the video) and "a cut" is the point between two clips (ar *قص* removes, *قطع* is the cut point, *تقسيم* splits;
  ja *カット* for both, *分割* splits; ja *トリミング* still reads right where a sentence means trimming text, and *切り抜き* is a
  cutout, not a crop).
- Terms the owner settled from the review (22 Oct 2026): de Voice Following is *Stimme folgen*, a verb phrase, so a
  sentence names it in quotes („Stimme folgen“ ist an) instead of using it as a noun; hi Settings is *सेटिंग्ज़*, Apple's
  spelling, everywhere the plural appears (the singular *सेटिंग* stays); es Color key is *Croma*.
- Arabic calls the hook *الافتتاحية* (the opening) and captions *الترجمة النصية*; *الخطّاف* reads as
  a literal fishing hook.
- Performance cues inside scripts are translated with the script text (`[pause]` → pt-BR
  `[pausa]`, ja `[間]`…) and always use ASCII brackets, so the prompter still recognizes them.
  Apple Intelligence on the device is asked for a few cues in the script's language, with the Cues panel's names in it as examples
  (`ScriptPromptBuilder.cueHint(for:)`): with English examples it wrote about one a sentence, most of them in English in pt-BR and
  es scripts. English and Private Cloud Compute keep the English line, whose cues were already right.
  The script editor's Cues panel (`ScriptCue`) offers the nine cues by those names, in the
  interface's language, and inserts them between ASCII brackets; the panel's own name is "Cues" /
  *Indicaciones* / *Marcações* / *Hinweise*…, never a word another tab already uses (pt-BR *Dicas*
  and tr *İpuçları* are Tips).
- **Draft** (what Cue's AI writes) is always the draft word, never "write" or "the script" (10 Oct 2026, the owner's
  message for the whole app: the creator creates and improves, Cue helps and gives the first pass): es *borrador /
  redactar*, pt-BR *rascunho / rascunhar*, fr *brouillon / rédiger*, de *Entwurf / entwerfen*, it *bozza*, ja *下書き*, ko
  *초안*, zh-Hans/zh-Hant *草稿 / 起草*, hi *ड्राफ़्ट*, id *draf*, ar *مسودة*, tr *taslak*, th *ฉบับร่าง / ร่าง*, vi *bản nháp
  / soạn nháp*, nl *concept*, sv/nb *utkast*, da *udkast*. These texts are kept as short as the English (German and French
  run about 30% longer), so each line still fits where it sits.
- "%@ to %@" is a countdown ("18s to 1:00", "12s to monetize"), not a range.
- **Platform**: where a video is posted (TikTok, Reels, Shorts, YouTube, LinkedIn) is one word in each language, the same in
  the platform chooser, the ideal length, the share sheet, the send-off and the universe (owner, 17 Nov 2026). The English
  says *network* in some strings and *platform* in others; both are this one word. Japanese says *SNS*, as Japanese
  creators do. "All your networks" becomes "all platforms" where the possessive would read as translated (tr, vi, th, hi).
- A line in quotes ("“%@”": an idea's opening line, a line said twice in Clean up, a phrase from the creator's writing)
  takes the language's own quotation marks (de „…“, fr « … », ja 「…」), never a verbatim “…”.
- Quick edit's Audio menu holds Studio Voice (the take's own speech, treated), Music and Voice-over, and a video over the
  take has its Sound.
- Type preset names (Cue, Impact, Editorial, Soft, Minimal, Label, Pop) are translated where the
  word has a natural equivalent; **Cue** stays as the brand.

**v27: five more languages** (Dutch `nl`, Swedish `sv`, Danish `da`, Norwegian Bokmål `nb`, Traditional
Chinese `zh-Hant`), for 20 in total. Terminology, in the same order: Take *opname / tagning / optagelse /
opptak / 鏡頭*, Script *script / manus / manuskript / manus / 腳本*, Captions *ondertitels / undertexter /
undertekster / undertekster / 字幕*, Settings *Instellingen / Inställningar / Indstillinger / Innstillinger /
設定*, Record *Opnemen / Spela in / Optag / Ta opp / 錄影*, Teleprompter *Teleprompter / Teleprompter /
Teleprompter / Teleprompter / 提詞機*, Hook stays *hook* in nl/sv/da/nb (zh-Hant 開場鉤子), Voice Following
*Stem volgen / Följ rösten / Følg stemmen / Følg stemmen / 跟隨語音*, Platform *platform / plattform / platform /
plattform / 平台*. Brand and feature names stay in
English as above. zh-Hant uses Taiwan wording (照片, 檔案, 儲存, 螢幕), not the zh-Hans glyph swap. None
of the five is right to left; Traditional Chinese is written without spaces (`WordSegmenter`).
Strings are translated by the model that built the app. In October 2026 every language had an AI review in a native
speaker's role (below); a human native review is still welcome before a public release.

**The standard for every translation** (owner, 17 Nov 2026: the app, the site, the App Store and everything else): it reads as
if a native wrote it there first. A separate reviewer, briefed as a senior native copywriter of that country (not a translator),
checks each text against the English for meaning and claims. It rewrites what is correct but still sounds translated (calques,
jargon, English word order, stiffness) and keeps what already sounds native. pt-BR: "A first draft. Yours to change." is *Um
primeiro rascunho. Mude o que quiser.*, never the calque *Seu para mudar*.

| English | es | pt-BR | fr | de | it | ja | ko | zh-Hans | hi | id | ar | tr | th | vi |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Teleprompter | Teleprompter | Teleprompter | Téléprompteur | Teleprompter | Teleprompter | プロンプター | 프롬프터 | 提词器 | टेलीप्रॉम्प्टर | Teleprompter | الملقّن | Teleprompter | เทเลพรอมพ์เตอร์ | Teleprompter |
| Voice Following | Seguimiento de voz | Seguir voz | Suivi vocal | Stimme folgen | Segui voce | 音声追従 | 음성 따라가기 | 语音跟随 | आवाज़ ट्रैकिंग | Ikuti Suara | تتبّع الصوت | Ses Takibi | ติดตามเสียง | Theo giọng nói |
| Script | Guion | Roteiro | Script | Skript | Copione | 台本 | 대본 | 脚本 | स्क्रिप्ट | Naskah | النص | Senaryo | สคริปต์ | Kịch bản |
| Take | Toma | Take | Prise | Take | Ripresa | テイク | 테이크 | 镜头 | टेक | Take | اللقطة | Çekim | เทค | Cảnh quay |
| Record | Grabar | Gravar | Filmer | Aufnehmen | Registra | 録画 | 녹화 | 录制 | रिकॉर्ड | Rekam | تسجيل | Kayıt | อัด | Quay |
| Save | Guardar | Salvar | Enregistrer | Sichern | Salva | 保存 | 저장 | 存储 | सेव करें | Simpan | حفظ | Kaydet | บันทึก | Lưu |
| Quick edit | Edición rápida | Edição rápida | Montage rapide | Schnellschnitt | Modifica rapida | クイック編集 | 빠른 편집 | 快速剪辑 | क्विक एडिट | Edit cepat | تعديل سريع | Hızlı düzenleme | แก้ไขด่วน | Sửa nhanh |
| Trim | Recortar | Aparar | Raccourcir | Kürzen | Accorcia | トリム | 다듬기 | 修剪 | ट्रिम | Pangkas Durasi | التشذيب | Kısalt | ตัดความยาว | Cắt độ dài |
| Crop | Encuadrar | Recortar | Recadrer | Zuschneiden | Ritaglia | クロップ | 자르기 | 裁剪 | क्रॉप | Pangkas Bingkai | اقتصاص | Kırp | ครอบตัด | Cắt khung |
| Captions | Subtítulos | Legendas | Sous-titres | Untertitel | Sottotitoli | 字幕 | 자막 | 字幕 | कैप्शन | Teks | الترجمة النصية | Altyazılar | คำบรรยาย | Phụ đề |
| Free exports | Exportaciones gratis | Exportações grátis | Exports gratuits | Kostenlose Exporte | Esportazioni gratuite | 無料書き出し | 무료 내보내기 | 免费导出 | मुफ़्त एक्सपोर्ट | Ekspor gratis | عمليات تصدير مجانية | Ücretsiz dışa aktarma | การส่งออกฟรี | Lượt xuất miễn phí |
| Camera | Cámara | Câmera | Caméra | Kamera | Fotocamera | カメラ | 카메라 | 相机 | कैमरा | Kamera | الكاميرا | Kamera | กล้อง | Camera |
| Speed | Velocidad | Velocidade | Vitesse | Tempo | Velocità | 速度 | 속도 | 速度 | स्पीड | Kecepatan | السرعة | Hız | ความเร็ว | Tốc độ |
| Play | Reproducir | Reproduzir | Lire | Abspielen | Riproduci | 再生 | 재생 | 播放 | चलाएँ | Putar | تشغيل | Oynat | เล่น | Phát |
| Settings | Ajustes | Ajustes | Réglages | Einstellungen | Impostazioni | 設定 | 설정 | 设置 | सेटिंग्ज़ | Pengaturan | الإعدادات | Ayarlar | การตั้งค่า | Cài đặt |
| Profile | Perfil | Perfil | Profil | Profil | Profilo | プロフィール | 프로필 | 个人资料 | प्रोफ़ाइल | Profil | الملف الشخصي | Profil | โปรไฟล์ | Hồ sơ |
| Hook | Gancho | Gancho | Accroche | Hook | Gancio | フック | 훅 | 钩子 | हुक | Hook | الافتتاحية | Kanca | ฮุก | Hook |
| Clean Up | Limpieza | Limpeza | Nettoyage | Aufräumen | Pulizia | クリーンアップ | 정리 | 清理 | क्लीन अप | Bersihkan | تنظيف | Temizleme | เก็บกวาด | Dọn dẹp |
| Creator Setup | Configuración de creador | Configuração de criador | Réglages créateur | Creator-Setup | Configurazione creator | クリエイター設定 | 크리에이터 설정 | 创作者设置 | क्रिएटर सेटअप | Setelan Kreator | إعداد صانع المحتوى | İçerik Üretici Ayarları | การตั้งค่าครีเอเตอร์ | Thiết lập nhà sáng tạo |
| Safe zones | Zonas seguras | Zonas seguras | Zones sûres | Sichere Bereiche | Zone sicure | セーフゾーン | 세이프 존 | 安全区 | सेफ़ ज़ोन | Zona aman | المناطق الآمنة | Güvenli alanlar | พื้นที่ปลอดภัย | Vùng an toàn |
| Reading line | Línea de lectura | Linha de leitura | Ligne de lecture | Leselinie | Linea di lettura | 読み取りライン | 읽기 선 | 阅读线 | रीडिंग लाइन | Garis baca | خط القراءة | Okuma çizgisi | เส้นอ่าน | Đường đọc |
| Remote Control | Control remoto | Controle remoto | Télécommande | Fernbedienung | Telecomando | リモコン | 리모컨 | 遥控 | रिमोट कंट्रोल | Kendali Jarak Jauh | التحكم عن بُعد | Uzaktan Kumanda | รีโมตคอนโทรล | Điều khiển từ xa |
| Steady | Constante | Constante | Constant | Gleichmäßig | Costante | 一定速度 | 일정 속도 | 匀速 | स्थिर | Stabil | ثابت | Sabit | คงที่ | Đều |
| Keyframe | Fotograma clave | Quadro-chave | Image clé | Keyframe | Keyframe | キーフレーム | 키프레임 | 关键帧 | कीफ़्रेम | Keyframe | إطار رئيسي | Anahtar kare | คีย์เฟรม | Khung hình chính |
| Music | Música | Música | Musique | Musik | Musica | 音楽 | 음악 | 音乐 | म्यूज़िक | Musik | الموسيقى | Müzik | เพลง | Nhạc |
| Voice (the writing voice, My Cue Voice) | Voz | Voz | Voix | Stimme | Voce | ボイス | 보이스 | 口吻 | आवाज़ | Suara | الصوت | Ses | น้ำเสียง | Giọng văn |
| Background | Fondo | Fundo | Arrière-plan | Hintergrund | Sfondo | 背景 | 배경 | 背景 | बैकग्राउंड | Latar | الخلفية | Arka plan | พื้นหลัง | Nền |
| Color key | Croma | Chroma key | Incrustation | Farbschlüssel | Chroma key | カラーキー | 컬러 키 | 色键抠像 | कलर की | Kunci warna | مفتاح اللون | Renk anahtarı | คีย์สี | Tách màu nền |
| Draft | Borrador | Rascunho | Brouillon | Entwurf | Bozza | 下書き | 초안 | 草稿 | ड्राफ़्ट | Draf | مسودة | Taslak | ฉบับร่าง | Bản nháp |
| Platform (also "network") | Plataforma | Plataforma | Plateforme | Plattform | Piattaforma | SNS | 플랫폼 | 平台 | प्लेटफ़ॉर्म | Platform | منصة | Platform | แพลตฟอร์ม | Nền tảng |
| Language & Region | Idioma y región | Idioma e região | Langue et région | Sprache & Region | Lingua e area geografica | 言語と地域 | 언어 및 지역 | 语言与地区 | भाषा और क्षेत्र | Bahasa & Wilayah | اللغة والمنطقة | Dil ve Bölge | ภาษาและภูมิภาค | Ngôn ngữ & Vùng |

### 2.1 The October 2026 review

Each of the 19 languages was read in full (about 3,500 strings each) by an AI reviewer in the role of a demanding native
speaker who knows Apple's wording, with the code at hand for strings without a comment; 7,410 strings changed (between 6% and 17% per language,
most of them consistency and the rules below; true meaning errors were 1–2% per language). The
tool is `tools/l10n/review.py` (`export` one language, `check`, `apply` only that language's values); each language's
report, with the terms it settled on and the questions left for the owner, is in `tools/l10n/reports/2026-10-<lang>.md`.
Those term lists extend the table above. What the review taught, for every language and every new string:

- **A cue in brackets inside a template uses exactly the cue's own translated name** (`ScriptCueSymbol` recognizes a cue
  by it). The cue "beat" is a short pause in every language (es *pausa corta*, pt *pausa curta*, de *kurze Pause*…).
- **One key, one meaning.** A word with two uses gets two English keys (Front/Rear vs. Back; Ratio vs. ✦ Shape; Closing vs.
  Close; Post caption vs. Caption). Keys still shared and reported for a split: Fade, Fade in, Words, Mono, Pop,
  Reveal, Time, Keep mine, OFF.
- **Placeholders in another order are numbered** (`%2$@ … %1$lld`): unnumbered ones fill in order, and a number in a
  `%@` breaks the string. `LocalizationCatalogTests` fails on a translation that moves unnumbered placeholders of
  different kinds; two of the same kind (`%lld of %lld`) can't be checked by a test, so a reviewer looks.
- **The app never speaks as "I" or "we"**, and never says a video was posted. Buttons where Cue's AI writes (✦ Write,
  Draft my reply, Write the ad) use the draft word too.
- **No dashes, in any language** (owner, 22 Oct 2026, final): no em dash, en dash, horizontal bar, figure dash or their
  small and fullwidth forms, in the interface, notices, help, notifications, accessibility, the examples, templates and
  scripts Cue gives, and in everything Apple Intelligence writes. Each language rewrites with its own punctuation (a full
  stop, a comma, a colon, parentheses, " · " between two short facts), never a hyphen in the dash's place and never two words
  glued. A range is said in words: `DurationText.range` reads the key `%1$@ to %2$@` (pt *1:00 a 1:30*, de *1:00 bis 1:30*,
  ja *1:00〜1:30*, hi *1:00 से 1:30 तक*); "%@ to %@" stays the countdown. Hyphens inside words, the minus sign (−), Japanese ー
  and 〜, URLs and identifiers are other characters and stay. Text the creator wrote or imported is never changed for it.
  `LocalizationCatalogTests.noStringHasADash` fails on a dash in any of the 20 languages; the AI side is below (§1.1).
- **Feature names stay in English** like the brand: ✦ Smart, ✦ Shape, Selfie, Studio, My Cue Voice, Cue Voice, and the
  Clean caption collection. **My Cue Voice** stays a proper name.
- **Studio Voice is translated** (owner, 22 Oct 2026): it describes Quick edit's voice treatment (enhancement and noise
  reduction), so each language says what it is: pt *Voz de estúdio*, es *Voz de estudio*, fr *Voix studio*, de *Studio-Stimme*,
  it *Voce da studio*, ja *スタジオ音声*, ko *스튜디오 음성*, zh-Hans *录音棚人声*, zh-Hant *錄音室人聲*, hi *स्टूडियो आवाज़*, id
  *Suara Studio*, ar *صوت الاستوديو*, tr *Stüdyo Sesi*, th *เสียงสตูดิโอ*, vi *Giọng studio*, nl *Studiostem*, sv *Studioröst*, da/nb
  *Studiostemme*; sentences around it follow the word's grammar (hi *आवाज़* is feminine).
- **App icon names are translated** (owner, 22 Oct 2026): First Light, Deep Space, Constellation and Aurora are names the
  creator reads in Settings › Personalize and in the milestone that opens each one, so every language gives them a natural
  name (pt *Primeira Luz, Espaço Profundo, Constelação, Aurora*; es *Primera Luz, Espacio Profundo, Constelación, Aurora*;
  ja *最初の光, 深宇宙, 星座, オーロラ*…). Only the names shown change: `AppIconChoice`'s cases, the asset names and the
  milestones stay. A message that places the name next to the word "icon" puts it where a several-word name still reads
  (da *ikonet %@*, not *%@-ikonet*).
- **A language's name may already contain the word "language"** (vi *Tiếng Anh*): a template never adds it again.
- **Lines the creator says to camera** (templates, starters) avoid a gendered first person where the language marks it
  (hi), and address the audience the way creators do (fr *vous*); the interface keeps the register above (ko 해요체
  throughout, 합니다체 only in the system permission prompts).
- Languages Apple Intelligence doesn't write (id, th, hi, ar) are translated faithfully like the rest; the app explains
  before anything is drafted (§1.1).

## 3. Right to left and longer text

- Arabic: SwiftUI mirrors the layout from the environment (`layoutDirection`); directional SF
  Symbols (`chevron.forward`, `chevron.backward`) flip on their own, and nothing uses left/right
  where leading/trailing is meant. Media never mirrors: the Quick edit timelines, layer tracks and
  video run left to right, as time does, and a clip's name starts beside its clip's start in every language
  (`TimelineContentView`: a name in Arabic went to the clip's far end, off screen). The prompter follows the script's
  direction, not the interface's.
- Spelling kept one way across the app, decided by native reviewers (20/11): Hindi writes ज़ and फ़ with the nukta and क़, ख़, ग़
  without (Central Hindi Directorate: « ज़्यादा », « फ़ोन », « खुद », « आखिर »), interface and idea library alike; Arabic writes
  tanwīn as ًا (as iOS), none on a counted noun, one space in « الـ iPhone », and shadda only where it prevents a misreading
  (« الملقّن », but « قص », « معدل »).
- German, French and the other longer languages: labels wrap or shrink (`minimumScaleFactor`)
  instead of clipping; buttons keep their height and grow in width; chips flow (`FlowLayout`); fixed
  label widths are minimum widths.
- Japanese, Chinese and Thai have no spaces between words: word counts, reading time and Voice
  Following use `WordSegmenter` (Voice Following, captions and Clean Up through `WordTokenizer`).
- Pieces that read left to right by themselves (a resolution, a ratio, "30 fps", a network's name) listed with " · " are
  isolated (`BidiText.list`), in the interface's direction: « تم التصدير · 1080P · 9:16 » meets 1080P first from the right,
  and a line that starts with a Latin piece ("1080p · captions on") no longer takes that piece's direction. Without it the
  Unicode algorithm glued the Latin pieces into one left-to-right run. A text with no letter of its own ("×3 ›", "›") reads
  in the layout's direction (`BidiText.reading`): « ‹ 3× » in Arabic. A disclosure arrow is `chevron.forward`, never
  `chevron.right`; arrows that mean time (previous line, next keyframe, one frame back) stay left and right, in controls kept
  left to right (`keepsLeftToRight()`). `BidiTextTests` measure where Core Text draws each piece.
- Arabic: the prompter reads the script right to left (`ScriptDirection`), and Voice Following
  matches it whatever the interface's direction; only the text's layout mirrors, never the reading
  guide, the timeline or the video.
- Counts: a string with a number that counts something ("3 lines deleted", "Found 1 pause") varies by plural in the String
  Catalog (Xcode's "Vary by Plural"; `scripts/strings.py add` takes the forms as an object: `{"one": …, "other": …}`, Arabic
  `zero`, `one`, `two`, `few`, `many`, `other`; one plain string for the languages with one form: Japanese, Korean, Chinese,
  Thai, Vietnamese, Indonesian). The code writes the count once (`String(localized: "\(count) lines deleted")`) and never
  rewrites a sentence or adds a "1 …" key to dodge the plural; a zero with words of its own ("No long pauses") stays a branch.
  Every form keeps the key's placeholders; with a second value (`%@`) the forms number them (`%1$lld`, `%2$@`).
  `PluralStringsTests` reads the editor's counts in the 20 languages. Strings with two counts ("2 of 3 recordings") are left
  without plural variations (they would need substitutions per argument).

## 4. Speech recognition by language

Asked of the device at runtime (`SpeechLocaleResolver`, `SpeechRecognitionManager.availability`),
never assumed. Language & Region shows, under each Voice Following language, whether it's ready on
this iPhone, downloads the first time, or isn't available. An unavailable language can still be
picked (an update or another iPhone may add it); the prompter then says so and scrolls at the set
speed while the creator talks, in that language's place, never in another one.

| Language | Locale | Recognizer (both on-device, Speech framework) | Measured on a Mac with Apple's models |
|---|---|---|---|
| English, Spanish, Portuguese (Brazil), French, German, Italian, Japanese, Korean, Chinese (Simplified) | en-US, es-ES, pt-BR, fr-FR, de-DE, it-IT, ja-JP, ko-KR, zh-CN | `SpeechTranscriber` (the original engine), else `DictationTranscriber` | 100% of the script followed |
| Indonesian, Arabic, Turkish, Thai, Vietnamese, Dutch, Swedish, Danish, Norwegian Bokmål | id-ID, ar-SA, tr-TR, th-TH, vi-VN, nl-NL, sv-SE, da-DK, nb-NO | `DictationTranscriber` (`SpeechTranscriber` didn't offer them on the test Mac or the iPhone) | 100% |
| Chinese (Traditional) | zh-TW | `SpeechTranscriber` | 100% (iPhone) |
| Hindi | hi-IN | `DictationTranscriber` first when the script is in Devanagari: `SpeechTranscriber` writes Hindi in Latin letters, which can't match the script | 100% (0% through `SpeechTranscriber`) |

**Dictating an idea** (the empty Scripts card) uses the same recognizers and the same table, in a
fourth, separate choice: the language the script will be written in (`LanguageService.dictationRequest`:
the Script Language, else the language of what is already typed there when it's three words or more,
else the interface's). Voice Following's language never takes part, and a language this iPhone can't
recognize is said ("Dictation can’t listen in Thai on this iPhone…"), never swapped for another; the
idea can always be typed. Writing without spaces (Japanese, Chinese, Thai) is joined without them.
What was said and what is written can differ only by the recognizer's own mistakes: Cue adds nothing,
and the text can be corrected before it is sent.

Which locales a given iPhone has depends on the model, the iOS version and Apple Intelligence
settings; the table is what the framework offers, and the app checks each time.

On an **iPhone 18 Pro Max (iOS 27)**, 30 Sep 2026 (`VoiceFollowingSpeechTests/availabilityOnThisDevice`,
nothing downloaded): English and Portuguese (Brazil) ready; the other 13 offered and downloaded
the first time they're used; none unavailable. `SpeechTranscriber` for en, es, pt-BR, fr, de, it,
ja, ko, zh-CN and hi (Hindi in Devanagari still goes to `DictationTranscriber` first, see above);
`DictationTranscriber` for id, ar, tr, th and vi. Word-by-word following, captions and latency were later
measured on an iPhone (iOS 27.0.1) in all 20 languages: section 5. The iOS Simulator
lists the dictation locales but can't run either recognizer (no audio format), so Voice Following
shows "This iPhone can't recognize speech" there; real recognition is tested on a device or on a
Mac.

Apple's Speech framework can't tell which language someone is speaking before recognizing it, so
Voice Following has no spoken "auto-detect": it listens in the chosen language, or in the script's
(detected from its text by `NLLanguageRecognizer` when the script is on Auto-detect).
The opt-in `VoiceFollowingSpeechTests` plays a recording of each language
(`Cue StudioTests/Fixtures/Speech/`) through the real recognizer and tracker
(`TEST_RUNNER_CUE_SPEECH_E2E=1`, on a device).

## 5. Evidence by language and feature (iPhone, iOS 27.0.1, 5 Oct 2026)

Run on a real iPhone with Apple's own models, one suite at a time and with the screen kept awake (the model is rate
limited in the background, and two speech suites at once compete for the five language places). Speech is
**synthesized** with Apple's system voices (`Fixtures/Speech`; nl, sv, da, nb and zh-TW were added in this pass: Xander,
Alva, Sara, Nora, Meijia): a technical reference that the recognizers and the timings work, not proof of quality with
every human accent. Everything below is measured; what isn't is under *Not validated*.

| Language | Voice Following: words reached · largest jump | Voice Following latency p50 / p95 (word → text) | Captions: script heard · timing | AI writing |
|---|---|---|---|---|
| en-US | 100% · 1 | 483 / 803 ms | 100% · measured | in language |
| es-ES | 100% · 1 | 407 / 701 ms | 100% · measured | in language |
| pt-BR | 100% · 2 | 330 / 686 ms | 100% · measured | in language |
| fr-FR | 100% · 1 | 489 / 789 ms | 100% · measured | in language |
| de-DE | 100% · 1 | 221 / 646 ms | 93% · measured | in language |
| it-IT | 100% · 1 | 486 / 774 ms | 100% · measured | in language |
| ja-JP | 100% · 2 | 499 / 829 ms | 92% (by letters) · measured | in language |
| ko-KR | 100% · 3 | 249 / 693 ms | 81% (96% by letters) · measured | in language |
| zh-CN | 100% · 1 | 463 / 715 ms | 100% · measured | in language |
| hi-IN | 100% · 5 | 106 / 949 ms | 61% (Hindi dictation drops words) · **estimated** (see below) | not written by the model |
| id-ID | 100% · 2 | 53 / 447 ms | 96% · measured | not written by the model |
| ar-SA | 100% · 2 | −273 / 367 ms¹ | 77% (96% by letters) · measured | not written by the model |
| tr-TR | 100% · 1 | −127 / 161 ms¹ | 95% · measured | in language |
| th-TH | 100% · 3 | 273 / 581 ms | 90% · partly estimated | not written by the model |
| vi-VN | 100% · 1 | 66 / 279 ms | 100% · partly estimated | in language |
| zh-TW | 100% · 2 | 475 / 702 ms | 97% · measured | in language |
| nl-NL | 100% · 1 | 266 / 455 ms | 100% · measured | in language |
| sv-SE | 100% · 2 | 367 / 559 ms | 100% · measured | in language |
| da-DK | 100% · 2 | 400 / 613 ms | 84% · partly estimated | in language |
| nb-NO | 100% · 2 | 301 / 466 ms | 94% · partly estimated | in language |

¹ A negative time means the text reached a word before the recognizer's own time for it ends: the lead
(`SpeechLead`) runs a little ahead of a word still being said. No language moved before speech began, none moved back,
and none ran more than 2 words ahead of the voice (`VoiceFollowingLatencyTests`). Since 15 Oct 2026 the text waits for the first word recognized
after play (`DESIGN_PROJECT.md` §35): measured again on an iPhone 18 Pro Max and an iPhone 15 Pro in all 20 languages, it never moved before speech,
and its first move came 0.85 s (Dutch) to 1.73 s (Turkish) after the voice began (English 1.0 s); word to text stayed as above.

Apple Intelligence ("AI writing"), 16 of Cue's 20 languages written by the on-device model; **Hindi, Indonesian, Arabic
and Thai are not** (`SystemLanguageModel.supportedLanguages`, 24 locales; the app's own check agreed with the model for
all 20). Those four are refused before any request, with a draft to write by hand; their speech features work.
Translation (pt-BR→en, en→de, ja→zh-TW, fr→es) came back in the target each time, and a pair with an unsupported
language is refused naming the pair. From the card, with "Write in my voice": title, body in the idea's language,
no markdown, and the catchphrase present, in en, pt-BR, es, fr, de, ja, zh-TW and nl.

**Found and fixed by this evidence**
- *Captions after Voice Following* failed in a sixth language ("Too many allocated locales, 5 maximum"): captions now reserve
  the language they need (`SpeechLocaleReservation`).
- *Hindi captions* were timed at about half their real moments by the dictation model (10 s of speech finished at 5 s):
  such times are spread over the spoken stretch and marked estimated (`TranscriptTimingCheck`). Spread words used to make a
  line each (an iPad's dictation, or a language picked unlike the one spoken); they now make lines like measured ones.
- *The language spoken* (iPhone 15 Pro, 20 Oct 2026, `SpokenLanguageDeviceTests`, each recording compared from a wrong first
  guess among pt-BR, en, es and its own): found in all 11 languages `SpeechTranscriber` hears (en, es, pt-BR, fr, de, it, ja,
  ko, zh-CN, zh-TW, hi), in 1.0–2.7 s; the language spoken scored 0.86 (hi) to 0.99, the others 0.00–0.75 (0.95 for English
  heard as Spanish, 0.89 for Italian heard as Spanish). The 9 dictation-only languages are not validated. Real takes in
  Portuguese: 0.96 against 0.16–0.68.
- *A Japanese idea written in English* (the creator's English catchphrase pulled the model): refused, then tried once more
  with the language stated firmly; the same for "In my voice". *Scripts a third of the length asked*: the minimum is now
  in the prompt (44 to 82 words before, 89 to 179 after, for 150 to 225 asked). *"Context size exceeded" on short requests*:
  retried once.
- *The iPhone 18 Pro Max's model* (a different model from the 15 Pro's) wrote every script in **English** with "Write in my
  voice" on (English voice instructions, an English catchphrase), in pt-BR, es and ja, even with the language stated in the
  instructions; the check refused them. The language is now also asked for in the request itself, and they come back in the
  language (pt-BR, es, de, ja, nl measured on the 15 Pro; pt-BR and es on the 18 Pro Max, the rest of that run was cut by the
  rate limit below).
- *Rate limit*: after a long run of scripts the model answers "rate limited" for a while. It is told as "needs a short break"
  (new string, 20 languages), never retried at once, never sent to another model.
- *A script that ran on* for 60 s and more before "context size exceeded": the answer is now bounded (three tokens a word of the
  longest script asked) and what had arrived is kept when there is enough of it (two blocks and half the words).
- *An empty answer* from the model, now and then, is retried once.
- *Off-script filler* ("so", "and", "the") put the text up to 47 words ahead of the reader in a simulated reading; common
  words now count for less (4 words, `VoiceFollowingRobustnessTests`).

### People's voices (FLEURS, iPhone 15 Pro, iOS 27, 24 Oct 2026)

The same suites, played four people's readings a language (two women, two men) from Google's FLEURS
(`Fixtures/Speech/Human`, `human-speech.json`, CC BY 4.0: Conneau et al., 2022) next to the system voice, on the same build
(`TEST_RUNNER_CUE_SPEECH_VOICE=both`). FLEURS is read speech with room noise, numbers and foreign names, not a creator talking
freely; es-ES is read by Latin American speakers, ar-SA by Egyptian ones, zh-TW by Mainland ones (transcripts converted to
Traditional characters). Captions are the share of the script heard (Korean, Japanese, Chinese and Thai by letters); latency is
the shipping settings, word to text.

| Language | Captions heard: system · people (worst) | Voice Following reached: system · people (worst) | Latency p50 / p95: system · people | Language spoken found: people |
|---|---|---|---|---|
| ar-SA | 77% · 82% (≥ 76%) | 100% · 95% (≥ 88%) | -275 / 347 ms · 71 / 450 ms | not judged (dictation) |
| da-DK | 84% · 96% (≥ 91%) | 100% · 100% (≥ 100%) | 389 / 601 ms · 176 / 514 ms | not judged (dictation) |
| de-DE | 93% · 91% (≥ 85%) | 100% · 100% (≥ 100%) | 212 / 623 ms · 302 / 598 ms | 4 of 4 |
| en-US | 100% · 94% (≥ 90%) | 100% · 100% (≥ 100%) | 475 / 797 ms · 383 / 676 ms | 4 of 4 |
| es-ES | 100% · 97% (≥ 95%) | 100% · 100% (≥ 100%) | 403 / 681 ms · 382 / 686 ms | 4 of 4 |
| fr-FR | 100% · 87% (≥ 80%) | 100% · 100% (≥ 100%) | 476 / 777 ms · 508 / 924 ms | 4 of 4 |
| hi-IN | 61% · 76% (≥ 70%) | 100% · 98% (≥ 92%) | 102 / 943 ms · -401 / 211 ms | 4 of 4 |
| id-ID | 96% · 96% (≥ 91%) | 100% · 100% (≥ 100%) | 60 / 433 ms · 129 / 600 ms | not judged (dictation) |
| it-IT | 100% · 99% (≥ 95%) | 100% · 100% (≥ 100%) | 484 / 777 ms · 381 / 609 ms | 4 of 4 |
| ja-JP | 92% · 100% (≥ 100%) | 100% · 100% (≥ 100%) | 479 / 808 ms · 598 / 1048 ms | 4 of 4 |
| ko-KR | 96% · 96% (≥ 92%) | 100% · 100% (≥ 100%) | 228 / 676 ms · -260 / 432 ms | 4 of 4 |
| nb-NO | 94% · 92% (≥ 84%) | 100% · 98% (≥ 92%) | 281 / 462 ms · 241 / 434 ms | not judged (dictation) |
| nl-NL | 100% · 90% (≥ 80%) | 100% · 100% (≥ 100%) | 261 / 434 ms · 248 / 564 ms | not judged (dictation) |
| pt-BR | 100% · 91% (≥ 83%) | 100% · 100% (≥ 100%) | 327 / 665 ms · 324 / 638 ms | 4 of 4 |
| sv-SE | 100% · 93% (≥ 87%) | 100% · 100% (≥ 100%) | 350 / 541 ms · -68 / 356 ms | not judged (dictation) |
| th-TH | 90% · 96% (≥ 94%) | 100% · 100% (≥ 100%) | 284 / 564 ms · 197 / 504 ms | not judged (dictation) |
| tr-TR | 95% · 91% (≥ 78%) | 100% · 100% (≥ 100%) | -26 / 309 ms · 157 / 990 ms | not judged (dictation) |
| vi-VN | 100% · 95% (≥ 82%) | 100% · 100% (≥ 100%) | 54 / 279 ms · 320 / 517 ms | not judged (dictation) |
| zh-CN | 100% · 88% (≥ 73%) | 100% · 99% (≥ 95%) | 446 / 692 ms · 537 / 986 ms | 4 of 4 |
| zh-TW | 97% · 95% (≥ 90%) | 100% · 100% (≥ 100%) | 476 / 689 ms · 593 / 892 ms | 4 of 4 |

- **Sync** (captions): no caption starts before the voice or ends after it in any of the 80 readings; the first word sits within
  0.25 s of the voice in 75. The other five start later than the loudness reference only because the reading opens with noise
  or a click as loud as speech (two Japanese, two Turkish: the reference fails there, not the captions) or a breath (one
  Norwegian, 0.36 s).
- **Found and fixed by these voices** (all in the app, measured again after): a room's hiss at −40 dBFS was taken for speech, so
  measured times were spread over it and lost (English) and estimated ones started 2 s before anyone spoke (Hindi, Turkish,
  Vietnamese); Korean's first word ran back to 0.00 s, up to 2.4 s before the voice (`TranscriptTimingCheck`). The spoken
  language: German, then Traditional Chinese, were never judged (the system released the language being compared to make room;
  `SpeechLocaleReservation`), and an English reading was taken for Spanish (0.92 against 0.91) until the recognizers' own
  writing counted (`SpokenLanguageIdentifier`): 55 of 55 found, from 50. Edit by text: a word beside the cut was lost in natural
  speech, where the recognizer gives touching words one shared edge; edges now move to the pause between them
  (`WordBoundaries`): English 5 of 5 clean. Portuguese read by people still lost the next word's first sound in 4 of 4: the
  transcriber starts words a median 0.06–0.11 s after the voice, up to 0.3 s ("das" said 7.05–7.13 s, where Whisper and the
  level agree, timed from 7.20 s; dictation from 7.02 s), never leaves a pause between them, and German has the same lag
  (`SpeechResultsDeviceTests`, both recognizers on four Portuguese and two German readings). Where dictation's model is already
  on the iPhone, it now runs in the same pass and the transcriber's words take its times (`DictationTiming`; the words stay the
  transcriber's, which writes better): Portuguese 4 of 4 clean, English and both system voices too, 10 of 10. The pass costs
  0.37 s instead of 0.24 s for a 13.6 s reading; captions in the 20 languages stay inside the recording, in order, and the first
  word as close to the voice. Japanese, Chinese and Thai keep the transcriber's times (the two cut words differently).
- **What the creator sees** (`CaptionReplayTests`: the words this iPhone heard in the 100 recordings, rebuilt into lines with
  the script as a take is, in the simulator): the share of the script's words wrong (letters for ja, zh, th and ko), people's
  readings, as heard → on screen: en 6% → 1%, es 3% → 2%, pt-BR 15% → 6%, fr 10% → 5%, de 6% → 4%, it 1% → 0%, ja 0% → 0%,
  ko 3% → 2%, zh-CN 12% → 11%, hi 28% → 24%, id 4% → 1%, ar 20% → 17%, tr 9% → 6%, th 5% → 5%, vi 8% → 6%, zh-TW 7% → 7%,
  nl 14% → 7%, sv 13% → 13%, da 5% → 4%, nb 11% → 8%; all of them 9.0% → 6.5%. The script's numbers and names took it from
  7.4%: the same number written another way takes the script's writing ("3 thói quen" → "ba thói quen", "3 つ" → "三つ",
  "An 2 00 6" → "An (2006)"), a name heard as other words that sound like it is written as the name ("Jean Carlos disse que
  ela" → "Giancarlo Fisichella"), and a mark the recognizer wrote on its own isn't repeated ("、 、", "。 。"). Against
  10,700 scripts with one to four words swapped for another reading's (the voice said something else), 22 show a word that
  wasn't said, all from the near-miss rule ("المحطة" for "المحيط"); 84 did before, most from a phrase taken for another
  language between Danish, Norwegian and Swedish, which now has to sound like what was heard. The transcriber ended 3 of the
  100 results with its last word twice, first as it guessed it and closing the sentence ("gezeichnet wurde. wurde", "planes
  de vida. viaje."); dictation never did (`SpeechResultsDeviceTests`). The two are one word now (`SettledLastWord`).
- **Another recognizer** (a Mac with Apple silicon, WhisperKit 1.1 running OpenAI's Whisper large-v3 turbo, 632 MB and
  626 MB, and large-v3, 947 MB, on the same 100 recordings with the language given, scored by one rule with Apple's):
  people's words wrong 10.2%, 10.5% and 11.7%, against Apple's 9.4% heard and 7.4% on screen (that scorer's numbers; before
  the numbers and names above). Better in Portuguese, Dutch and Traditional Chinese read by people, worse in most languages,
  and large-v3 lost Turkish (52%). On 10 s of silence or room noise it wrote sentences no one said,
  subtitle credits it learned from video: "ご視聴ありがとうございました", "Legenda Adriana Zanotto", "Textning.nu",
  "ترجمة نانسي قنقر", "请不吝点赞 订阅 转发 打赏支持明镜与点点栏目" (7 of 8 languages with the turbo model, 6 with large-v3), and at
  the end of two readings. Not used.
- **Known limits**: a take in a language whose dictation model isn't on the iPhone is timed by the transcriber alone (no
  download is started for it), so in fluent Portuguese a cut by text can still clip the next word's first sound there.
  Voice Following's first move waits for the first recognized word: 0.9–2.6 s after the voice with people (4.5 s on one Turkish reading opening
  with a name; dictation is slower to its first word). One Arabic reading was followed to 62% in real time (its last words
  came late from dictation; 88% given time). The speaking indicator lit on breaths before the voice in a few readings; the text
  never moved before it.

**Not validated** (do not read the table as "20 languages fully validated")
- The iPhone 18 Pro Max (iOS 27.0): only its availability list (en, es, pt-BR ready; 17 download on first use; none unavailable) and
  Apple Intelligence writing (the same 16 languages written, the same 4 refused) were run; its Voice Following, captions and latency
  runs were cut because the phone locked, and the rest of its Apple Intelligence run by the model's rate limit.
- Quality of the generated text to a native speaker, and the voice's fidelity: only language, structure and length are measured.
- Spontaneous speech, music under the voice and long readings: people's readings (FLEURS) are read sentences of 6–16 s;
  added noise is measured in English only.
- Hindi recognition (61%) and Arabic by words (77%) are the models' own limits; they follow the script, but the text they hear
  is rough.
- Apple Intelligence on other iPhones and OS versions, and Private Cloud Compute (off: no entitlement).
- The interface translations are still by the model that built them, awaiting native review (28 App Shortcuts phrases
  are flagged `needs_review`).
- The four regional variants (pt-PT, en-GB, fr-CA, es-419) were reviewed by an AI reviewer per variant, **no native person**:
  the interface, the idea packs and the scripts below.

### People talking freely (Mozilla Common Voice Spontaneous Speech, iPhone 15 Pro, iOS 27.2, 16 Dec 2026)

Readings are cleaner than a creator talking without a script, so the language spoken was measured again on 165 clips of people answering
a question in their own words (`SpontaneousSpeechDeviceTests`; the clips are never in the repository: their terms forbid sharing them).
"Asks" is the captions panel asking for the language, never captions in a wrong one.

| Spoken | Clips | iPhone in that language | iPhone in English, the language listed too | Words wrong (median) |
|---|---|---|---|---|
| Turkish | 23 | 22 found, 1 asks | 22 found, 1 asks | 12% |
| German | 24 | 24 found | 23 found, 1 asks | 10% |
| Portuguese | 14 | 14 found | 14 found | 10% |
| Thai | 12 | 12 found | 12 found | 4% |
| French | 30 | 27 found, 3 ask | 26 found, 4 ask | 6% |
| Danish | 2 | 2 found | 2 found | — |

- **English** on an iPhone in another language: 59 of 60 found with the iPhone in Portuguese, 59 of 60 in Turkish (46 and 49 before
  English got limits of its own); 7% of the words wrong.
- **A language the iPhone doesn't list** (only English listed) can't be compared: captions nearly always ask. Taken for English without
  asking: German 3 of 24, Thai 2 of 12, Portuguese 1 of 14, the others none.
- Spanish and read clips in five more languages: the next section.

### More languages from Common Voice (iPhone 15 Pro, iOS 27.2, 17 Dec 2026)

The same suite (`SpontaneousSpeechDeviceTests`) on Spanish people talking freely (Spontaneous Speech: 21 clips from 12 speakers, 4–36 s)
and on Common Voice 28 **read** clips, 15 a language (2.7–9 s; Italian from 9 speakers, the others from 15). Read clips are shorter than
a take and cleaner than free talk. Arabic's partial pack holds no clips: not measured. "English unasked" is captions in English for a
take in another language, without asking; numbers in brackets are the same clips before the fix below.

| Spoken | Clips | iPhone in that language | iPhone in English, the language listed too | iPhone in English only | Words wrong (median) |
|---|---|---|---|---|---|
| Spanish (free) | 21 | 20 found, 1 asks | 18 found, 2 ask, 1 English unasked | 20 ask, 1 English unasked (6) | 3% |
| Italian (read) | 15 | 15 found | 14 found, 1 asks | 15 ask (2 English unasked) | 4% |
| Japanese (read) | 15 | 15 found | 14 found, 1 asks | 15 ask | 9% (by letters) |
| Korean (read) | 15 | 15 found | 14 found, 1 English unasked | 12 ask, 3 English unasked¹ | 5% (by letters) |
| Hindi (read) | 15 | 14 found, 1 asks | 6 found, 7 ask, 2 English unasked | 13 ask, 2 English unasked (6) | 29% (100% before: Latin letters) |
| Indonesian (read) | 15 | 15 kept² | 12 ask, 2 English unasked, 1 English | 12 ask, 2 English unasked, 1 English | 0% |

¹ English's recognizer heard nothing (0 words) or one word: nothing to judge by. ² Indonesian is the first language there, so it keeps
the take without a judgement: its dictation rates no words, and needs 11 words written in Indonesian to be found, which these 3–7 s
clips never have (`SpokenLanguageJudge.unratedWords`, set on 10 s of speech); so with English first, Indonesian is never found in a
short take and the creator is asked.

- Finding the language took 0.2–0.3 s a clip (median), 3 s at most (Hindi, 0.9 s median: dictation).
- **Found and fixed by these voices:** on an iPhone in English only, English's recognizer wrote what it heard in Spanish, Italian or
  Indonesian (7 Spanish and Italian takes of 36 at 0.50–0.66), over the line where its words count as nonsense (0.5), so captions came
  in English without asking. A take the first language's recognizer wrote in another language is now asked about
  (`SpokenLanguageJudge.wroteAnother`), never given to another language for it. A recognizer hearing its own language wrote another one in
  1 of about 370 takes (people talking freely and reading, FLEURS included): one French take is asked about where it was kept.
- **Hindi without a script** (a take with none, or an idea dictated into an empty card) was written in Latin letters by `SpeechTranscriber`,
  0 of the words in Hindi's writing in 15 of 15 takes; it is now heard by dictation in Devanagari (`SpeechLocaleResolver.writing`), 29% of
  the words wrong, as Hindi read from a script (§5 above). A script in Latin letters is still heard in them.
- **Not measured with people talking freely** yet: Italian, Japanese, Korean, Hindi, Indonesian, Arabic, Swedish, Norwegian,
  Traditional Chinese and Vietnamese (read clips only, next section).

### Every language on three iPhone settings (Mozilla Common Voice, iPhone 15 Pro, iOS 27.2.1, 18 Dec 2026)

`SpontaneousSpeechDeviceTests` on 20 languages: people talking freely (Spontaneous Speech, 30 clips a language, 2 in Danish and
21 in Portuguese, the packs hold no more) or Common Voice **read** clips (20 a language), at most one clip a speaker until each has
one. Each cell is right / asked / kept the iPhone's language without asking / wrong, on an iPhone in that language, in English
listing it too, and in English only; on the build with `SpokenLanguageJudge.heardAlmostNothing` (`fe4f9bc5`). "Unasked" is what
the limits of `SpokenLanguageJudge.keptLimit` change, from the replay of the same scores (`SpokenLanguageReplayTests`, takes with
speech; it adds the three settings).

| Spoken | Clips | iPhone in that language | English, listed too | English only | Unasked, replay before → after | Words wrong (median) |
|---|---|---|---|---|---|---|
| Spanish (free) | 30 | 28/2/0/0 | 24/4/2/0 | 0/28/2/0 | 2 → 0 | 7.5% (20 with text) |
| Italian (read) | 20 | 20/0/0/0 | 20/0/0/0 | 0/20/0/0 | 0 → 0 | 0% |
| Japanese (read) | 20 | 20/0/0/0 | 18/0/2/0 | 0/18/2/0 | 0 → 0 | 10% (letters) |
| Korean (read) | 20 | 20/0/0/0 | 19/1/0/0 | 0/20/0/0 | 0 → 0 | 2% (letters) |
| Hindi (read) | 20 | 19/1/0/0 | 11/6/3/0 | 0/16/4/0 | 7 → 0 | 28%, all in Devanagari |
| Indonesian (read) | 20 | 20/0/0/0 | 1/17/2/0 | 0/18/2/0 | 4 → 0 | 0% |
| Dutch (free) | 30 | 26/4/0/0 | 26/3/1/0 | 0/28/2/0 | 4 → 2 | 7% (7 with text) |
| Chinese (Simplified) (free) | 30 | 30/0/0/0 | 30/0/0/0 | 0/29/1/0 | 0 → 0 | 6% (9 with text) |
| Swedish (read) | 20 | 20/0/0/0 | 18/1/0/1 | 0/17/2/1 | 4 → 2 | 0% |
| Norwegian (read) | 20 | 15/5/0/0 | 9/10/1/0 | 0/18/2/0 | 3 → 0 | 17% |
| Vietnamese (read) | 20 | 20/0/0/0 | 18/2/0/0 | 0/18/2/0 | 2 → 0 | 0% |
| Chinese (Traditional) (read) | 20 | 19/1/0/0 | 19/1/0/0 | 0/20/0/0 | 0 → 0 | 0% |
| Arabic (read) | 20 | 18/2/0/0 | 16/3/1/0 | 0/13/7/0 | 8 → 0 | 20% |
| Danish (free) | 2 | 2/0/0/0 | 2/0/0/0 | 0/2/0/0 | 0 → 0 | 5.5% |
| German (free) | 30 | 30/0/0/0 | 28/1/1/0 | 0/27/3/0 | 6 → 0 | 4% |
| Turkish (free) | 30 | 28/2/0/0 | 28/2/0/0 | 0/28/2/0 | 2 → 0 | 17% |
| French (free) | 30 | 27/3/0/0 | 23/6/1/0 | 0/29/1/0 | 0 → 0 | 9% (21 with text) |
| Portuguese (Brazil) (free) | 21 | 21/0/0/0 | 21/0/0/0 | 0/21/0/0 | 0 → 0 | 8% (6 with text) |
| Thai (free) | 30 | 30/0/0/0 | 29/1/0/0 | 0/29/1/0 | 1 → 0 | 1.5% |

- **English** (30, free): in English 23/7/0/0; on an iPhone in Portuguese 18/4/7/1, in Turkish 18/9/3/0; 8% of the words wrong (17
  with text). Replay with the limits: 9 asked in English (en-18 at 0.55, which was right, and en-29 at 0.51, whose captions were 700%
  wrong), 0 kept unasked in Portuguese. With accents (18 more people, 1 a speaker, build `c6f00ec5`): 9 from South Asia, 8 found
  and 1 asked (English at 0.62); 9 Greek, Chinese, Russian, Turkish, German, Italian, Spanish, Hong Kong and Czech, all found but one
  with no speech found. The same 17 found on an iPhone in Turkish and in Portuguese.
- **Recordings of nothing** (the pack's own, -106 to -120 dBFS; one -71): es-19, fr-21, en-14, en-22, en-27, and one Chinese-accented
  English clip 13 dB over its room. No speech is found, and captions keep the iPhone's language; they are in the counts above.
- **Quiet speech:** two Japanese readings (loudest -53 and -46 dBFS, over a room at -120 and -88) were never heard and kept English
  (the 2 kept in Japanese, English only). The language is now heard down to 10 dB under a take's loudest, never under -65 dBFS, when
  the take is 20 dB over its room (`SpokenLanguageIdentifier.speechLevel`); not yet run again on an iPhone.
- **What's left** (replay): a Dutch two-word take English hears as well as an English "hi" (0.91), a Swedish one English understood
  at 0.89 and an English one Portuguese wrote at 0.97, maybe not English. Tuned on half the speakers, the limits gave the same on the
  other half.
- **Not measured:** en-GB, es-MX, pt-PT and fr-CA (no pack); the 18 Pro Max.

### The regional variants (iPhone 15 Pro, iOS 27.2.1, 21 Nov 2026)

The same suites on the four variants, on the build that made them languages of their own (§1), against a run of the same cases
before it (`quality-run-variants-baseline-*`).

- **Apple Intelligence** (`LanguageModelDeviceTests`, 8 of 8): the model lists en-GB, fr-CA, pt-PT and es-419 among its 24
  locales, and both routes, the iPhone's and Private Cloud Compute, say they write pt-PT, en-GB, fr-CA, es-MX, es-419, es-US,
  es-AR, en-AU, pt-AO and fr-BE. A free prompt came back in each variant's language.
- **Scripts** (`ScriptQualityDeviceTests`, runs `variants-after-onDevice` and `-privateCloud`: three ideas a language, with all of
  My Cue Voice and with none, 48 scripts a route, all written): each variant is written as its region speaks, from the ideas of its
  own pack. pt-PT says *tu* with « estás a… », « a tua », « a sério » on both routes; on the iPhone's model 2 of its 6 scripts
  still let a Brazilian word through (« câmera » in a stage direction 4 times, « maquiagem », « ruins »), none on Private Cloud
  Compute. en-GB, fr-CA and es-MX: no word of the other region found (a list of each region's giveaways, and read by hand; one fr-CA
  script on the iPhone mixes *tu* and *vous*, the model's French, not the region's). The
  base languages kept their length (mean words, before → after: iPhone 49–57 → 54–63, Private Cloud Compute 133–168 → 129–164,
  three scripts each).
- **The region's sentence in the prompt** (`TEST_RUNNER_CUE_QUALITY_LOCALE_PHRASE=off`, runs `variants-nolocale-*`): pt-PT on
  the iPhone let a Brazilian word into 4 scripts of 6 without it, 2 with it; Private Cloud Compute none either way; en-GB, fr-CA
  and es-MX alike. These ideas already carry their region's words, so the sample is small and leans one way; the sentence stays,
  the only thing that says the region when an idea doesn't (a short or translated one).
- **Found, not caused here**: on Private Cloud Compute a pt-BR TikTok idea on Auto came back with 149 and 147 words where 237 to
  277 are asked (0.9 to 1.05 of the window's 1:45, `ScriptPromptBuilder.askedRange`), and no script of either run reached 237
  (74 to 232 words). The test that says so (`writesTikTokNearTheChosenUpperDuration`) is kept failing until the length is decided.
- **Speech** (`TEST_RUNNER_CUE_SPEECH_VOICE=both`): the system voice and four people a variant: en-GB from OpenSLR 83 (Google's
  crowdsourced UK and Ireland English, CC BY-SA 4.0: Demirsahin et al., 2020; two Southern and two Northern England speakers), pt-PT and fr-CA from
  Mozilla Common Voice 27.0 (CC0; only the clip, its sentence and its accent kept, no speaker identifier), es-MX from es-ES's
  FLEURS readings (Latin American speakers).

| Language | Captions heard: system · people (worst) | Voice Following reached: system · people (worst) | Latency p50 / p95: system · people | Language spoken found: system · people |
|---|---|---|---|---|
| en-GB | 100% · 97% (≥ 89%) | 100% · 100% (≥ 100%) | 468 / 758 ms · 405 / 786 ms | 1 of 1 · 4 of 4 |
| es-MX | 100% · 97% (≥ 95%) | 100% · 100% (≥ 100%) | 397 / 696 ms · 384 / 697 ms | 1 of 1 · 4 of 4 |
| fr-CA | 100% · 92% (≥ 78%) | 100% · 100% (≥ 100%) | 480 / 811 ms · 208 / 708 ms | 1 of 1 · 4 of 4 |
| pt-PT | 100% · 92% (≥ 78%) | 100% · 100% (≥ 100%) | 380 / 600 ms · 390 / 744 ms | 1 of 1 · 4 of 4 |

- **The language spoken** compares one candidate a language, the iPhone's own variant of it (`LanguageService.likelySpokenLanguages`
  always did): en-GB, pt-PT, fr-CA and es-MX were found in all 20 readings, in 0.4–1.3 s. Compared against their base as well
  (en-US with en-GB), 13 of 15 were taken for the base: the recognizers' confidence can't tell two accents of one language apart,
  so a take on an iPhone in Portugal is heard by pt-PT's recognizer because the iPhone says so, never because the voice did.
- **What the creator sees** (`CaptionReplayTests`, `heard-captions.json`): the 16 new readings (es-MX's people are es-ES's,
  replayed there) are rebuilt with their scripts too: the share of the script's words wrong, as heard → on screen: en-GB
  system 3% → 0%, people 3% → 1%; pt-PT people 7% → 7% (one reading 21%); fr-CA people
  7% → 5%; es-MX's system voice 0% → 0%. All people's readings, 92 now: 8.6% → 6.2%. Against 11,992 scripts with a phrase
  swapped (from 10,700), no more than the 22 show a word that wasn't said.

