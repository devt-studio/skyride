import Foundation

@main
enum VerifyNative {
    static func main() throws {
        var cursor = PilotCursor(width: 780, height: 1688)
        let open = try cursor.decode(["type": "computer.text", "text": "[[skydive:open:계산기]]"], now: 1)
        precondition(open == .action(.open("계산기")))
        let click = try cursor.decode(["type": "computer.click", "x": 390, "y": 422], now: 2)
        precondition(click == .action(.tap(CGPoint(x: 0.5, y: 0.25))))
        let hold = try cursor.decode(["type": "computer.click", "button": "right", "x": 390, "y": 422], now: 3)
        precondition(hold == .action(.hold(CGPoint(x: 0.5, y: 0.25), 0.9)))
        var scope = ScreenScope()
        scope.bind(14, at: 1)
        let tap = Input(id: UUID(), runner: UUID(), call: UUID(), tick: 2,
                        gesture: .tap(0.5, 0.25), view: scope.view)
        precondition(scope.permits(tap, visiblePID: 14))
        scope.bind(25, at: 3)
        precondition(!scope.permits(tap, visiblePID: 25))
        scope.bind(14, at: 4)
        precondition(!scope.permits(tap, visiblePID: 14))
        var video = FreshView()
        precondition(video.update(scope.view, after: 4))
        video.presented(scope.view, captured: 3, now: 5)
        precondition(!video.admits(5))
        video.presented(scope.view, captured: 5, now: 6)
        precondition(video.admits(6))
        precondition(!TapReceipt.accepted.verified(touched: false, elapsed: 1))
        precondition(TapReceipt.accepted.verified(touched: true, elapsed: 1))
        print("PASS native Korean app launch, tap, hold, stale commands, frame freshness and touch feedback")
    }
}
