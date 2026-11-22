#!/usr/bin/env python3
"""Edits Cue Studio's String Catalogs the way Xcode writes them (same order, spacing and escaping), so a change shows up
as the entries it touched and nothing else.

  scripts/strings.py add <file.json> [--catalog NAME]   adds or updates entries from a JSON file (format below)
  scripts/strings.py missing [--catalog NAME]           entries missing a language, or still marked "new"
  scripts/strings.py stale [--remove]                   stale entries (Xcode no longer finds them in the code): lists
                                                         them, and with --remove deletes the ones no file of the app
                                                         uses any more (as a literal or an interpolation)
  scripts/strings.py unused [--remove]                  Localizable entries no Swift file uses as a string literal
                                                         (comments don't count), whatever Xcode last wrote in
                                                         extractionState: only the Xcode IDE rewrites that, and the
                                                         scripts build without it, so "stale" can be months old
  scripts/strings.py variants [--check]                 writes each regional variant (es-419, pt-PT, en-GB, fr-CA) into
                                                         every catalog it changes a string of (below); --check only says
                                                         what is off

NAME is Localizable (default), InfoPlist, AppShortcuts or Watch (the Apple Watch app). The JSON for `add` maps each key (the English text, with
%@ / %lld where the code interpolates) to its comment and every other language of the catalog:

  {"Saved · voice %lld%%": {"comment": "Toast after an answer", "es": "…", "pt": "…", "fr": "…", …}}

Every language the catalog has must be there (LOCALIZATION.md: all 20). A new key goes where Xcode would sort it
(Foundation's localizedStandardCompare, asked of `swift` once per run).

A string with a number that counts something varies by plural, the way Xcode's "Vary by Plural" writes it: the value is
an object with the language's plural categories (CLDR: zero, one, two, few, many, other; "other" is required), and "en"
gives the English forms (the key is the English "other"):

  {"%lld lines deleted": {"comment": "…", "en": {"one": "%lld line deleted", "other": "%lld lines deleted"},
                          "pt": {"one": "%lld linha apagada", "other": "%lld linhas apagadas"}, "ja": "%lld 行を削除", …}}

A language with one form (Japanese, Chinese, Korean, Thai, Vietnamese, Indonesian) takes a plain string. Every form keeps
the key's placeholders.

A key that isn't its English text (one English word with two meanings gets a key per meaning, LOCALIZATION.md §2: the code
asks `LocalizedStringResource("step.next", defaultValue: "Next")`) gives its English as "en"; the translations keep the
English's placeholders:

  {"coverStudio.next": {"comment": "…", "en": "Next: %@", "pt": "Próximo: %@", …}}

A regional variant (LOCALIZATION.md, "Regional variants": es-419 Latin American Spanish, pt-PT European Portuguese, en-GB
British English, fr-CA Canadian French) is its base language's text except the strings the region says differently, which
tools/l10n/<variant>.json keeps with the base text they were written against. iOS doesn't look a string missing from the
variant up in the base (it shows the English), so a catalog the variant changes a string of holds the variant complete:
`variants` writes it there (a copy of the base, or the variant's own string), and `add` fills it the same way.

en-GB's base is the catalogs' source language: an entry whose English is its key has no "en", so its base text is the key, and
en-GB gets nothing for it (iOS shows the key, which is the English); it gets a copy of every entry with an explicit "en"
(plurals, keys that aren't their English).

Each variant file says how `add` treats a new string:
  - "words" (es-419, en-GB, fr-CA): the JSON gives the variant only for a string the region says differently, and must for a
    base string with one of the file's words (Añadir, Ajustes, color…), unless the key is listed in the file's "keep".
  - "requires": true (pt-PT, which differs in too many strings for a word list to catch): every key needs the variant, even
    when it is the base's text (it is then a copy, not an own string).
"""

import copy
import json
import os
import re
import subprocess
import sys
import tempfile

