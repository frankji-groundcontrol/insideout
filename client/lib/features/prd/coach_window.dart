import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../chrome/page_body.dart';
import '../../chrome/product_dock.dart';
import '../../session/appearance.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../theme/cobalt_theme.dart';
import '../project/roadmap_window_handles.dart';
import '../project/roadmap_window_layer.dart';
import 'coach_bubble.dart';
import 'coach_column.dart';
import 'coach_header.dart';

/// The coach as a bubble over the page. A tap opens its window; the title bar
/// drags it, the right and bottom edges resize it, and closing it leaves the
/// bubble. A phone gets the window full screen, without the dragging. The list
/// of chats takes the coach's place under the title bar while it is open.
class CoachWindow extends StatefulWidget {
  const CoachWindow({
    super.key,
    required this.replies,
    required this.child,
    this.chatTitle,
    this.chats,
    this.onNewChat,
    this.busy = false,
    this.title = 'coach.title',
    this.nudge = false,
    this.startOpen = false,
    this.asked = 0,
  });

  /// How many replies and review points there are: a new one while closed
  /// marks the bubble.
  final int replies;

  /// The coach. Built at the first opening and kept from then on, so a reply
  /// under way goes on behind a closed window.
  final Widget child;

  /// The open chat's title, empty before its first message; null without one.
  final String? chatTitle;

  /// The list of chats, handed the way back; null before there is a chat.
  final Widget Function(VoidCallback back)? chats;

  /// Starts a chat, true once it is on screen; null where none can be started.
  final Future<bool> Function()? onNewChat;

  /// A reply is under way, so the open chat stays.
  final bool busy;

  /// The l10n key of its name while no chat has one.
  final String title;

  /// Something waits here for the person: marks the closed bubble.
  final bool nudge;
  final bool startOpen;

  /// How often the page asked for it: one more opens the window.
  final int asked;

  static const minSize = Size(320, 360);
  static const width = 440.0;
  static const _size = Size(width, 640);

  @override
  State<CoachWindow> createState() => _CoachWindowState();
}

class _CoachWindowState extends State<CoachWindow> {
  /// Where it was left, for the next PRD opened in this visit.
  static Rect? _left;

  Rect? _rect = _left;
  bool _open = false;
  bool _opened = false;
  bool _listing = false;
  // Tab goes on to the page after the last control: this is no dialog.
  final _focus = FocusScopeNode(
    traversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
  );
  final _bubbleFocus = FocusNode(canRequestFocus: false, skipTraversal: true);
  int _seen = 0;
  Size _view = Size.zero;

  @override
  void initState() {
    super.initState();
    _seen = widget.replies;
    HardwareKeyboard.instance.addHandler(_key);
    if (widget.startOpen) _open = _opened = true;
  }

  @override
  void didUpdateWidget(CoachWindow old) {
    super.didUpdateWidget(old);
    if (_open || !_opened) _seen = widget.replies;
    if (widget.chats == null) _listing = false;
    if (widget.asked != old.asked) _toggle(true);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    _focus.dispose();
    _bubbleFocus.dispose();
    super.dispose();
  }

  /// Escape leaves the list, then closes the window, while the page is the top
  /// route: an open menu or dialog takes it first, and so does an input method
  /// with a word under way.
  bool _key(KeyEvent e) {
    if (!_open ||
        e is! KeyDownEvent ||
        e.logicalKey != LogicalKeyboardKey.escape ||
        e.timeStamp == RoadmapWindowLayer.lastClosed || // it closed that one
        !(ModalRoute.of(context)?.isCurrent ?? true) ||
        _composing) {
      return false;
    }
    _listing ? _list(false) : _toggle(false);
    return true;
  }

  static bool get _composing {
    final field = FocusManager.instance.primaryFocus?.context
        ?.findAncestorStateOfType<EditableTextState>();
    final range = field?.textEditingValue.composing;
    return range != null && range.isValid && !range.isCollapsed;
  }

  void _toggle(bool open) {
    setState(() {
      _open = open;
      _opened = true;
      _listing = false;
      _seen = widget.replies;
    });
    _moveFocus();
  }

  void _list(bool listing) {
    setState(() => _listing = listing);
    _moveFocus();
  }

