"""Do the tests notice when a line of the app is broken?

broken.py list              one line per broken line: its name and the test that must fail
broken.py apply             puts a switch at every line below. Only for a throwaway copy on the test Mac, never commit the result
broken.py check             the lines below are still found in the app, each exactly once (runs in scripts/text.sh)

One build then holds every mistake, and BROKEN=<name> turns one of them on. See `check.sh broken`.
"""
import sys

APP, MODEL, STORE = 'App/PoseStencilApp.swift', 'App/Core/AppModel.swift', 'App/Core/Store.swift'
CAMERA, LIST, RESULT, PAY = 'App/Views/CameraScreen.swift', 'App/Views/PoseListView.swift', 'App/Views/ResultView.swift', 'App/Views/PaywallView.swift'
SCREEN, WALK = 'PoseStencilUITests/ExperienceTests/', 'PoseStencilUITests/WalkthroughTests/testFromFirstOpenToFullSet'
MONEY, RULES, SAVE = 'PoseStencilTests/MoneyTests/', 'PoseStencilTests/ModelTests/', 'PoseStencilTests/SavingTests/'

# name, file, the words around the line, the line itself, what stands there when it is broken ('' = nothing), the test that must fail.
LINES = [
    # Free and paid
    ('ended-plan-keeps-pose', APP, 'if !paid { @ }', 'model.leaveLockedPose()', '', SCREEN + 'testPaidPoseLeavesTheCameraWhenThePlanEnds'),
    ('ended-while-closed-keeps-pose', APP, 'await model.store.refresh()\n                @', 'model.leaveLockedPose()', '', SCREEN + 'testPlanStaysAfterClosingAndEndsWhileClosed'),
    ('locked-pose-opens', LIST, 'private func choose(_ pose: Pose) {\n        if @ {', 'model.access.canUse(pose)', 'true', WALK),
    ('second-outline-free', LIST, 'if @ { picking = true }', 'model.access.canMakeOwnOutline', 'true', SCREEN + 'testFreeOutlineLimitAndDelete'),
    ('next-pose-reaches-paid', MODEL, 'poses.filter { @ && !loved', 'access.canUse($0)', 'true', RULES + 'testNextPoseStaysWithTheFreeOnes'),
    ('heart-opens-pose', MODEL, 'heartPoses.filter(@)', 'access.canUse', '{ _ in true }', MONEY + 'testHeartsAreKeptAndComeFirst'),
    ('outlines-not-counted', MODEL, 'own.insert(made, at: 0)\n        @', 'ownMade += 1', '', SCREEN + 'testFreeOutlineLimitAndDelete'),
    ('price-page-every-time', PAY, '.onAppear { @ }', 'model.sawPrice = true', '', WALK),
    ('price-page-never', RESULT, 'else if @ { paywall = true }', 'model.shouldShowPrice(after: shot)', 'false', WALK),
    # Buying
    ('no-look-on-last-day', STORE, '#endif\n        @', 'lookAgain(at: until)', '', MONEY + 'testThePosesCloseByThemselvesOnTheLastDay'),
    ('no-look-on-last-day-in-app', STORE, None, 'no-look-on-last-day', None, SCREEN + 'testPaidPoseLeavesTheCameraWhenThePlanEnds'),
    ('waits-forever-owned', STORE, 'if owned, let group, let known = await @, !known.isEmpty', 'statuses(of: group)', 'askApple(group)', MONEY + 'testNoAnswerFromAppleHoldsNothingUp'),
    ('waits-forever-plan', STORE, 'let status = await @?.first', 'statuses(of: group)', 'askApple(group)', MONEY + 'testNoAnswerFromAppleHoldsNothingUp'),
    ('news-ignored', STORE, 'await transaction.finish() }\n                    @', 'await self?.refresh()', '', None),
    ('news-ignored-status', STORE, 'Status.updates { @ }', 'await self?.refresh()', '', None),
    ('news-ignored-both', STORE, None, 'news-ignored news-ignored-status', None, MONEY + 'testParentSaysYes'),
    ('approved-not-finished', STORE, 'if case .verified(let transaction) = update { @ }', 'await transaction.finish()', '', MONEY + 'testApprovedPurchaseIsFinished'),
    ('bought-not-finished', STORE, 'case .success(.verified(let transaction)):\n                    @', 'await transaction.finish()', '', MONEY + 'testEveryPurchaseIsFinished'),
    ('restore-looks-nowhere', STORE, 'try? await AppStore.sync()\n        @', 'await refresh()', '', MONEY + 'testRestoreFindsARunningPlan'),
    ('price-page-stays-after-paying', PAY, 'now in if now { @ }', 'finish()', '', WALK),
    # Saving
    ('deleted-outline-returns', MODEL, 'own.removeAll { $0.id == target.id }\n        @', 'saveOwn()', '', SCREEN + 'testOutlinesCanBeSentAndDeleted'),
    ('deleted-outline-returns-list', MODEL, None, 'deleted-outline-returns', None, SCREEN + 'testFreeOutlineLimitAndDelete'),
    ('new-outline-lost', MODEL, 'ownMade += 1\n        @', 'saveOwn()', '', SCREEN + 'testFreeOutlineLimitAndDelete'),
    ('count-lost', MODEL, 'var ownMade: Int { didSet { @ } }', 'defaults.set(ownMade, forKey: "ownMade")', '', SCREEN + 'testFreeOutlineLimitAndDelete'),
    ('hearts-lost', MODEL, 'var hearts: [String] { didSet { @ } }', 'defaults.set(hearts, forKey: "hearts")', '', SCREEN + 'testHearts'),
    ('timer-lost', MODEL, 'var timer: Int { didSet { @ } }', 'defaults.set(timer, forKey: "timer")', '', SCREEN + 'testClosingTheAppKeepsThePlace'),
    ('pose-lost', MODEL, 'if !next.isSwap { @ }', 'defaults.set(next.id, forKey: "pose")', '', SCREEN + 'testClosingTheAppKeepsThePlace'),
    ('welcome-returns', MODEL, 'var started: Bool { didSet { @ } }', 'defaults.set(started, forKey: "started")', '', SCREEN + 'testRefusingPhotosStillShowsAndShares'),
    ('color-lost', MODEL, 'var lineColor: LineColor { didSet { @ } }', 'defaults.set(lineColor.rawValue, forKey: "lineColor")', '', SCREEN + 'testLineChoicesStayAfterClosing'),
    ('width-lost', MODEL, 'var thickLine: Bool { didSet { @ } }', 'defaults.set(thickLine, forKey: "thickLine")', '', SCREEN + 'testLineChoicesStayAfterClosing'),
    ('hint-returns', MODEL, 'moving the outline.\n        @', 'hintDone = true', '', SCREEN + 'testTheHintGoesAway'),
    ('price-page-again-next-start', MODEL, 'var sawPrice: Bool { didSet { @ } }', 'defaults.set(sawPrice, forKey: "sawPrice")', '', MONEY + 'testPaidScreenComesByItselfOnce'),
    ('photos-not-counted', MODEL, 'if target.saved { @ }', 'savedPhotos += 1', '', SCREEN + 'testRatingQuestionComesOnceAfterTheFifthPhoto'),
    ('rating-again', RESULT, '!paywall else { return }\n            @', 'model.askedRating = true', '', SCREEN + 'testRatingQuestionComesOnceAfterTheFifthPhoto'),
    ('deleted-photo-returns', MODEL, 'func closeShot() {\n        @', 'waiting.drop()', '', SCREEN + 'testRefusingPhotosStillShowsAndShares'),
    ('unsaved-photo-lost', CAMERA, 'await model.camera.start()\n            @', 'await model.finishWaitingPhoto()', '', SCREEN + 'testFullPhoneAndClosingKeepThePhoto'),
    ('saved-photo-returns', MODEL, 'if target.saved, let file = target.file { @ }', 'target.file = waiting.release(file)', '', SCREEN + 'testFullPhoneAndClosingKeepThePhoto'),
    # Taking the photo
    ('timer-early', MODEL, 'start + .seconds(@))', 'timer - left + 1', 'timer - left', RULES + 'testTheTimerTakesThePhotoOnTime'),
    ('timer-runs-in-background', CAMERA, 'now == .background {\n                @', 'model.stopCountdown()', '', SCREEN + 'testLeavingStopsTheTimer'),
    ('call-does-not-stop-timer', MODEL, 'countdown == nil || @ {', 'camera.pause != nil', 'false', RULES + 'testACallStopsTheTimer'),
    ('double-tap-stops-timer', MODEL, 'if @ { countdown = nil }', 'Date.now.timeIntervalSince(countdownStart) > 0.5', 'true', SCREEN + 'testDoubleTapTakesOnePhotoAndKeepsTheTimer'),
    ('double-tap-two-outlines', LIST, 'guard @ else { return }\n                        used = true', '!used', 'true', SCREEN + 'testFreeOutlineLimitAndDelete'),
    ('nobody-looks-fine', RESULT, 'Headline(@ ? "Photo saved"', 'nobody', 'false', SCREEN + 'testSwapWithNobodyInThePhoto'),
]


