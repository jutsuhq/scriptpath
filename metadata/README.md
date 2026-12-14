# App Store metadata

Per-locale App Store metadata in the format of the `asc` CLI, as submitted for 1.0.0:

- `app-info/<locale>.json`: name and subtitle (30 characters each), privacy policy URL.
- `version/<version>/<locale>.json`: keywords (100 characters), description, promotional text, support and marketing URLs.

The files are generated from the maintainer's keyword research, so edit them in a PR only to fix a mistake in the copy. Check and apply:

```bash
asc metadata validate --dir metadata
asc metadata plan --app 6847059951 --version 1.0.0 --dir metadata
asc metadata apply --app 6847059951 --version 1.0.0 --dir metadata --confirm
```
