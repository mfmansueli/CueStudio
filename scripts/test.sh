#!/bin/bash
# Runs Cue Studio's tests (building first) and prints a summary with every failure. See scripts/_xcode.sh for what every
# run shares. Test plans: TestPlans/Fast, UISmoke and Full (.xctestplan).
#
#   scripts/test.sh                  the Fast plan: unit tests without the real exports (the everyday run)
#   scripts/test.sh unit             every unit test, real exports included
#   scripts/test.sh exports          only the real exports (they take turns on the encoder)
#   scripts/test.sh smoke            the UISmoke plan: one UI test per flow (a few minutes; the everyday UI check)
#   scripts/test.sh ui               every UI test
#   scripts/test.sh full             the Full plan: unit and UI tests (what ⌘U runs)
#   scripts/test.sh only <id>…       chosen tests: "Cue StudioTests/DockFoldTests", "Cue StudioUITests/TabBarUITests/testTabs()"
#   scripts/test.sh device <suite>   a device-only suite on the iPhone named by CUE_DEVICE (name or id), one set at a time
#                                    (VoiceFollowingSpeechTests, VoiceFollowingLatencyTests, CaptionSpeechTests, EditByTextDeviceTests, SpeechResultsDeviceTests,
#                                    SpokenLanguageDeviceTests, LanguageModelDeviceTests, ScriptGenerationFlowDeviceTests, VoicePersonaDeviceTests,
#                                    PromptBudgetDeviceTests, WritingImportDeviceTests, PlatformLengthDeviceTests,
#                                    LengthVariantsDeviceTests, ScriptToolsDeviceTests, IdeaRelevanceDeviceTests, IdeaSuggestionsDeviceTests, IdeaLanguageDeviceTests,
#                                    CreatorDayDeviceTests,
#                                    InspirationDeviceTests, QuickEditPreviewLatencyTests, EditorExportDeviceTests, RetakeAudioDeviceTests, CameraLifecycleDeviceTests, SkinSmoothingDeviceTests,
#                                    BackgroundDeviceTests, ContinuedTaskDeviceTests, RecorderAbuseDeviceTests, MotionAnalysisDeviceTests, EditorMotionDeviceTests,
#                                    SplitScreenDeviceTests, BlurAreaDeviceTests, BlurTrackingDeviceTests, CustomFontStoreTests,
#                                    MediaLibraryStoreTests, TextEffectDeviceTests, UltraDeviceTests, UltraCostDeviceTests, IdeaLibraryDeviceTests,
#                                    ScriptToolsQualityDeviceTests, TakeContinuationDeviceTests, CaptionEndDeviceTests)
#   scripts/test.sh device-ui <class>…  UI test classes (or Class/test) on that iPhone in one run (opt-in classes skip without their flag)
#   scripts/test.sh device-smoke     the UISmoke plan on the iPhone or iPad named by CUE_DEVICE: every flow in memory, the device's own
#                                    takes, scripts and settings untouched (an iPad, or a device without Apple Intelligence, sees what the
#                                    Simulator doesn't)
#
# After the mode: --build-only builds (signed, for CUE_DEVICE in a device mode) without running, and --no-build reuses the last build; --repeat N runs until a failure, at most N times (for flaky tests);
# --parallel N spreads the test classes over N simulator clones (ui and full use 2 unless given; --parallel 1 runs one at a time);
# the clones are deleted when the run ends.
# CUE_SWIFT_OPTIMIZATION=-O builds the Swift code optimized, as Release does (still the Debug configuration, so tests and launch
# arguments work): to measure on a device what the App Store build does. It rebuilds everything, and the next run rebuilds back.

source "$(dirname "$0")/_xcode.sh"

usage() {
    sed -n '2,25p' "$0"
    exit 64
}

# A locked device leaves xcodebuild waiting for it ("Unlock … to Continue") for as long as nobody unlocks it, so a device run
# stops at once when the device needs its passcode.
require_unlocked() {
    local state
    state="$(mktemp)"
    if xcrun devicectl device info lockState --device "$CUE_DEVICE" --json-output "$state" >/dev/null 2>&1 &&
        python3 -c 'import json, sys; sys.exit(0 if json.load(open(sys.argv[1]))["result"]["passcodeRequired"] else 1)' "$state"; then
        rm -f "$state"
        echo "✘ $CUE_DEVICE is locked: unlock it (and keep its screen on) before a device run." >&2
        exit 75
    fi
    rm -f "$state"
}