def changes():
    """For each broken line: its file, where it starts, the line, and the line with a switch around it."""
    found, wrong = [], []
    for name, file, around, line, broken, _ in LINES:
        if around is None: continue
        text, whole = open(file, encoding='utf-8').read(), around.replace('@', line)
        if text.count(whole) != 1:
            wrong.append(f'{name}: found {text.count(whole)} times in {file}')
            continue
        on = f'Broken.on("{name}")'
        found.append((file, text.index(whole) + around.index('@'), line, f'({on} ? {broken} : {line})' if broken else f'if !{on} {{ {line} }}'))
    if wrong: sys.exit('LINES THAT NO LONGER EXIST, see scripts/broken.py\n' + '\n'.join(wrong))
    return found


def apply():
    # From the end of each file to its start, so the places before stay right.
    for file, start, line, new in sorted(changes(), reverse=True):
        text = open(file, encoding='utf-8').read()
        assert text[start:].startswith(line)
        open(file, 'w', encoding='utf-8').write(text[:start] + new + text[start + len(line):])
    with open(APP, 'a', encoding='utf-8') as app:
        app.write('''
enum Broken {
    private static let names = Set((ProcessInfo.processInfo.environment["BROKEN"] ?? "").split(separator: " ").map(String.init))
    static func on(_ name: String) -> Bool { names.contains(name) }
}
''')
    helper, line = 'UITests/Helpers.swift', 'app.launchEnvironment["SAMPLES"] = samples'
    text = open(helper, encoding='utf-8').read()
    assert text.count(line) == 1
    open(helper, 'w', encoding='utf-8').write(text.replace(line, line + '\n        app.launchEnvironment["BROKEN"] = ProcessInfo.processInfo.environment["BROKEN"] ?? ""'))


if sys.argv[1] == 'list':
    for name, _, around, line, _, test in LINES:
        if test: print(name, test, *(line.split() if around is None else [name]))
elif sys.argv[1] == 'apply': apply()
elif sys.argv[1] == 'check': print(len(changes()), 'lines to break,', sum(1 for l in LINES if l[5]), 'tries')
