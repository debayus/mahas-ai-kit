# Working on the kit

```bash
bash tests/run.sh
```

The tests build setups from the templates for each combination of choices and run `verify.sh` on them, check that `verify.sh` rejects broken setups, and run `detect.sh` on small repositories made for the test. They need bash, git, and python3, and write only to a temporary folder.

## Releasing a version

A new version needs `skills/setup/upgrades/<version>.md`: what changed in the files a project already has, written so that it can be applied as a diff. The format is in [upgrades/README.md](../skills/setup/upgrades/README.md). The tests fail when the version in `.claude-plugin/plugin.json` has no note, or when a note names a template that does not exist.

[Back to the README](../README.md)
