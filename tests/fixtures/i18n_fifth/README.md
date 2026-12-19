Fixture for `tests/unit/core/test_localization.gd`: a fifth language (`de.json`, two keys only) next
to a copy of `en.json`. It proves that a new language needs only a JSON file: it is listed, named
natively, offered by the pickers and falls back to English for missing keys. Not shipped; not checked
by `tools/check_i18n.py` (which checks `i18n/` only).
