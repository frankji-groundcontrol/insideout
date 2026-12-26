import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/client.dart';
import '../../api/errors.dart';
import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../widgets/guarded_action.dart';

/// The coach's chats on a page: which one is open, its transcript, and
/// the ways to another. Answers can come late, so each is written only while
/// the chat it belongs to is still the open one.
mixin CoachConversation<T extends StatefulWidget> on State<T> {
  /// The chat last used here; null without one.
  Future<Conversation?> latestChat(ApiClient api);

  /// The same, started when there is none.
  Future<Conversation> firstChat(ApiClient api, String locale);

  /// Another chat.
  Future<Conversation> anotherChat(ApiClient api, String locale);

  /// Shows a PRD the server sent back.
  void showPrd(Prd fresh) {}

  Conversation? conversation;
  List<ChatMessage> messages = [];

  /// A reply is under way: leaving its chat would cut it off.
  bool coachBusy = false;
  bool _switching = false;
  bool _answering = false;

  ApiClient get _api => context.read<Session>().api;
  // The coach speaks the language the app is running in.
  String get _locale => context.read<Appearance>().locale;

  bool _isOpen(String? id) => mounted && conversation?.id == id;

  void _show(Conversation? chat, List<ChatMessage> transcript) => setState(() {
    conversation = chat;
    messages = transcript;
    coachBusy = false; // the panel that said so is gone
  });

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  void setCoachBusy(bool busy) {
    if (mounted && busy != coachBusy) setState(() => coachBusy = busy);
  }

  void addMessage(ChatMessage m) => setState(() => messages = [...messages, m]);

  void dropMessage(ChatMessage m) => setState(
    () => messages = [
      for (final x in messages)
        if (!identical(x, m)) x,
    ],
  );

  Future<void> startCoach() => _switch(() => firstChat(_api, _locale));

  /// True once the new chat is on screen.
  Future<bool> newChat() => _switch(() => anotherChat(_api, _locale));

  /// True once [chat] is on screen.
  Future<bool> openChat(Conversation chat) => _switch(() async => chat);

  Future<bool> _switch(Future<Conversation> Function() next) async {
    if (coachBusy || _switching) return false;
    _switching = true;
    final left = conversation?.id;
    try {
      final chat = await next();
      if (!mounted) return false;
      final transcript = await _api.listMessages(chat.id);
      // A message sent meanwhile keeps its chat open.
      if (!_isOpen(left) || coachBusy) return false;
      _show(chat, transcript);
      return true;
    } catch (e) {
      if (mounted) _say(localizedError(e, context.read<Appearance>().t));
      return false;
    } finally {
      _switching = false;
    }
  }

  /// Throws when it fails: the dialog that asks for the name says why.
  Future<void> renameChat(String id, String title) async {
    final named = await _api.renameConversation(id, title);
    if (_isOpen(id)) setState(() => conversation = named);
  }

  Future<void> deleteChat(String id) async {
    if (coachBusy && _isOpen(id)) return;
    await guardWrite(context, () async {
      try {
        await _api.deleteConversation(id);
      } on ApiException catch (e) {
        if (e.status != 404) rethrow; // already deleted elsewhere
      }
      if (_isOpen(id)) await _leaveDeleted(id);
    });
  }

  /// Opens the most recent chat in place of the deleted one. With none left,
  /// or none readable, the start view: starting there resumes what there is.
  Future<void> _leaveDeleted(String id) async {
    Conversation? next;
    var transcript = <ChatMessage>[];
    try {
      final api = _api;
      final found = await latestChat(api);
      if (found != null) transcript = await api.listMessages(found.id);
      next = found;
    } catch (_) {}
    if (_isOpen(id)) _show(next, transcript);
  }

  // The stored conversation carries what the confirm card must be honest
  // about (a skipped critic review) and the stored messages are the
  // transcript; fetch both when a turn ends. A failed refresh keeps what the
  // page has: the next turn asks again.
  Future<void> refreshConversation() async {
    final id = conversation?.id;
    if (id == null) return;
    final api = _api;
    final before = messages;
    try {
      final fresh = await api.getConversation(id);
      final transcript = await api.listMessages(id);
      if (!_isOpen(id)) return;
      setState(() {
        conversation = fresh;
        // Not over a message sent meanwhile: its own turn re-reads them.
        if (identical(messages, before)) messages = transcript;
      });
    } on ApiException catch (e) {
      if (e.status != 404 || !_isOpen(id)) return;
      await _leaveDeleted(id);
      if (mounted) _say(context.read<Appearance>().t('coach.chatGone'));
    } catch (_) {}
  }

  /// Puts back the text one coach write replaced. Throws when it cannot: the
  /// transcript says so, clear of the reply box.
  Future<void> undoWrite(String writeId) async {
    final id = conversation?.id;
    if (id == null) return;
    try {
      showPrd(await _api.undoPrdWrite(id, writeId));
    } finally {
      if (_isOpen(id)) await refreshConversation();
    }
  }

  /// The coach proposes a stage: the confirmed one moves only on confirm, so a
  /// refresh cannot revert it. It can land after the person left the page.
  void proposeStage(String stage) {
    if (!mounted) return;
    setState(() => conversation = conversation?.copyWith(pendingStage: stage));
  }

  // The server writes the stage only on confirm (POST /conversations/{id}
  // /stage); its answer is the conversation with the proposal cleared.
  Future<void> confirmStage() =>
      _answerStage((api, id, stage) => api.confirmConversationStage(id, stage));

  // Declining is a write too (rv4-CLOSE-03): the server clears the proposal and
  // what was parked with it, so a reload cannot bring the card back. A decline
  // it did not record leaves the card up.
  Future<void> declineStage() =>
      _answerStage((api, id, stage) => api.declineConversationStage(id, stage));

  Future<void> _answerStage(
    Future<Conversation> Function(ApiClient api, String id, String stage)
    answer,
  ) async {
    final id = conversation?.id;
    final pending = conversation?.pendingStage;
    if (id == null || pending == null || _answering) return;
    _answering = true; // a second tap would meet the 409 the first one made
    try {
      await guardWrite(context, () async {
        final settled = await answer(_api, id, pending);
        if (_isOpen(id)) setState(() => conversation = settled);
      });
    } finally {
      _answering = false;
    }
  }
}
