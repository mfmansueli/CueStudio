# People's voices for the speech tests (FLEURS, OpenSLR 83, Common Voice)

`Cue StudioTests/Fixtures/Speech/Human` holds four readings a language (two women, two men), listed in `human-speech.json` with
each set's credit:

- the twenty languages: Google's FLEURS (https://huggingface.co/datasets/google/fleurs, CC BY 4.0, Conneau et al. 2022); es-MX
  reads es-ES's four es_419 readings again (FLEURS has no Mexico-only set);
- en-GB: Google's OpenSLR 83, UK and Ireland English dialects (https://www.openslr.org/83/, CC BY-SA 4.0, Demirsahin et al.
  2020), Southern and Northern England; the four adapted recordings are shared under the same licence (`otherSources`);
- pt-PT and fr-CA: Mozilla Common Voice Scripted Speech 27.0 (CC0), validated clips from speakers whose own accent names
  Portugal or Canada. Common Voice's terms, accepted by the owner, bind every change here: never try to identify a speaker, never
  re-host or re-share the dataset (only these eight clips, as private test fixtures), and never keep a speaker number or id in
  the manifest (`SpeechFixtureCoverageTests.everyReadingIsCredited` checks the fields).

The device suites play them with `TEST_RUNNER_CUE_SPEECH_VOICE=human` or `both` (`CLAUDE.md`, results in `LOCALIZATION.md` §5).

To rebuild them (needs `ffmpeg` and Xcode's `swift`), from an empty folder outside the repo:

1. `python3 -I fetch.py raw` streams each language's test pack and stops once four clips are picked (6–16 s, enough words).
2. `python3 -I topup.py raw` replaces two clips with the other voice from the train split where the test split has one voice.
3. `python3 -I build.py raw "<repo>/Cue StudioTests/Fixtures/Speech/Human"` encodes them (AAC 16 kHz mono, −16 LUFS), converts
   zh-TW transcripts to Traditional characters (`hant.swift`) and writes the manifest, keeping what it doesn't make (es-MX's,
   en-GB's, pt-PT's and fr-CA's entries and `otherSources`) as it was.
4. The regional variants (build.py doesn't write them): es-MX lists es-ES's four es_419 readings again (same files, its own `language`
   and `note`). en-GB, pt-PT and fr-CA were picked by hand (two women and two men, 5–17 s, ten words or more, heard back by Apple's
   recognizer), trimmed of leading and trailing silence, normalized the same way (two-pass `loudnorm` to −16 LUFS) and encoded as
   above; each entry keeps its origin (`openslr`: archive, file and line; `commonVoice`: locale, split, clip and the accent it was
   picked by) and the set's credit sits in `otherSources`. Their system voice: `say -v Daniel|Paulina|Joana|Amélie -o x.aiff "<the
   script in VoiceFollowingSpeechTests.scripts>"`, then `afconvert x.aiff speech-<id>.m4a -f m4af -d aac@16000 -c 1 -b 32000`.

To read a run: `python3 -I collect.py build/logs/test-device.log` (system voice against people, per language);
`python3 -I table.py captions.log following.log spoken.log latency.log` prints the table in `LOCALIZATION.md` §5.

What the creator sees, without a phone: a `CaptionSpeechTests` run with `both` prints every word heard (`CAPTION WORDS`);
`python3 -I heard_fixture.py build/logs/test-device.log "Cue StudioTests/Fixtures/Speech/heard-captions.json" "iPhone 15 Pro,
iOS 27.0, <date>"` keeps them for `CaptionReplayTests`, which rebuilds the lines with each script in the simulator
(`TEST_RUNNER_CUE_REPLAY_REPORT=<file>` writes its table and every reading's lines). Record it again when iOS changes.

Another recognizer against Apple's: `zsh whisper.sh <out> <models> large-v3-v20240930_turbo_632MB` (WhisperKit, about
0.6–1 GB a model; delete them after), then `python3 -I score.py build/logs/test-device.log <out>/out-<model> --json
<file>`: one rule for all (WER, CER for ja/zh/th/ko, Chinese folded to Simplified with `hans.swift`).

