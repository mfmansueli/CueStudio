#!/bin/bash
# Checks the project's own files in about a second, before a build of minutes finds out the hard way: project.pbxproj
# parses and holds no build settings (they live in Config/*.xcconfig), every xcconfig it points at exists, the shared
# scheme is well-formed XML, the test plans are valid JSON and name tests that exist, the String Catalogs' regional variants
# (es-419, pt-PT, en-GB, fr-CA) are in step with their languages (scripts/strings.py variants --check), the Watch app is
# embedded in the iPhone app with the same version and build and a companion's bundle id, and xcodebuild can read the
# project and its schemes.
# scripts/check-warnings.sh runs it first.

source "$(dirname "$0")/_xcode.sh"

pbxproj="$PROJECT/project.pbxproj"
problems=0
fail() {
    echo "✘ $1"
    problems=$((problems + 1))
}

plutil -lint -s "$pbxproj" || fail "project.pbxproj doesn't parse"

# Build settings belong in Config/*.xcconfig: Xcode's Build Settings editor writes into the project file instead.
settings="$(awk '/buildSettings = \{/ { inside = 1; next } inside && /^\t+\};/ { inside = 0; next } inside { print }' "$pbxproj")"
if [ -n "$settings" ]; then
    fail "project.pbxproj has build settings of its own; move them to Config/*.xcconfig:"
    printf '%s\n' "$settings" | sed 's/^[[:space:]]*/    /'
fi

for name in $(grep -oE 'baseConfigurationReference = [0-9A-F]{24} /\* [^*]+ \*/' "$pbxproj" | sed -E 's/.*\/\* (.*) \*\//\1/' | sort -u); do
    [ -f "$REPO_ROOT/Config/$name" ] || fail "Config/$name is missing"
done

# The Watch app goes inside the iPhone app (DESIGN_PROJECT §43), and App Store Connect rejects an upload whose companion
# doesn't match it: the same version and build (only Project.xcconfig sets them, so every target reads the same ones), a
# bundle id under the iPhone app's, the iPhone app named as its companion, and the phase that copies it into Watch/.
for name in "$REPO_ROOT"/Config/*.xcconfig; do
    [ "$(basename "$name")" = Project.xcconfig ] && continue
    if grep -qE '^[[:space:]]*(MARKETING_VERSION|CURRENT_PROJECT_VERSION)[[:space:]]*(\[|=)' "$name"; then
        fail "Config/$(basename "$name") sets its own version or build; only Config/Project.xcconfig does, so the Watch app matches the iPhone app"
    fi
done
setting() { # setting <xcconfig> <name>: the value it gives (unconditional line), or nothing
    sed -nE "s/^[[:space:]]*$2[[:space:]]*=[[:space:]]*(.*[^[:space:]])[[:space:]]*\$/\\1/p" "$REPO_ROOT/Config/$1" | head -1
}
phone_id="$(setting App.xcconfig PRODUCT_BUNDLE_IDENTIFIER)"
watch_id="$(setting Watch.xcconfig PRODUCT_BUNDLE_IDENTIFIER)"
[[ -n "$phone_id" && "$watch_id" == "$phone_id".* ]] ||
    fail "the Watch app's bundle id ($watch_id) isn't under the iPhone app's ($phone_id)"
watch_plist="$REPO_ROOT/$(setting Watch.xcconfig INFOPLIST_FILE)"
companion="$(/usr/libexec/PlistBuddy -c 'Print :WKCompanionAppBundleIdentifier' "$watch_plist" 2> /dev/null || true)"
[ "$companion" = "$phone_id" ] ||
    fail "${watch_plist#"$REPO_ROOT"/}: WKCompanionAppBundleIdentifier is '$companion', not the iPhone app's $phone_id"
[ "$(/usr/libexec/PlistBuddy -c 'Print :WKApplication' "$watch_plist" 2> /dev/null || true)" = true ] ||
    fail "${watch_plist#"$REPO_ROOT"/}: WKApplication must be true (a single-target watchOS app)"
grep -qF 'dstPath = "$(CONTENTS_FOLDER_PATH)/Watch";' "$pbxproj" && grep -qF '/* Cue Studio Watch.app in Embed Watch Content */,' "$pbxproj" ||
    fail "project.pbxproj: the iPhone app has no \"Embed Watch Content\" phase copying Cue Studio Watch.app into \$(CONTENTS_FOLDER_PATH)/Watch"

for scheme in "$PROJECT"/xcshareddata/xcschemes/*.xcscheme; do
    xmllint --noout "$scheme" 2> /dev/null || fail "$(basename "$scheme") isn't well-formed XML"
done

for plan in "$REPO_ROOT"/TestPlans/*.xctestplan; do
    python3 -c 'import json, sys; json.load(open(sys.argv[1]))' "$plan" 2> /dev/null || fail "$(basename "$plan") isn't valid JSON"
done

# A plan that names a test that was renamed or removed runs without it and says nothing (UISmoke had lost four flows).
missing="$(python3 - "$REPO_ROOT" <<'EOF'
import glob, json, os, re, sys
root = sys.argv[1]
declared = {}
for plan in sorted(glob.glob(os.path.join(root, "TestPlans", "*.xctestplan"))):
    for entry in json.load(open(plan)).get("testTargets", []):
        target = entry.get("target", {}).get("name", "")
        if target not in declared:
            types, funcs = set(), set()
            for path in glob.glob(os.path.join(root, target, "**", "*.swift"), recursive=True):
                text = open(path, encoding="utf-8").read()
                types.update(re.findall(r"\b(?:class|struct|enum|actor)\s+(\w+)", text))
                funcs.update(re.findall(r"\bfunc\s+(\w+)\s*\(", text))
            declared[target] = (types, funcs)
        types, funcs = declared[target]
        for test in entry.get("selectedTests", []) + entry.get("skippedTests", []):
            suite, _, function = test.partition("/")
            function = function.split("(")[0]
            if suite not in types or (function and function not in funcs):
                print(f"{os.path.basename(plan)}: {target}/{test}")
EOF
)"
if [ -n "$missing" ]; then
    fail "test plans name tests that don't exist:"
    printf '%s\n' "$missing" | sed 's/^/    /'
fi

if ! variants="$(python3 "$REPO_ROOT/scripts/strings.py" variants --check 2>&1)"; then
    fail "a regional variant of the String Catalogs is out of step (LOCALIZATION.md, \"Regional variants\"):"
    printf '%s\n' "$variants" | sed 's/^/    /'
fi

xcodebuild -list -project "$PROJECT" > /dev/null 2>&1 || fail "xcodebuild can't read the project (xcodebuild -list)"

if [ "$problems" -ne 0 ]; then
    exit 1
fi
echo "✔ Project files: pbxproj, Config/*.xcconfig, the embedded Watch app, scheme, test plans and the catalogs' regional variants."
