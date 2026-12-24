# Photo pose guide (iPhone app)

Shows a pose outline on the camera so the person in the photo can match it.

**Status: look 2 (Color field) chosen on Dec 24, 2026. Workflow approved the same day. The paid part is a monthly plan ($4.99) with 10 new poses in an update each month; the next six sets wait in `next-poses/`. It has not been tried on a real iPhone yet.**

## What is here

- `App/`: the iPhone app (SwiftUI, iOS 18 and later, no outside packages)
- `Tests/` and `UITests/`: tests for the poses, saving, the free and paid rules, every purchase outcome, and tap-throughs of the whole app
- `project.yml`: makes the Xcode project with XcodeGen
- `scripts/check.sh`: builds, tests and photographs every screen on iOS 18, 26 and 27, on iPhones and an iPad. Start it by hand under Actions.
- `design/`: pictures of the five looks, five logos and the 17-step workflow
- `Translations/`: nine languages. They are left out of the app until the updates after the English release; `project-languages.yml` builds it with them for tests
- `design/interruptions.md`: what happens with a call, a full phone, a warm phone and so on, and the test for each
- `next-poses/`: finished sets of ten for later updates. `python3 scripts/next-month.py` moves the oldest one into the app
- `design/monthly-poses.png`: those 60 poses
- `design/logos/`: logo concepts A to E as SVG
- `design/pose-source/`: scripts that pose the MakeHuman CC0 body and trace the outlines (`fig.json` holds the traced shapes)

## Rules

- Everything runs on the phone. No server and no running costs.
- Start Mac builds by hand, never on every push, because the queue is shared.
- The mockup pictures contain sample photos under CC BY 2.0. Those are for mockups only and must never ship in the app.
