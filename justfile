# Everything CI runs.
default: verify

verify: check example broken

# Format, lints and tests.
check:
    dart format --output none --set-exit-if-changed .
    flutter analyze
    flutter test

# The demo builds, and its own tests pass.
example:
    cd example && flutter test
    cd example && flutter build web

# Takes the rules out one at a time. Fails unless the tests catch every one.
broken:
    dart run tool/break_it.dart
