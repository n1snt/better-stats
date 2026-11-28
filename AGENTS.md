# Better Stats

Use `../stats` at `d57b39db7720ddf5cb1a9f25638d008e742faffb` to check how CPU, RAM, Network and Sensors work. Write changes here.

- Keep sampling off the main thread. Touch AppKit on the main actor.
- Share a measurement if two views need it. Skip work when nothing needs the result.
- Use Swift 6 types for measurements, units and settings. Keep OS data conversion inside the reader that owns it.
- Treat a failed read as missing data. Never display it as zero.
- Keep each file focused on a reader, model, view or other clear job.
- Port a reference test when one exists. Add a fixture when the reference lacks a test. Record where expected values came from.
- Run `make test` and `make app`. Compare performance at the same refresh rate.
- Document decisions in `docs/` in plain English. Say what changed and why.