mode="${1:-fast}"
[ $# -gt 0 ] && shift
action="test"
workers=""
ids=()
extra=()
if [ -n "${CUE_SWIFT_OPTIMIZATION:-}" ]; then extra+=(SWIFT_OPTIMIZATION_LEVEL="$CUE_SWIFT_OPTIMIZATION"); fi
while [ $# -gt 0 ]; do
    case "$1" in
        --no-build) action="test-without-building" ;;
        # A device run in two steps: build signed for the device now (the phone stays free), then run with --no-build.
        --build-only) action="build-for-testing" ;;
        --repeat)
            [ $# -ge 2 ] || usage
            extra+=(-test-iterations "$2" -run-tests-until-failure)
            shift
            ;;
        --parallel)
            [ $# -ge 2 ] || usage
            workers="$2"
            shift
            ;;
        -*) usage ;;
        *) ids+=("$1") ;;
    esac
    shift
done

destination="$SIMULATOR_DESTINATION"
# Opt-in UI classes that run in the Simulator as well as on the iPhone (`only` and `device-ui`) turn their own flag on, as `device` does.
for id in ${ids[@]+"${ids[@]}"}; do
    case "$id" in
        # Differentiate Without Color: each state as Cue looks by default and with the setting on (tools/contrast/color_cues.py).
        *ColorCuesDeviceUITests*) export TEST_RUNNER_CUE_DWC_UI=1 ;;
    esac
