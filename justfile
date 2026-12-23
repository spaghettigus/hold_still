# Everything CI runs.
default: verify

verify: check example new-app break-it

# Format, lints and tests.
check:
    dart format --output none --set-exit-if-changed .
    flutter analyze
    flutter test

# The demo builds, and its own tests pass.
example:
    cd example && flutter test
    cd example && flutter build web

# Follows the README in a brand new app.
new-app:
    dart run tool/new_app.dart

# Takes the rules out one at a time. Fails unless the tests catch every one.
break-it:
    dart run tool/break_it.dart
