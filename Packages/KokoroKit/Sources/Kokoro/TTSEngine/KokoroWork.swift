import MLX

/// Lets the app hold the voice between steps, for example while it is off screen.
public enum KokoroWork {
  nonisolated(unsafe) public static var betweenSteps: @Sendable () -> Void = {}
}

/// Finish a step on the graphics chip before planning the next.
func finishStep(_ arrays: MLXArray...) {
  eval(arrays)
  KokoroWork.betweenSteps()
}
