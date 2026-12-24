# When something goes wrong halfway

**Why someone comes back next week:** every time they photograph a person, that person asks "what do I do with my hands?", and the app answers it on the camera itself.

| What happens | What the app does | How it is tested |
|---|---|---|
| No internet | Everything works except buying. The price says it could not load, with Try again | `testStoreDownAndNothingToRestore` |
| A call or another app takes the camera | The picture area says so and the timer stops. It comes back by itself | `testCallsAndHeatPauseTheCamera`, `testPausedCameraSaysWhy`, real iPhone |
| The phone is too warm | Fewer pictures a second first. If iOS stops the camera, the picture area says why | same tests, real iPhone after 20 minutes of use |
| Low Power Mode | Fewer pictures a second in the picture area. The saved photo and the timer do not change | `testCallsAndHeatPauseTheCamera`, real iPhone |
| Leaving the app during the timer | The timer stops, so no photo is taken by surprise | `testLeavingStopsTheTimer` |
| The app is closed before the photo is saved | The photo is shown and saved at the next start | `testPhotoWaitsUntilItIsSaved`, `testFullPhoneAndClosingKeepThePhoto` |
| The phone is full | Says so, with Try again and Share. Asks before deleting the photo | `testFullPhoneAndClosingKeepThePhoto` |
| Camera permission removed later | Says so, links to Settings, and poses can still be browsed | `testRefusedCameraIsNotADeadEnd` |
| Photos permission refused or removed later | The photo can be shared. After turning it on, the photo saves at the next start | `testRefusingPhotosStillShowsAndShares` |
| The plan ends | Back to the free poses. Own outlines stay, and can be used, sent and deleted | `testPlanEndsWhileTheAppIsOpen`, `testRefundKeepsOwnOutlines`, `testOutlinesCanBeSentAndDeleted` |
| An update of the app | Saved outlines carry a version number, and older files must open | `testOlderAndNewerFilesOpen`, `testFileFromVersionOneOpens` |

The oldest iOS version is 18. Outlines are kept in the app's own folder on the phone. There is no server.
Simulators do not show heat or speed, so those rows also need a real iPhone before submission.
