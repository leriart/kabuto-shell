# Kabuto backend (Go)

Kabuto Shell's backend is written in standard Go with no external
dependencies. Executables live in `backend/cmd/<name>` and are built into
`backend/bin/` with `scripts/build-backend.sh`. Tests remain in Python and
validate both pure logic and the compiled executables.
