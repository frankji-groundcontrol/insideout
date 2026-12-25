import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'agent_worker.dart';

const OpenAgentWorker openAgentWorker = _open;

AgentWorker _open({
  required void Function(Map<String, dynamic> message) onMessage,
  required void Function() onBroken,
}) {
  final url = Uri.parse(web.document.baseURI).resolve('coach/worker.js');
  final worker = web.Worker(url.toString().toJS);
  worker.onmessage = ((web.MessageEvent event) {
    final data = (event.data as JSString).toDart;
    onMessage(jsonDecode(data) as Map<String, dynamic>);
  }).toJS;
  worker.onerror = ((web.Event _) => onBroken()).toJS;
  return _WebAgentWorker(worker);
}

class _WebAgentWorker implements AgentWorker {
  _WebAgentWorker(this._worker);

  final web.Worker _worker;

  @override
  void send(Map<String, Object?> message) =>
      _worker.postMessage(jsonEncode(message).toJS);

  @override
  void close() => _worker.terminate();
}
