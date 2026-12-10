# C and C++ formatting

Vaylora uses Sparkle's exact .clang-format configuration and clang-format
21.1.0. GitHub Actions checks every tracked C and C++ source/header, including
tests and sparkle_addon. JSON files are not reformatted.

To apply formatting locally from the repository root with clang-format
21.1.0 installed (Git Bash on Windows or a Unix shell):

```sh
git ls-files -z -- '*.cpp' '*.hpp' '*.c' '*.h' '*.cc' '*.hh' '*.cxx' '*.hxx' |
  xargs -0 -r clang-format --style=file -i
```

The CI format job fails on violations and publishes a clang-format-patch
artifact with the suggested changes. The Windows build and tests run
independently, so both results remain available.