from swift_lex import strip_comments

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOGS = {
    "Localizable": "Cue Studio/SupportFiles/Localizable.xcstrings",
    "InfoPlist": "Cue Studio/SupportFiles/InfoPlist.xcstrings",
    "AppShortcuts": "Cue Studio/SupportFiles/AppIntents/AppShortcuts.xcstrings",
    "Watch": "Cue Studio Watch/Localizable.xcstrings",
}
SPECIFIER = re.compile(r"%(\d+\$)?(lld|ld|llu|lu|d|u|@|f|\.\d+f)")
# Each regional variant and the language it varies (LOCALIZATION.md, "Regional variants"), with its strings in VARIANT_FILE.
VARIANTS = {"es-419": "es", "pt-PT": "pt", "en-GB": "en", "fr-CA": "fr"}
VARIANT_FILE = "tools/l10n/{}.json"


def load(name):
    path = os.path.join(ROOT, CATALOGS[name])
    with open(path, encoding="utf-8") as handle:
        raw = handle.read()
    return path, json.loads(raw), raw.endswith("\n")


def save(path, catalog, trailing_newline):
    text = json.dumps(catalog, ensure_ascii=False, indent=2, separators=(",", " : "))
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(text + ("\n" if trailing_newline else ""))


def languages(catalog):
    """The languages the catalog is translated into (all but the source language)."""
    found = set()
    for entry in catalog["strings"].values():
        found.update(entry.get("localizations", {}))
    found.discard(catalog["sourceLanguage"])
    return sorted(found)


def placeholder_kinds(text):
    """The kinds of placeholders in `text` (@, lld…), sorted, whether or not they are numbered."""
    return sorted(match.group(2) for match in SPECIFIER.finditer(text))


def insertion_points(existing, new):
    """For each new key, the index Xcode's order gives it among `existing` (asked of Foundation through swift)."""
    program = """
import Foundation
let input = try! JSONDecoder().decode([[String]].self, from: FileHandle.standardInput.readDataToEndOfFile())
let (keys, new) = (input[0], input[1])
let points = new.map { key in keys.firstIndex { key.localizedStandardCompare($0) == .orderedAscending } ?? keys.count }
print(String(data: try! JSONEncoder().encode(points), encoding: .utf8)!)
"""
    with tempfile.NamedTemporaryFile("w", suffix=".swift", delete=False) as source:
        source.write(program)
    try:
        result = subprocess.run(["xcrun", "swift", source.name], input=json.dumps([existing, new]),
                                capture_output=True, text=True, check=True)
    finally:
        os.unlink(source.name)
    return json.loads(result.stdout.strip().splitlines()[-1])


# The plural categories each language has for whole numbers (CLDR), the ones Xcode offers under "Vary by Plural".
PLURAL_CATEGORIES = {
    "ar": {"zero", "one", "two", "few", "many", "other"},
    "da": {"one", "other"}, "de": {"one", "other"}, "en": {"one", "other"}, "nb": {"one", "other"},
    "nl": {"one", "other"}, "sv": {"one", "other"}, "tr": {"one", "other"}, "hi": {"one", "other"},
    "es": {"one", "many", "other"}, "fr": {"one", "many", "other"}, "it": {"one", "many", "other"},
    "pt": {"one", "many", "other"},
    "id": {"other"}, "ja": {"other"}, "ko": {"other"}, "th": {"other"}, "vi": {"other"},
    "zh-Hans": {"other"}, "zh-Hant": {"other"},
}
PLURAL_CATEGORIES.update({variant: PLURAL_CATEGORIES[base] for variant, base in VARIANTS.items()})


def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}


def localization(value):
    """A language's entry: a plain value, or its plural forms as Xcode writes them (categories in sorted order)."""
    if isinstance(value, str):
        return unit(value)
    return {"variations": {"plural": {category: unit(form) for category, form in sorted(value.items())}}}


