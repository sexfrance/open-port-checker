# Contributing

Thanks for helping. This is a small tool, and the goal is to keep it small:
one bash script, no dependencies beyond curl (or wget) and the usual system
tools.

## Reporting a problem

Open an issue with:

- the command you ran and its full output (remove anything private),
- your OS and `bash --version`,
- for `--self-test`: which of `ss`, `netstat` or `lsof` you have.

## Pull requests

1. Keep the script working on bash 3.2 (macOS) and newer: no associative
   arrays, no `mapfile`, no `${var,,}`.
2. Run the same checks as CI before you push:

   ```bash
   bash -n port-check.sh
   shellcheck -x port-check.sh
   bash port-check.sh --self-test
   ```

3. Keep messages plain and calm: say what happened and what to do next.
4. Add a line to `CHANGELOG.md` under "Unreleased".

The remote check must only ever test the address the request comes from.
Changes that add a way to test another address will not be accepted.

## Security

If you find a way to make the checker test an address other than the
caller's own, please do not open a public issue. Write to
support@velordp.cloud instead.
