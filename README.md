# Photo pose guide (iPhone app)

Shows a pose outline on the camera so the person in the photo can match it.

**Status: look 2 (Color field) chosen on Dec 24, 2026. Workflow and price ($14.99 once) approved the same day. The app is built and every test passes in the simulator. It has not been tried on a real iPhone yet.**

## What is here

- `App/`: the iPhone app (SwiftUI, iOS 18 and later, no outside packages)
- `Tests/` and `UITests/`: tests for the poses, saving, the free and paid rules, every purchase outcome, and tap-throughs of the whole app
- `project.yml`: makes the Xcode project with XcodeGen
- `scripts/check.sh`: builds, tests and photographs every screen on iOS 18, 26 and 27, on iPhones and an iPad. Start it by hand under Actions.
- `design/`: pictures of the five looks, five logos and the 17-step workflow
- `design/logos/`: logo concepts A to E as SVG
- `design/pose-source/`: scripts that pose the MakeHuman CC0 body and trace the outlines (`fig.json` holds the traced shapes)

## Rules

- Everything runs on the phone. No server and no running costs.
- Start Mac builds by hand, never on every push, because the queue is shared.
- The mockup pictures contain sample photos under CC BY 2.0. Those are for mockups only and must never ship in the app.