def check_value(key, language, value, problems):
    """The value (or each plural form) keeps the key's placeholders; plural forms are the language's own categories."""
    forms = {"": value} if isinstance(value, str) else value
    if not isinstance(value, str):
        if "other" not in forms:
            problems.append(f"{key!r} [{language}]: a plural needs its \"other\" form")
        allowed = PLURAL_CATEGORIES.get(language)
        extra = sorted(set(forms) - allowed) if allowed else []
        if extra:
            problems.append(f"{key!r} [{language}]: {', '.join(extra)} isn't a plural category of {language}")
    for category, form in forms.items():
        # Same placeholders as the key; a translation may number them (%1$@, %2$@) to reorder them.
        if not isinstance(form, str) or placeholder_kinds(form) != placeholder_kinds(key):
            problems.append(f"{key!r} [{language}{'.' + category if category else ''}]: placeholders differ from the key")


def load_variant(code):
    path = os.path.join(ROOT, VARIANT_FILE.format(code))
    with open(path, encoding="utf-8") as handle:
        return path, json.load(handle)


def save_variant(path, data):
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(json.dumps(data, ensure_ascii=False, indent=2) + "\n")


def simple(entry):
    """A language's entry as `add` takes it: its text, its plural forms ({"one": …, "other": …}) or its device forms
    ({"__device__": {"ipad": …, "other": …}}); None for anything else (substitutions)."""
    if set(entry) == {"stringUnit"}:
        return entry["stringUnit"]["value"]
    variations = entry.get("variations", {}) if set(entry) == {"variations"} else {}
    for kind in ("plural", "device"):
        if set(variations) == {kind}:
            forms = {name: simple(form) for name, form in variations[kind].items()}
            if None in forms.values():
                return None
            return forms if kind == "plural" else {"__device__": forms}
    return None


def xcode(value):
    """`simple`'s value as Xcode writes it (forms in sorted order)."""
    if isinstance(value, str):
        return unit(value)
    if "__device__" in value:
        return {"variations": {"device": {device: xcode(form) for device, form in sorted(value["__device__"].items())}}}
    return {"variations": {"plural": {category: xcode(form) for category, form in sorted(value.items())}}}


def texts(value):
    """Every text of a `simple` value."""
    if isinstance(value, str):
        return [value]
    forms = value["__device__"] if "__device__" in value else value
    return [text for form in forms.values() for text in texts(form)]


def unit_texts(node):
    """Every text of a language's entry, however it varies."""
    if not isinstance(node, dict):
        return []
    found = [node["stringUnit"]["value"]] if "stringUnit" in node else []
    for name, child in node.items():
        if name != "stringUnit":
            found += unit_texts(child)
    return found


def check_any(key, language, value, problems):
    """check_value, for device forms too."""
    if isinstance(value, dict) and "__device__" in value:
        for form in value["__device__"].values():
            check_any(key, language, form, problems)
    else:
        check_value(key, language, value, problems)


def base_text(key, localizations, base, source):
    """The base language's text of an entry in `simple`'s shape: its own entry, or the key when the base is the catalog's
    source language and the entry has none (en-GB: the English is the key); None when the base has no text."""
    if base in localizations:
        return simple(localizations[base])
    return key if base == source else None


