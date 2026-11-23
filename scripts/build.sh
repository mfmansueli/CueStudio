#!/bin/bash
# Builds Cue Studio. See scripts/_xcode.sh for what every run shares (derived data, packages, one build at a time).
#
#   scripts/build.sh            app + unit and UI test bundles for the simulator (what the tests need)
#   scripts/build.sh app        the app only, for the simulator
#   scripts/build.sh device     app + tests for a generic iPhone, unsigned (the device SDK flags concurrency differently)
#   scripts/build.sh release    the app in Release for the simulator (Release has to compile too)
#   scripts/build.sh install    the signed app on the iPhone named in CUE_DEVICE (xcrun devicectl list devices): builds, installs, launches
#                               (Debug; CUE_CONFIGURATION=Release for what ships, e.g. to judge work that is slow without optimization;
#                               CUE_REGISTER_DEVICE=1 also adds a new iPhone to the team's devices, which changes the developer account)
#   scripts/build.sh archive    a Release archive for App Store Connect, with the Watch app inside, where Xcode's Organizer lists it
#                               (~/Library/Developer/Xcode/Archives/<date>/Cue Studio <version> (<build>) <time>.xcarchive); signed for
#                               development (Organizer signs it for distribution when it's uploaded), then checked: the Watch app in
#                               Cue Studio.app/Watch, the same version and build in both, both signed, the watch's device architectures

source "$(dirname "$0")/_xcode.sh"

# check_archive <xcarchive>: what App Store Connect would refuse in the Watch packaging, before an upload finds out.
check_archive() {
    local app="$1/Products/Applications/Cue Studio.app"
    local watch="$app/Watch/Cue Studio Watch.app"
    local bad=0 bundle info version build phone=""
    if [ ! -d "$watch" ]; then
        echo "✘ No Watch app in ${app#"$1"/}/Watch"
        return 1
    fi
    for bundle in "$app" "$watch"; do
        info="$bundle/Info.plist"
        version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$info")"
        build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$info")"
        echo "  ${bundle#"$1/Products/Applications/"}: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$info") $version ($build)," \
            "$(lipo -archs "$bundle/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$info")"),"\
            "$(codesign -dvv "$bundle" 2>&1 | sed -n 's/^Authority=//p' | head -1)"
        codesign --verify --strict "$bundle" || bad=1
        if [ -z "$phone" ]; then
            phone="$version ($build)"
        elif [ "$version ($build)" != "$phone" ]; then
            echo "✘ The Watch app is $version ($build) and the iPhone app $phone: App Store Connect requires the same"
            bad=1
        fi
    done
    # Since April 2026 App Store Connect takes a watchOS app only with 64-bit code (arm64) next to arm64_32 (Series 4–8, SE).
    local archs=" $(lipo -archs "$watch/Cue Studio Watch") " arch
    for arch in arm64 arm64_32; do
        [[ "$archs" == *" $arch "* ]] || { echo "✘ The Watch app has no $arch slice"; bad=1; }
    done
    [ "$bad" -eq 0 ] && echo "✔ Watch app embedded, same version and build, signed, arm64 and arm64_32."
    return "$bad"
}

mode="${1:-tests}"
case "$mode" in
    tests) xcb "build-tests" -destination "$SIMULATOR_DESTINATION" build-for-testing ;;
    app) xcb "build-app" -destination "$SIMULATOR_DESTINATION" build ;;
    device) xcb "build-device" -destination "generic/platform=iOS" CODE_SIGNING_ALLOWED=NO build-for-testing ;;
    release) xcb "build-release" -configuration Release -destination "$SIMULATOR_DESTINATION" ONLY_ACTIVE_ARCH=YES build ;;
    install)
        if [ -z "${CUE_DEVICE:-}" ]; then
            echo "Set CUE_DEVICE to the iPhone's name or id (xcrun devicectl list devices)." >&2
            exit 64
        fi
        if [[ "$CUE_DEVICE" =~ ^[0-9A-Fa-f-]{20,}$ ]]; then
            destination="platform=iOS,id=$CUE_DEVICE"
        else
            destination="platform=iOS,name=$CUE_DEVICE"
        fi
        configuration="${CUE_CONFIGURATION:-Debug}"
        app="$DERIVED_DATA/Build/Products/$configuration-iphoneos/Cue Studio.app"
        # A device test run embeds the unit test bundle and its symbols in the app (PlugIns, ~290 MB), and a plain build keeps them:
        # the app is put together again so the iPhone gets only the app.
        rm -rf "$app"
        register=()
        [ "${CUE_REGISTER_DEVICE:-}" = 1 ] && register=(-allowProvisioningDeviceRegistration)
        xcb "build-install" -configuration "$configuration" -destination "$destination" -allowProvisioningUpdates ${register[@]+"${register[@]}"} build
        echo "▸ Installing on $CUE_DEVICE"
        xcrun devicectl device install app --device "$CUE_DEVICE" "$app"
        xcrun devicectl device process launch --device "$CUE_DEVICE" --terminate-existing com.cuestudioteleprompter ||
            echo "Installed, but it could not be opened: unlock the iPhone and open Cue Studio."
        ;;
    archive)
        version="$(sed -nE 's/^MARKETING_VERSION[[:space:]]*=[[:space:]]*([^[:space:]]+).*/\1/p' "$REPO_ROOT/Config/Project.xcconfig")"
        build="$(sed -nE 's/^CURRENT_PROJECT_VERSION[[:space:]]*=[[:space:]]*([^[:space:]]+).*/\1/p' "$REPO_ROOT/Config/Project.xcconfig")"
        folder="$HOME/Library/Developer/Xcode/Archives/$(date +%Y-%m-%d)"
        archive="$folder/Cue Studio $version ($build) $(date +%H.%M.%S).xcarchive"
        mkdir -p "$folder"
        # The Crashlytics phase (archives only) looks for the packages in the derived data, as Xcode keeps them; these scripts
        # keep them in $PACKAGES, shared by every checkout.
        [ -e "$DERIVED_DATA/SourcePackages" ] || { mkdir -p "$DERIVED_DATA" && ln -s "$PACKAGES" "$DERIVED_DATA/SourcePackages"; }
        xcb "build-archive" -configuration Release -destination "generic/platform=iOS" -allowProvisioningUpdates \
            -archivePath "$archive" archive
        echo "▸ $archive"
        check_archive "$archive"
        ;;
    *)
        sed -n '2,14p' "$0"
        exit 64
        ;;
esac