done
# The UI tests take turns on one simulator otherwise (~113 min); two clones measured 1.5–2.5× faster on an 8-core M3 with 16 GB.
case "$mode" in ui | full) workers="${workers:-2}" ;; esac
plan=(-testPlan Full)
case "$mode" in
    # xcodebuild ignores the plan's skippedTags and skippedTests for these Swift Testing suites (22/11/2026: Fast ran all 147 real
    # export and media tests), so they are left out here by name.
    fast) plan=(-testPlan Fast -skip-testing:"Cue StudioTests/RealExports" -skip-testing:"Cue StudioTests/RealMedia") ;;
    smoke) plan=(-testPlan UISmoke) ;;
    unit) extra+=(-only-testing:"Cue StudioTests") ;;
    exports) extra+=(-only-testing:"Cue StudioTests/RealExports") ;;
    ui) extra+=(-only-testing:"Cue StudioUITests") ;;
    full) ;;
    only)
        [ ${#ids[@]} -gt 0 ] || usage
        for id in "${ids[@]}"; do extra+=(-only-testing:"$id"); done
        ;;
    device)
        [ ${#ids[@]} -eq 1 ] || usage
        if [ -z "${CUE_DEVICE:-}" ]; then
            echo "Set CUE_DEVICE to the iPhone's name or id (xcrun devicectl list devices)." >&2
            exit 64
        fi
        require_unlocked
        # The suites skip themselves unless their flag is on (TEST_RUNNER_ reaches the tests without the prefix).
        case "${ids[0]}" in
            VoiceFollowingSpeechTests* | VoiceFollowingLatencyTests* | CaptionSpeechTests* | SpokenLanguageDeviceTests* | CaptionLanguageDeviceTests* | CaptionRegionDeviceTests* | SpeechModelDownloadDeviceTests* | RecognizersAtOnceDeviceTests* | EditByTextDeviceTests* | \
            SpeechResultsDeviceTests* | VoiceFollowingRelockDeviceTests* | VoiceFollowingJumpBackDeviceTests* | VoiceFollowingScriptEndDeviceTests*) export TEST_RUNNER_CUE_SPEECH_E2E=1 ;;
            SpokenLanguageScoresDeviceTests*) export TEST_RUNNER_CUE_SPOKEN_SCORES=1 ;;
            # The last seconds of a real take (TEST_RUNNER_CUE_REAL_TAKE) heard as captions hear them, on a copy.
            CaptionEndDeviceTests*) export TEST_RUNNER_CUE_CAPTION_END=1 ;;
            SpontaneousSpeechDeviceTests*) export TEST_RUNNER_CUE_SPONTANEOUS=1 ;;
            LanguageModelDeviceTests* | ScriptGenerationFlowDeviceTests* | VoicePersonaDeviceTests* | PromptBudgetDeviceTests* | WritingImportDeviceTests* | PlatformLengthDeviceTests* | LengthVariantsDeviceTests* | ScriptToolsDeviceTests* | IdeaRelevanceDeviceTests* | IdeaSuggestionsDeviceTests* | IdeaLanguageDeviceTests* | CreatorDayDeviceTests* | InspirationDeviceTests* | ScriptQualityDeviceTests* | CreatorInputsDeviceTests*)
                export TEST_RUNNER_CUE_AI_E2E=1 ;;
            QuickEditPreviewLatencyTests*) export TEST_RUNNER_CUE_PREVIEW_LATENCY=1 ;;
            # The six text effects: painting, a frame of their way in, the picture a gesture picks up, three at once in real time.
            TextEffectDeviceTests*) export TEST_RUNNER_CUE_TEXT_EFFECTS_E2E=1 ;;
            LongTakeDeviceTests*) export TEST_RUNNER_CUE_LONG_TAKE=1 ;;
            ContinuedTaskDeviceTests*) export TEST_RUNNER_CUE_CONTINUED_TASK=1 ;;
            EditorExportDeviceTests*) export TEST_RUNNER_CUE_EDITOR_EXPORT=1 ;;
            # The split screen's preview drawing rate and export time, on links to this iPhone's newest takes (only read).
            SplitScreenDeviceTests*) export TEST_RUNNER_CUE_SPLIT_E2E=1 ;;
            # The join lab (reports/plano-1-0-3/join-lab): morph cut, the cut's frames, colour and sound at a join, on links to this
            # iPhone's takes (only read); sheets and clips in Documents/JoinLab.
            JoinProbeDeviceTests* | MorphCutDeviceTests* | CutFrameDeviceTests* | ColorMatchDeviceTests* | JoinSoundDeviceTests* | MorphCutExportDeviceTests* | \
            MirroredTakeDeviceTests* | MorphCut4KDeviceTests* | QuickEditJoinRepeatDeviceTests*)
                export TEST_RUNNER_CUE_JOIN_E2E=1 ;;
            # Blur area and Mask: preview drawing rate, tracking speed and export time, on links to this iPhone's newest takes; small
            # areas tracked against the face landmarks of CUE_REAL_TAKE (BlurTrackingDeviceTests).
            BlurAreaDeviceTests* | BlurTrackingDeviceTests*) export TEST_RUNNER_CUE_BLUR_E2E=1 ;;
            # Imported fonts (Core Text's registration) and the media library's hard links on the iPhone's own file system, no flag.
            CustomFontStoreTests* | MediaLibraryStoreTests*) ;;
            # Motion (analysis, face follow, tracking, stabilization, speed curves, beats) on COPIES of this iPhone's newest takes.
            MotionAnalysisDeviceTests* | EditorMotionDeviceTests*) export TEST_RUNNER_CUE_MOTION_E2E=1 ;;
            # A portrait in the app's Documents on the device: TEST_RUNNER_CUE_SKIN_MEDIA=Documents/skin.jpg (see SkinSmoothingDeviceTests).
            SkinSmoothingDeviceTests* | BackgroundDeviceTests*) export TEST_RUNNER_CUE_SKIN_E2E=1 ;;
            # Ultra AI's real calls (synthetic data, counted in the lab's 300): the lab's configuration in the app's Documents (DESIGN_PROJECT §57).
            UltraDeviceTests* | UltraCostDeviceTests*) export TEST_RUNNER_CUE_ULTRA_E2E=1 ;;
            # The idea library written by Ultra AI, once (IdeaLibraryDeviceTests; tools/ideas/collect_library.py).
            IdeaLibraryDeviceTests*) export TEST_RUNNER_CUE_IDEA_LIBRARY=1 ;;
            # Every tool of "Improve script" on real scripts, on both of Apple's models (tools/script_tools/collect.py, report.py).
            ScriptToolsQualityDeviceTests*) export TEST_RUNNER_CUE_TOOLS_QUALITY=1 ;;
            # The same ideas by Apple Intelligence and Ultra AI (two flows), for the blind comparison (`tools/ultra/compare.py`).
            UltraQualityDeviceTests*) export TEST_RUNNER_CUE_ULTRA_QUALITY=1 ;;
            # The Ultra study's requests written by Apple Intelligence, with and without the study's improvements (tools/ultra/study/apple_run.py).
            AppleStudyDeviceTests*) export TEST_RUNNER_CUE_APPLE_STUDY_E2E=1 ;;
            # Text to speech heard by this iPhone's recognizer at each speed, voice effects' words and time, library tracks' decoding time.
            AudioMixDeviceTests*) export TEST_RUNNER_CUE_AUDIO_E2E=1 ;;
            ScriptFontDeviceTests*) export TEST_RUNNER_CUE_FONT_E2E=1 ;;
            # A take asked in 4K at 60 fps on the front and back cameras: what the take says against the recorded file (A10).
            CameraFormatDeviceTests*) export TEST_RUNNER_CUE_CAMERA_FORMAT=1 ;;
            # How this iPhone's cameras are mounted: the preview's image upright and whole, and a take upright.
            CameraMountDeviceTests*) export TEST_RUNNER_CUE_CAMERA_MOUNT=1 ;;
            # The camera closed while it starts, and a take running when its session fails.
            CameraLifecycleDeviceTests*) export TEST_RUNNER_CUE_CAMERA_LIFECYCLE=1 ;;
            # 30 takes back to back, Stop the instant Record lands and twice at once, a three-minute take (each clip deleted at once).
            RecorderAbuseDeviceTests*) export TEST_RUNNER_CUE_RECORDER_ABUSE=1 ;;
            # A take, its review playing it, then Retake: the second take's sound and the microphone's live levels (Documents/RetakeAudio.txt).
            RetakeAudioDeviceTests*) export TEST_RUNNER_CUE_RETAKE_AUDIO=1 ;;
            # A script recorded in parts, read by the system voice: each take starts where the last one stopped.
            TakeContinuationDeviceTests*) export TEST_RUNNER_CUE_TAKE_CONTINUATION=1 ;;
            # Real exports that only an iPhone can run (an HLG take: the Simulator's VideoToolbox can't convert it), with no flag.
            RealExports/*) ;;
            *) usage ;;
        esac
        if [[ "$CUE_DEVICE" =~ ^[0-9A-Fa-f-]{20,}$ ]]; then
            destination="platform=iOS,id=$CUE_DEVICE"
        else
            destination="platform=iOS,name=$CUE_DEVICE"
        fi
        # A new iPhone in the team (the app's profile has it) still needs the test runner's wildcard profile made again.
        extra+=(-only-testing:"Cue StudioTests/${ids[0]}" -allowProvisioningUpdates)
        ;;
    device-smoke)
        [ ${#ids[@]} -eq 0 ] || usage
        if [ -z "${CUE_DEVICE:-}" ]; then
            echo "Set CUE_DEVICE to the device's name or id (xcrun devicectl list devices)." >&2
            exit 64
        fi
        require_unlocked
        if [[ "$CUE_DEVICE" =~ ^[0-9A-Fa-f-]{20,}$ ]]; then
            destination="platform=iOS,id=$CUE_DEVICE"
        else
            destination="platform=iOS,name=$CUE_DEVICE"
        fi
        plan=(-testPlan UISmoke)
        extra+=(-allowProvisioningUpdates)
        ;;
    device-ui)
        # UI test classes (or tests) on a real iPhone, e.g. RealTakeWorkflowUITests (opt-in through its own TEST_RUNNER_ flag). Several
        # in one run start the UI test runner once: an iPhone with a passcode asks for it each time UI Automation starts.
        [ ${#ids[@]} -ge 1 ] || usage
        if [ -z "${CUE_DEVICE:-}" ]; then
            echo "Set CUE_DEVICE to the iPhone's name or id (xcrun devicectl list devices)." >&2
            exit 64
        fi
        require_unlocked
        if [[ "$CUE_DEVICE" =~ ^[0-9A-Fa-f-]{20,}$ ]]; then
            destination="platform=iOS,id=$CUE_DEVICE"
        else
            destination="platform=iOS,name=$CUE_DEVICE"
        fi
        for id in "${ids[@]}"; do extra+=(-only-testing:"Cue StudioUITests/$id"); done
        extra+=(-allowProvisioningUpdates)
        ;;
    *) usage ;;
esac

# A device run that reuses the last build needs a signed one: scripts/build.sh device only compiles (no signature), and an unsigned app
# fails to install, so nothing would run.
if [[ $mode == device* && $action == test-without-building ]]; then
    app="$DERIVED_DATA/Build/Products/Debug-iphoneos/Cue Studio.app"
    if [ ! -d "$app" ] || ! codesign -v "$app" >/dev/null 2>&1; then
        echo "✘ NOTHING RAN: the last device build is missing or unsigned (scripts/build.sh device only compiles). Run without --no-build." >&2
        exit 65
    fi
fi

# Prints a result bundle's counts, the devices it ran on and every failure. Returns 1 when nothing ran: no bundle, no test passed
# or failed, or Cue never installed on the device (18/12/2026: an unsigned build and a filter that matched nothing were reported as
# device runs that never happened).
summarize() {
    if [ ! -d "$1" ]; then
        echo "✘ NOTHING RAN: no result bundle (the run stopped before its tests)."
        return 1
    fi
    xcrun xcresulttool get test-results summary --path "$1" 2>/dev/null | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except ValueError:
    print("✘ NOTHING RAN: the result bundle holds no test results.")
    sys.exit(1)
seconds = d.get("finishTime", 0) - d.get("startTime", 0)
devices = sorted({(c.get("device") or {}).get("deviceName", "?") for c in d.get("devicesAndConfigurations", [])})
counts = (d.get("result"), d.get("passedTests", 0), d.get("failedTests", 0), d.get("skippedTests", 0),
          d.get("expectedFailures", 0), seconds, " on " + ", ".join(devices) if devices else "")
print("▸ %s: %d passed, %d failed, %d skipped, %d expected failures in %.0f s%s" % counts)
failures = d.get("testFailures", [])
for failure in failures:
    print("  ✘ " + (failure.get("testIdentifierString") or failure.get("testName") or "?"))
    print("    " + failure.get("failureText", "").replace("\n", "\n    "))
if any("Failed to install or launch the test runner" in f.get("failureText", "") for f in failures):
    print("✘ NOTHING RAN: Cue did not install on%s (an unsigned build? scripts/build.sh device only compiles: run without --no-build)."
          % (" " + ", ".join(devices) if devices else " the device"))
    sys.exit(1)
if any(s in f.get("failureText", "") for f in failures for s in ("failed to initialize for UI testing", "enabling automation mode")):
    print("✘ NOTHING RAN: the UI test runner never started on%s: UI Automation waits for the passcode on the device (unlock it and"
          " type the passcode when it asks), or Settings › Developer › Enable UI Automation is off." % (" " + ", ".join(devices) if devices else " the device"))
    sys.exit(1)
if d.get("passedTests", 0) + d.get("failedTests", 0) + d.get("expectedFailures", 0) == 0:
    print("✘ NOTHING RAN: no test passed or failed (a filter that matched nothing, or every test skipped). This is not a result.")
    sys.exit(1)
' || return 1
    echo "  result: ${1#"$REPO_ROOT"/}"
}


# Fails when a test process was started again in the middle of a run (returns 1). A test past its time allowance makes Xcode kill
# the whole process: the new one runs only what hadn't started, and the tests that were waiting in the old one never run and are
# counted nowhere above (22/11/2026: a third of the unit tests went missing that way for two weeks, under a summary with one failure).
relaunches() {
    [ -f "$1" ] || return 0
    python3 - "$1" <<'PY'
import re, sys
processes = {}
for line in open(sys.argv[1], errors="replace"):
    for name, pid in re.findall(r" on '(.+?) \((\d+)\)'", line):
        processes.setdefault(name, set()).add(pid)
again = {name: pids for name, pids in processes.items() if len(pids) > 1}
for name, pids in again.items():
    print("✘ The test process on %s was started %d times: a test ran past its time allowance and Xcode killed the process." % (name, len(pids)))
    print("  The tests waiting in it never ran and aren't in the counts above. Fix the test that ran out of time (its failure says")
    print("  \"exceeded execution time allowance\") and run again.")
sys.exit(1 if again else 0)
PY
}

# A test that runs past its allowance fails at once; without `never` xcodebuild then spends up to 10 minutes on a sysdiagnose.
# `CUE_TEST_DIAGNOSTICS=on-failure` (or `on-failure`) keeps the crash reports and logs of a device run that dies.
diagnostics=(-collect-test-diagnostics "${CUE_TEST_DIAGNOSTICS:-never}")
status=0
parallel=()
if [ -n "$workers" ] && [ "$workers" -gt 1 ]; then
    parallel=(-parallel-testing-enabled YES -parallel-testing-worker-count "$workers")
    # Each clone is a copy of the simulator in ~/Library/Developer/XCTestDevices: gone when the run ends, passed or not. Never while
    # another run holds the lock: a run stopped in the queue took the clones from under the one going (16/12/2026).
    trap 'lockf -k -s -t 0 "$LOCK" xcrun simctl --set testing delete all >/dev/null 2>&1' EXIT
fi

if [ "$mode" = full ] && [ ${#parallel[@]} -gt 0 ]; then
    # The unit tests first, on one simulator (they already run side by side in their process): beside the UI clones their real
    # exports and video analyses overloaded the Mac (load ~70) and ran past their time allowances. Then the UI tests on the clones.
    unit="$RESULTS/full-unit-$(timestamp).xcresult"
    xcb "test-full-unit" "${plan[@]}" -destination "$destination" "${diagnostics[@]}" -resultBundlePath "$unit" \
        -only-testing:"Cue StudioTests" ${extra[@]+"${extra[@]}"} "$action" || status=$?
    summarize "$unit" || status=1
    relaunches "$LOGS/test-full-unit.log" || status=1
    ui="$RESULTS/full-ui-$(timestamp).xcresult"
    xcb "test-full-ui" "${plan[@]}" -destination "$destination" "${diagnostics[@]}" -resultBundlePath "$ui" \
        -only-testing:"Cue StudioUITests" "${parallel[@]}" ${extra[@]+"${extra[@]}"} test-without-building || status=$?
    summarize "$ui" || status=1
    relaunches "$LOGS/test-full-ui.log" || status=1
    exit "$status"
fi

# Two iPhones at once (`tools/ultra/study/apple_run.py --parallel`, the owner's call, 04/11/2026): a device run (`device` or `device-ui`) that builds nothing may take
# its iPhone's own lock instead of the Mac's (CUE_DEVICE_OWN_LOCK=1), with its log and result named by the iPhone. A build, and every other
# run, still waits for each xcodebuild on the Mac.
tag=""
if [[ ($mode == device || $mode == device-ui) && $action == test-without-building && -n ${CUE_DEVICE_OWN_LOCK:-} ]]; then
    tag="-${CUE_DEVICE//[^A-Za-z0-9]/}"
    # One lock for every phone, not one per phone: a device run starting on one phone (18/12/2026) knocked the runners
    # of the runs already going on the others off their devices ("communicating with a remote process"), both on cable.
    LOCK="$SHARED/xcodebuild-devices.lock"
elif [[ ($mode == device || $mode == device-ui) && $action != build-for-testing ]]; then
    # One that builds first holds the Mac's lock and the shared device lock as well: without it, it started beside another phone's run.
    DEVICE_LOCK="$SHARED/xcodebuild-devices.lock"
fi
result="$RESULTS/$mode$tag-$(timestamp).xcresult"
xcb "test-$mode$tag" "${plan[@]}" -destination "$destination" "${diagnostics[@]}" \
    -resultBundlePath "$result" ${parallel[@]+"${parallel[@]}"} ${extra[@]+"${extra[@]}"} "$action" || status=$?
if [ "$action" = build-for-testing ]; then
    [ "$status" = 0 ] && echo "▸ Built for testing, nothing ran. Run it with --no-build (CUE_DEVICE_OWN_LOCK=1 on a device: the Mac stays free)."
    exit "$status"
fi
summarize "$result" || status=1
relaunches "$LOGS/test-$mode$tag.log" || status=1
exit "$status"