def write_variant(name, catalog, code, base, data, problems):
    """Writes `code` into the catalog's entries when the variant file holds this catalog (a copy of `base`'s entry, or the
    file's own string), and takes it out when it doesn't (iOS then reads the base's table). Returns how many entries change;
    adds to `problems` what a person must decide: an own string whose key or base text changed, a base string with one of
    the file's words and neither an own string nor a place in "keep"."""
    holds = name in data["strings"]
    own = data["strings"].get(name, {})
    keep = set(data.get("keep", {}).get(name, []))
    words = [re.compile(word) for word in data.get("words", [])]
    source = catalog["sourceLanguage"]
    strings = catalog["strings"]
    problems += [f"{name} {key!r} [{code}]: the key is gone; take it out of {VARIANT_FILE.format(code)}" for key in own if key not in strings]
    changed = 0
    for key, entry in strings.items():
        localizations = entry.get("localizations", {})
        base_entry = localizations.get(base)
        base_value = base_text(key, localizations, base, source)
        english = simple(localizations[source]) if source in localizations else None
        if key in own:
            if base_value is None or base_value != own[key][base]:
                problems.append(f"{name} {key!r}: its {base} changed since its {code} was written; write it again")
            check_any(english if isinstance(english, str) else key, code, own[key][code], problems)
            wanted = xcode(own[key][code])
        else:
            if (base_entry is not None or base == source) and key not in keep:
                scanned = unit_texts(base_entry) if base_entry is not None else [key]
                said = [word.pattern for word in words if any(word.search(text) for text in scanned)]
                if said:
                    problems.append(f"{name} {key!r}: {base} says {said[0]!r}, which {code} says differently; give its {code} or keep it")
            # The base's entry; none for a source-language base the entry has no "en" of (iOS shows the key, the English).
            wanted = copy.deepcopy(base_entry) if base_entry is not None else None
        if not holds:
            wanted = None
        if localizations.get(code) != wanted:
            if wanted is None:
                del localizations[code]
            else:
                localizations[code] = wanted
            entry["localizations"] = dict(sorted(localizations.items()))
            changed += 1
    return changed


def variants(check):
    """Every regional variant into every catalog (`write_variant`); with `check`, nothing is written and what is off is said."""
    problems, off, ready = [], [], []
    files = {code: load_variant(code)[1] for code in VARIANTS}
    # Each catalog is read once and gets every variant before it is saved (two variants of one catalog, saved apart, would
    # each write over the other's).
    for name in CATALOGS:
        path, catalog, newline = load(name)
        written = []
        for code, base in VARIANTS.items():
            changed = write_variant(name, catalog, code, base, files[code], problems)
            if changed:
                off.append(f"{CATALOGS[name]}: {changed} entr{'y' if changed == 1 else 'ies'} of {code} to write")
                written.append((code, changed))
        if written:
            ready.append((path, catalog, newline, name, written))
    if problems:
        sys.exit("Nothing written:\n  " + "\n  ".join(problems))
    if check:
        if off:
            sys.exit("Out of date (scripts/strings.py variants writes them):\n  " + "\n  ".join(off))
        print("✔ Regional variants: " + ", ".join(VARIANTS) + " up to date")
        return
    for path, catalog, newline, name, written in ready:
        save(path, catalog, newline)
        for code, changed in written:
            print(f"✔ {code}: {changed} entries written in {CATALOGS[name]}")
    if not ready:
        print("✔ Regional variants: " + ", ".join(VARIANTS) + " up to date")


