import Foundation

/// WebSocket client for `/v1/ws` — receives `message.created`, `match.created`, etc.
@MainActor
final class VeloraRealtimeService {
  static let shared = VeloraRealtimeService()

  typealias EventHandler = @MainActor (String, [String: Any]) -> Void

  private var webSocket: URLSessionWebSocketTask?
  private var listenTask: Task<Void, Never>?
  private var pingTask: Task<Void, Never>?
  private var reconnectTask: Task<Void, Never>?
  private var isConnecting = false
  private var shouldStayConnected = false

  var onEvent: EventHandler?

  private init() {}

  func connect() {
    guard AuthTokenStore.accessToken != nil else { return }
    shouldStayConnected = true
    reconnectTask?.cancel()
    reconnectTask = nil
    openSocket()
  }

  func disconnect() {
    shouldStayConnected = false
    reconnectTask?.cancel()
    reconnectTask = nil
    listenTask?.cancel()
    listenTask = nil
    pingTask?.cancel()
    pingTask = nil
    webSocket?.cancel(with: .goingAway, reason: nil)
    webSocket = nil
    isConnecting = false
  }

  /// Call after token refresh or when returning to foreground.
  func reconnect() {
    guard shouldStayConnected || AuthTokenStore.accessToken != nil else { return }
    shouldStayConnected = true
    webSocket?.cancel(with: .goingAway, reason: nil)
    webSocket = nil
    listenTask?.cancel()
    listenTask = nil
    pingTask?.cancel()
    pingTask = nil
    isConnecting = false
    openSocket()
  }

  private func openSocket() {
    guard shouldStayConnected, !isConnecting else { return }
    guard let token = AuthTokenStore.accessToken, !token.isEmpty else { return }
    guard let base = VeloraConfig.webSocketBaseURL else { return }

    var components = URLComponents(url: base, resolvingAgainstBaseURL: false)
    components?.queryItems = [URLQueryItem(name: "token", value: token)]
    guard let url = components?.url else { return }

    isConnecting = true
    let session = URLSession(configuration: .default)
    let task = session.webSocketTask(with: url)
    webSocket = task
    task.resume()
    isConnecting = false

    listenTask?.cancel()
    listenTask = Task { [weak self] in
      await self?.listen()
    }

    pingTask?.cancel()
    pingTask = Task { [weak self] in
      await self?.pingLoop()
    }
  }

  private func listen() async {
    while !Task.isCancelled, let socket = webSocket {
      do {
        let message = try await socket.receive()
        switch message {
        case .string(let text):
          dispatchFrame(text)
        case .data(let data):
          if let text = String(data: data, encoding: .utf8) {
            dispatchFrame(text)
          }
        @unknown default:
          break
        }
      } catch {
        guard shouldStayConnected, !Task.isCancelled else { return }
        scheduleReconnect(after: 2)
        return
      }
    }
  }

  private func pingLoop() async {
    while !Task.isCancelled, webSocket != nil {
      try? await Task.sleep(nanoseconds: 25_000_000_000)
      guard !Task.isCancelled, let socket = webSocket else { return }
      do {
        try await socket.send(.string("ping"))
      } catch {
        guard shouldStayConnected else { return }
        scheduleReconnect(after: 2)
        return
      }
    }
  }

  private func dispatchFrame(_ text: String) {
    guard let data = text.data(using: .utf8),
          let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let type = json["type"] as? String
    else { return }

    let payload = json["data"] as? [String: Any] ?? [:]
    onEvent?(type, payload)
  }

  private func scheduleReconnect(after seconds: UInt64) {
    guard shouldStayConnected else { return }
    reconnectTask?.cancel()
    reconnectTask = Task { [weak self] in
      try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
      guard !Task.isCancelled else { return }
      await self?.openSocket()
    }
  }
}