  /// To what is on screen now; it takes focus only once it is built.
  void _moveFocus() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    _open
        ? _focus.requestFocus()
        : _bubbleFocus.traversalDescendants.firstOrNull?.requestFocus();
  });

  Future<void> _newChat() async {
    if (await widget.onNewChat!() && mounted) _list(false);
  }

  /// Changes the rectangle as it is now: several drag events may come between
  /// two frames, and one on screen is then out of date.
  void _change(Rect Function(Rect r) next) =>
      setState(() => _rect = _left = next(_fit(_rect ?? _start(_view), _view)));

  static Rect _start(Size view) =>
      Offset(
        view.width - CoachWindow._size.width - Cobalt.space6,
        view.height - CoachWindow._size.height,
      ) &
      CoachWindow._size;

  /// [r] within [view]: no larger, and all of it showing.
  static Rect _fit(Rect r, Size view) {
    final w = math.min(r.width, view.width);
    final h = math.min(r.height, view.height);
    return Rect.fromLTWH(
      r.left.clamp(0, view.width - w),
      r.top.clamp(0, view.height - h),
      w,
      h,
    );
  }

  static Rect _grow(Rect r, Offset by, Size view) {
    double side(double v, double min, double room) =>
        v.clamp(math.min(min, room), room);
    return Rect.fromLTWH(
      r.left,
      r.top,
      side(r.width + by.dx, CoachWindow.minSize.width, view.width - r.left),
      side(r.height + by.dy, CoachWindow.minSize.height, view.height - r.top),
    );
  }

  @override
  Widget build(BuildContext context) => FloatsOverPage(
    child: Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + AppScaffold.utilityHeight,
      ),
      child: LayoutBuilder(builder: _layout),
    ),
  );

  Widget _layout(BuildContext context, BoxConstraints box) {
    final phone = box.maxWidth < Cobalt.bpNarrow;
    final view = _view = Size(
      box.maxWidth,
      // The dock stays reachable; a keyboard takes its place.
      math.max(
        0,
        box.maxHeight -
            (MediaQuery.viewInsetsOf(context).bottom > 0
                ? 0
                : ProductDock.height + Cobalt.space4),
      ),
    );
    final rect = phone ? Offset.zero & view : _fit(_rect ?? _start(view), view);
    return Stack(
      children: [
        if (!_open)
          Positioned(
            top: phone ? Cobalt.space2 : null,
            right: phone ? Cobalt.space4 : Cobalt.space6,
            bottom: phone ? null : ProductDock.clearance,
            child: Focus(
              focusNode: _bubbleFocus,
              child: CoachBubble(
                unread: widget.replies > _seen,
                nudge: widget.nudge,
                busy: widget.busy,
                onTap: () => _toggle(true),
              ),
            ),
          ),
        if (_opened)
          // Keyed: the bubble comes and goes beside it, and must not take its state.
          Positioned.fromRect(
            key: const Key('coach-window'),
            rect: rect,
            child: Offstage(
              offstage: !_open,
              child: TickerMode(
                enabled: _open,
                child: ExcludeFocus(
                  excluding: !_open,
                  child: FocusScope(
                    node: _focus,
                    child: _window(context, movable: !phone),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _window(BuildContext context, {required bool movable}) {
    final palette = Cobalt.of(context);
    final body = Container(
      decoration: BoxDecoration(
        color: coachSlab(context),
        border: Border.all(
          color: palette.strokeStrong,
          width: Cobalt.borderContainer,
        ),
        boxShadow: cast(Theme.of(context).brightness),
      ),
      child: Column(
        children: [
          _header(context, movable: movable),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Kept behind the list, so a reply under way goes on.
                Offstage(
                  offstage: _listing,
                  child: ExcludeFocus(excluding: _listing, child: widget.child),
                ),
                if (_listing) widget.chats!(() => _list(false)),
              ],
            ),
          ),
        ],
      ),
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: context.watch<Appearance>().t(widget.title),
      child: Stack(
        children: [
          Positioned.fill(child: body),
          if (movable)
            ...roadmapWindowHandles(
              (by) => _change((r) => _grow(r, by, _view)),
            ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, {required bool movable}) {
    final t = context.watch<Appearance>().t;
    final chat = widget.chatTitle;
    return CoachHeader(
      title: _listing
          ? t('coach.chats')
          : chat == null
          ? t(widget.title)
          : chat.isEmpty
          ? t('coach.newChat')
          : chat,
      actions: [
        if (widget.chats != null)
          BlockIconButton(
            icon: _listing ? Icons.arrow_back : Icons.history,
            tooltip: t(_listing ? 'coach.backToChat' : 'coach.chats'),
            onPressed: () => _list(!_listing),
          ),
        if (widget.onNewChat != null)
          BlockIconButton(
            icon: Icons.add,
            tooltip: t('coach.newChat'),
            onPressed: widget.busy ? null : _newChat,
          ),
      ],
      onClose: () => _toggle(false),
      onDrag: movable
          ? (d) => _change((r) => _fit(r.shift(d.delta), _view))
          : null,
    );
  }
}