def add(name, json_path):
    path, catalog, newline = load(name)
    with open(json_path, encoding="utf-8") as handle:
        additions = json.load(handle)
    wanted = [language for language in languages(catalog) if language not in VARIANTS]
    source = catalog["sourceLanguage"]
    problems = []
    for key, values in additions.items():
        missing = [language for language in wanted if not values.get(language)]
        if missing:
            problems.append(f"{key!r}: missing {', '.join(missing)}")
        # A key that isn't its English (`LocalizedStringResource("step.next", defaultValue: "Next")`) gives the English as "en";
        # the placeholders are then the English's.
        english = values.get(source) if isinstance(values.get(source), str) else None
        if english == key:
            problems.append(f"{key!r}: the source language is the key; give \"en\" only for a key that isn't its English")
        for language, value in values.items():
            if language in ("comment", source) and isinstance(value, str):
                continue
            check_value(english or key, language, value, problems)
    # A regional variant takes its base's text unless the JSON gives its own (kept in its file with the base it was
    # written against); a key whose base changes or says one of the file's words needs it, and a file that "requires" the
    # variant (pt-PT) needs it for every key. en-GB's base is the source language: the key, or the JSON's "en".
    variant_files = []
    for code, base in VARIANTS.items():
        variant_path, data = load_variant(code)
        own = data["strings"].get(name, {})
        keep = set(data.get("keep", {}).get(name, []))
        words = [re.compile(word) for word in data.get("words", [])]

        def base_of(key, values):
            return values.get(base) if base != source else (values.get(source) or key)

        for key, values in additions.items():
            if code not in values and data.get("requires"):
                problems.append(f"{key!r}: missing {code} ({VARIANT_FILE.format(code)} requires it; it may be its {base}'s text)")
            if code in values or base_of(key, values) is None:
                continue
            if key in own and own[key][base] != base_of(key, values):
                problems.append(f"{key!r}: its {base} changes, so its {code} (own string) must be given again")
            elif key not in own and key not in keep and any(word.search(text) for word in words for text in texts(base_of(key, values))):
                problems.append(f"{key!r}: its {base} says what {code} says differently; give its {code} (or keep the key)")
        given = {key: values for key, values in additions.items() if code in values}
        if given:
            mine = data["strings"].setdefault(name, {})
            for key, values in given.items():
                if values[code] == base_of(key, values):
                    mine.pop(key, None)
                else:
                    mine[key] = {base: base_of(key, values), code: values[code]}
            data["strings"][name] = dict(sorted(mine.items()))
        variant_files.append((code, base, variant_path, data, bool(given)))
    if problems:
        sys.exit("Nothing written:\n  " + "\n  ".join(problems))

    strings = catalog["strings"]
    new_keys = [key for key in additions if key not in strings]
    points = insertion_points(list(strings), new_keys) if new_keys else []
    ordered = list(strings.items())
    # Insert from the end so earlier indexes stay valid.
    for key, point in sorted(zip(new_keys, points), key=lambda pair: -pair[1]):
        ordered.insert(point, (key, {}))
    for key, entry in ordered:
        if key not in additions:
            continue
        values = additions[key]
        updated = dict(entry)
        if values.get("comment"):
            updated["comment"] = values["comment"]
            updated.pop("isCommentAutoGenerated", None)
        # A language the JSON leaves out keeps what the catalog had (the source language's own value, for one).
        localizations = dict(entry.get("localizations", {}))
        for language in wanted:
            localizations[language] = localization(values[language])
        if values.get(source):
            localizations[source] = localization(values[source])
        updated["localizations"] = dict(sorted(localizations.items()))
        entry.clear()
        entry.update(sorted(updated.items()))
    catalog["strings"] = dict(ordered)
    elsewhere = []
    for code, base, _, data, _ in variant_files:
        write_variant(name, catalog, code, base, data, elsewhere)
    save(path, catalog, newline)
    for code, base, variant_path, data, given in variant_files:
        if given:
            save_variant(variant_path, data)
    print(f"✔ {len(new_keys)} added, {len(additions) - len(new_keys)} updated in {CATALOGS[name]}")
    if elsewhere:
        print("⚠ Regional variants, in other entries (scripts/strings.py variants --check):\n  " + "\n  ".join(elsewhere))


def missing(name):
    _, catalog, _ = load(name)
    wanted = languages(catalog)
    count = 0
    for key, entry in catalog["strings"].items():
        if entry.get("extractionState") == "stale" or entry.get("shouldTranslate") is False:
            continue
        localizations = entry.get("localizations", {})
        # A regional variant is checked by `variants --check`: it is absent wherever it says nothing of its own (en-GB from
        # every entry whose English is its key, all four from a catalog they change nothing in).
        absent = [language for language in wanted if language not in localizations and language not in VARIANTS]
        # A variant's copy of its base is as done as the base (en-GB's copy of an "en" Xcode left "new").
        new = [language for language, entry in localizations.items()
               if language != catalog["sourceLanguage"] and not translated(entry)
               and not (language in VARIANTS and entry == localizations.get(VARIANTS[language]))]
        if absent or new:
            count += 1
            print(f"{key!r}: missing {absent or '-'}; not translated yet {new or '-'}")
    print(f"{count} entr{'y' if count == 1 else 'ies'} to finish in {CATALOGS[name]}")


