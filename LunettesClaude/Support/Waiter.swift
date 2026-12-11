import Foundation
import UIKit

/// Attente à usage unique : quelqu'un appelle `fulfill`, quelqu'un d'autre `wait`
/// (dans n'importe quel ordre). Rend `nil` si le délai expire avant.
final class Waiter<T>: @unchecked Sendable {
  private let lock = NSLock()
  private var value: T?
  private var continuation: CheckedContinuation<T?, Never>?
  private var finished = false

  func fulfill(_ newValue: T) {
    lock.lock()
    if finished {
      lock.unlock()
      return
    }
    if let continuation {
      self.continuation = nil
      finished = true
      lock.unlock()
      continuation.resume(returning: newValue)
      return
    }
    if value == nil { value = newValue }
    lock.unlock()
  }

  /// Annule l'attente en cours (rend `nil`).
  func cancel() {
    lock.lock()
    let pending = continuation
    continuation = nil
    finished = true
    lock.unlock()
    pending?.resume(returning: nil)
  }

  func wait(timeout: TimeInterval) async -> T? {
    await withCheckedContinuation { (continuation: CheckedContinuation<T?, Never>) in
      lock.lock()
      if let stored = value {
        value = nil
        finished = true
        lock.unlock()
        continuation.resume(returning: stored)
        return
      }
      if finished {
        lock.unlock()
        continuation.resume(returning: nil)
        return
      }
      self.continuation = continuation
      lock.unlock()
      DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [self] in
        self.cancel()
      }
    }
  }
}

/// Garde la dernière image reçue de la caméra des lunettes (accès multi-thread).
final class FrameStore: @unchecked Sendable {
  private let lock = NSLock()
  private var image: UIImage?

  func set(_ newImage: UIImage) {
    lock.lock()
    image = newImage
    lock.unlock()
  }

  func latest() -> UIImage? {
    lock.lock()
    defer { lock.unlock() }
    return image
  }

  func reset() {
    lock.lock()
    image = nil
    lock.unlock()
  }
}

extension UIImage {
  /// Réduit l'image (côté le plus long ≤ maxSide) et l'encode en JPEG pour l'API Claude.
  func jpegForClaude(maxSide: CGFloat = 1568, quality: CGFloat = 0.8) -> Data? {
    let longest = max(size.width, size.height)
    guard longest > 0 else { return nil }
    let scale = min(1, maxSide / longest)
    let target = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
      draw(in: CGRect(origin: .zero, size: target))
    }
    return resized.jpegData(compressionQuality: quality)
  }
}
