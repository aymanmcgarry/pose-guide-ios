# Photo pose guide (iPhone app)

Shows a pose outline on the camera so the person in the photo can match it.

**Status: look 2 (Color field) chosen on Dec 24, 2026. Workflow and price ($14.99 once) approved the same day. The app is built and every test passes in the simulator. It has not been tried on a real iPhone yet.**

- [Plan and price](https://claude.ai/artifact/Gs8fc9GoR95V7ASkdcQcGh)
- [Looks, logos and every step](https://claude.ai/artifact/6GwogCuNBrBBSkwaV54LXn)

## What is here

- `App/`: the iPhone app (SwiftUI, iOS 17 and later, no outside packages)
- `Tests/`: tests for the poses, the free and paid rules, the purchase and the outline maker
- `project.yml`: makes the Xcode project with XcodeGen
- `scripts/check.sh`: builds, tests and takes a screenshot of every screen on a Mac. Start it by hand under Actions.
- `design/`: pictures of the five looks, five logos and the 17-step workflow
- `design/logos/`: logo concepts A to E as SVG
- `design/pose-source/`: scripts that pose the MakeHuman CC0 body and trace the outlines (`fig.json` holds the traced shapes)

## Rules

- Everything runs on the phone. No server and no running costs.
- Mac builds use free minutes only. They are shared with other apps, so run them by hand, never on every push.
- The mockup pictures contain sample photos under CC BY 2.0. Those are for mockups only and must never ship in the app.
