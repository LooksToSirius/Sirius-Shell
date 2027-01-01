# Contributing to Sirius Shell

Thanks for wanting to help. Sirius is maintained by LooksToSirius.
Issues and pull requests are read and tested; the maintainer decides
what merges. Small, focused changes merge fastest.

## Reporting a bug

Use the bug report template. The things that actually get a bug
fixed:

- Your distro, Hyprland version, Quickshell version and Qt version.
- The output of `python3 scripts/doctor.py`.
- Exact steps to reproduce, starting from a clean state if you can.
- What you expected, what happened instead.
- A screenshot or short recording for anything visual. A picture of
  the problem beats three paragraphs describing it.
- The relevant lines of the Quickshell log, if there are errors.

"Reload failed" reports: include the first error line from the log.
That line is almost always the whole story.

## Requesting a feature

Use the feature request template. Describe the problem you are
trying to solve, not only the solution you imagine. Sirius is
opinionated: customization is welcome, but a setting that does
nothing, or two settings that do the same thing, will not merge.

## Pull requests

1. Fork the repository and branch from `main`.
2. Keep the change to one thing. A PR that fixes a bug and restyles
   three menus will be asked to split.
3. Run the test suite before opening the PR:

   ```sh
   python3 tests/check.py
   ```

   It must be fully green. If your change needs a new test, add it;
   the suite is how regressions stay out.
4. Test on your own machine, on screen, not only in theory. Say in
   the PR what you actually clicked and saw.
5. Fill in the PR template honestly, including what you did not
   test.

## House rules

These are not style preferences; breaking them is how this shell
stays coherent:

1. **Every setting needs a real consumer.** A new option means: a
   property in Config, a key in the persisted list, and code that
   visibly reacts to it. A setting that does nothing is a bug.
2. **Colors come from tokens.** No loose hex values outside palettes,
   presets and the analyzer ramp. New color, new token in the theme.
3. **Animations come from motion tokens**, so the animation style
   the user picked applies everywhere.
4. **Every new UI string ships in all eight languages.** Write it
   with `I18n.tr("...")` and add the translation to every
   dictionary. A missing translation falls back, but it is a bug,
   not a final state. Dates and times go through the locale helpers,
   never a fixed format.
5. **One instance per surface.** Panels register with the open-only
   logic, and layer namespaces are `sirius:<name>` when the surface
   should blur, `siriusnoblur:<name>` when it must not.
6. **Scripts are called from one place** and documented where they
   live.
7. **Defaults stay conservative.** Expensive visuals are opt-in.
   Sirius must keep running well on modest hardware; a strong
   machine can turn things up in Settings.
8. **No fake precision.** Meters show real measured values or
   nothing. Never present an estimate as a measurement.
9. **English in the repository.** Code, comments, commits, issues
   and docs. The interface itself speaks eight languages.

## What will not merge

- A plugin system. Sirius is deliberately one coherent shell, not a
  platform. The declarative command widget covers most scripting
  needs. This may be revisited one day if the community grows.
- Settings without consumers, duplicated settings, or menus that
  duplicate another menu.
- Anything that phones home, tracks users, or needs an account.
  Sirius runs on your machine and talks to nothing.

## Questions and discussion

For help and discussion, use the
[Discord](https://discord.gg/nSwua24WVe). For bugs and features,
GitHub issues keep everything in one place.

By contributing, you agree that your contribution is licensed under
GPL-3.0, the same license as the project.
