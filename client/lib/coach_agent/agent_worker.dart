/// The line to the coach agent running in a Web Worker
/// (client/coach_agent/src/worker.js lists the messages).
abstract interface class AgentWorker {
  void send(Map<String, Object?> message);

  /// Ends the agent, whatever it is doing.
  void close();
}

/// Starts the agent. [onMessage] gets everything it says; [onBroken] runs when
/// the worker cannot be loaded or crashes.
typedef OpenAgentWorker =
    AgentWorker Function({
      required void Function(Map<String, dynamic> message) onMessage,
      required void Function() onBroken,
    });