def translated(entry):
    """A language's entry is done: its value, or every plural form, translated."""
    plural = entry.get("variations", {}).get("plural")
    if plural:
        return all(form.get("stringUnit", {}).get("state") == "translated" for form in plural.values())
    return entry.get("stringUnit", {}).get("state") in (None, "translated")


def app_text():
    """Every Swift, JSON and plist file of the app, as one string to search (Swift comments blanked out)."""
    texts = []
    for folder, _, files in os.walk(os.path.join(ROOT, "Cue Studio")):
        for file in files:
            if file.endswith((".swift", ".json", ".plist")):
                with open(os.path.join(folder, file), encoding="utf-8", errors="ignore") as handle:
                    text = handle.read()
                texts.append(swift_unicode(strip_comments(text)) if file.endswith(".swift") else text)
    return "\n".join(texts)


def swift_unicode(text):
    """Swift's `\\u{201C}` escapes as the characters they stand for, the way the catalog's keys spell them."""
    return re.sub(r"\\u\{([0-9A-Fa-f]{1,8})\}", lambda match: chr(int(match.group(1), 16)), text)


def used(key, text):
    """Whether `key` is in the app as a string literal, or as Swift interpolations where it has %@ / %lld.

    The literal has to be a whole string (between its quotes): "Copy" is not used because "Copyright" is.
    """
    escaped = key.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
    for candidate in (escaped, key):
        if not SPECIFIER.search(candidate) and "%%" not in candidate:
            if '"' + candidate + '"' in text:
                return True
            continue
        parts = SPECIFIER.sub("\x00", candidate.replace("%%", "%")).split("\x00")
        pattern = '"' + r"\\\(.*?\)".join(re.escape(part) for part in parts) + '"'
        if re.search(pattern, text, re.DOTALL if "\n" in candidate else 0):
            return True
    return False


def report_unused(name, keys, label, remove):
    """Lists the `keys` of the catalog that no file of the app uses, and with `remove` deletes them."""
    # AppShortcuts phrases are written with `\(.applicationName)` / `\(\.$parameter)`, which the catalog spells
    # ${applicationName}: a text search can't tell them from nothing (and `--remove` would delete phrases in use),
    # and InfoPlist keys are not string literals in the code. Only Localizable is checked this way.
    if name != "Localizable":
        sys.exit(f"stale and unused only check Localizable, not {name}.")
    path, catalog, newline = load(name)
    text = app_text()
    gone = [key for key in keys if not used(key, text)]
    print(f"{len(keys)} {label} in {CATALOGS[name]}: {len(keys) - len(gone)} still in the app's files, {len(gone)} nowhere")
    for key in gone:
        print(f"  {key!r}")
    if remove and gone:
        for key in gone:
            del catalog["strings"][key]
        save(path, catalog, newline)
        print(f"✔ removed {len(gone)}")


def stale(name, remove):
    _, catalog, _ = load(name)
    keys = [key for key, entry in catalog["strings"].items() if entry.get("extractionState") == "stale"]
    report_unused(name, keys, "stale", remove)


def unused(name, remove):
    _, catalog, _ = load(name)
    report_unused(name, list(catalog["strings"]), "keys", remove)


def main(arguments):
    name = "Localizable"
    if "--catalog" in arguments:
        index = arguments.index("--catalog")
        name = arguments[index + 1]
        del arguments[index:index + 2]
    if name not in CATALOGS or not arguments:
        sys.exit(__doc__)
    command = arguments[0]
    if command == "add" and len(arguments) == 2:
        add(name, arguments[1])
    elif command == "missing" and len(arguments) == 1:
        missing(name)
    elif command == "stale" and len(arguments) in (1, 2):
        stale(name, remove="--remove" in arguments)
    elif command == "unused" and len(arguments) in (1, 2):
        unused(name, remove="--remove" in arguments)
    elif command == "variants" and len(arguments) in (1, 2):
        variants(check="--check" in arguments)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
