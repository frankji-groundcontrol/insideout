import 'dart:async';

import '../api/client.dart';
import '../api/errors.dart';
import '../api/models.dart';
import 'agent_worker.dart';

/// Loads the agent with a chat.
Map<String, Object?> agentInit(
  ApiClient api,
  Conversation conversation,
  String locale, {
  String? rootId,
  List<String>? mine,
}) => {
  'type': 'init',
  'apiBase': Uri.base.resolve(api.baseUrl).toString(),
  'conversationId': conversation.id,
  if (conversation.aboutPlan) ...{
    'projectId': conversation.projectId,
    'rootId': ?rootId,
    'mine': ?mine,
  } else
    'prdId': conversation.prdId,
  'locale': locale,
};

/// Gives the agent the person's message to answer.
Map<String, Object?> agentPrompt(ChatMessage message) => {
  'type': 'prompt',
  'text': message.content,
  if (message.images.isNotEmpty)
    'images': [for (final image in message.images) image.toJson()],
};

/// Gives [worker] a fresh short-lived token, or the status it was refused with.
Future<void> sendAgentToken(ApiClient api, AgentWorker? worker) async {
  try {
    final t = await api.agentToken();
    worker?.send({'type': 'token', 'token': t.token, 'expiresAt': t.expiresAt});
  } catch (e) {
    final status = e is ApiException ? e.status : 0;
    worker?.send({'type': 'token', 'status': status});
  }
}

/// The error a worker's "failed" message stands for; status 0 is a lost
/// connection.
Object agentFailure(Map<String, dynamic> m) {
  final status = m['status'] as int?;
  return status == 0 ? TimeoutException('coach') : toApiError(status, m);
}
