import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:what_did_you_press/features/manual/book_opening.dart';
import 'package:what_did_you_press/core/app_theme.dart';
import 'package:what_did_you_press/core/game_models.dart';
import 'package:what_did_you_press/features/game/bomb_loadout.dart';
import 'package:what_did_you_press/features/manual/manual_chapter.dart';

const _leather = AssetImage('assets/manual/covers/Leather004_1K-JPG_Color.jpg');
const _paper = AssetImage('assets/manual/paper/Paper001_1K-JPG_Color.jpg');

// Centre the smooth leather's luminance around the chosen dye.
DecorationImage _binding(Color dye) {
  List<double> channel(double value) => [
    1.2 * value,
    2.4 * value,
    0.4 * value,
    0,
    -382 * value,
  ];
  return DecorationImage(
    image: _leather,
    fit: BoxFit.cover,
    colorFilter: ColorFilter.matrix([
      ...channel(dye.r),
      ...channel(dye.g),
      ...channel(dye.b),
      0,
      0,
      0,
      1,
      0,
    ]),
  );
}

class ManualLibrary extends StatefulWidget {
  const ManualLibrary({
    super.key,
    required this.modules,
    required this.volume,
    required this.onOpen,
  });
  final List<BombModuleState> modules;
  final int? volume;
  final ValueChanged<int> onOpen;

  @override
  State<ManualLibrary> createState() => _ManualLibraryState();
}

class _ManualLibraryState extends State<ManualLibrary> {
  final _reader = GlobalKey<_ReaderState>();
  final _tiles = List.generate(
    ModuleType.values.length + 1,
    (_) => GlobalKey(),
  );
  int? _returning;
  int? _hiddenIndex;
  Rect? _origin;

  Rect _tileRect(int index) {
    final box = _tiles[index].currentContext!.findRenderObject()! as RenderBox;
    return box.localToGlobal(
          Offset.zero,
          ancestor: context.findRenderObject(),
        ) &
        box.size;
  }

  @override
  void didUpdateWidget(ManualLibrary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.volume != null && widget.volume == null) {
      _returning = oldWidget.volume;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reader.currentState?.close();
      });
    }
  }

  Rect _destination(int index) {
    setState(() => _hiddenIndex = index);
    final tile = _tiles[index].currentContext!;
    final rect = _tileRect(index);
    if (rect.top < 0 || rect.bottom > context.size!.height) {
      final position = Scrollable.of(tile).position;
      final before = position.pixels;
      position.ensureVisible(tile.findRenderObject()!, alignment: .5);
      return rect.translate(0, before - position.pixels);
    }
    return rect;
  }

  @override
  Widget build(BuildContext context) {
    final active = {for (final module in widget.modules) module.type: module};
    final books = <ModuleType?>[
      ...active.keys,
      null,
      ...ModuleType.values.where((type) => !active.containsKey(type)),
    ];
    final selected = widget.volume ?? _returning;
    final shelf = GridView.builder(
      scrollCacheExtent: const ScrollCacheExtent.pixels(4000),
      key: const PageStorageKey('manual-shelf'),
      padding: const EdgeInsets.all(18),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 220,
        mainAxisSpacing: 22,
        crossAxisSpacing: 18,
        childAspectRatio: 0.77,
      ),
      itemCount: books.length,
      itemBuilder: (_, index) {
        final type = books[index];
        return Opacity(
          key: _tiles[index],
          opacity: _hiddenIndex == index ? 0 : 1,
          child: _Cover(
            type: type,
            module: active[type],
            onTap: () {
              _origin = _tileRect(index);
              widget.onOpen(type?.index ?? ModuleType.values.length);
            },
          ),
        );
      },
    );
    final type = selected == null || selected == ModuleType.values.length
        ? null
        : ModuleType.values[selected];
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: selected != null && _returning == null,
          child: IgnorePointer(ignoring: selected != null, child: shelf),
        ),
        if (selected != null)
          _Reader(
            key: _reader,
            initial: books.indexOf(type),
            books: books,
            active: active,
            origin: _origin,
            destination: _destination,
            onClosed: () => setState(() {
              _returning = null;
              _hiddenIndex = null;
            }),
          ),
      ],
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.type, required this.module, required this.onTap});
  final ModuleType? type;
  final BombModuleState? module;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = type?.color ?? AppColors.success;
    final label = type?.label ?? 'HACKERS';
    final entry = module;
    final status = entry == null
        ? 'REFERÊNCIA'
        : entry.solved
        ? 'RESOLVIDO'
        : entry.failureCount == 0
        ? 'PENDENTE'
        : entry.failureCount == 1
        ? '1 FALHA'
        : '${entry.failureCount} FALHAS';
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.only(bottom: 5, right: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            image: const DecorationImage(image: _paper, fit: BoxFit.cover),
            boxShadow: [
              BoxShadow(color: color.withValues(alpha: 0.22), blurRadius: 12),
              const BoxShadow(
                color: Colors.black87,
                offset: Offset(2, 5),
                blurRadius: 5,
              ),
            ],
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              image: _binding(const Color(0xff372a24)),
              border: Border(
                right: BorderSide(color: color.withValues(alpha: 0.8)),
                bottom: BorderSide(color: color.withValues(alpha: 0.8)),
              ),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Row(
              children: [
                Container(
                  width: 17,
                  decoration: BoxDecoration(
                    image: _binding(color),
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(4),
                    ),
                  ),
                  foregroundDecoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.black54,
                        Colors.white24,
                        Colors.transparent,
                        Colors.black54,
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.all(7),
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      border: Border.all(color: color.withValues(alpha: 0.42)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Text(
                          type == null
                              ? 'ANEXO'
                              : 'VOL. ${(type!.index + 1).toString().padLeft(2, "0")}',
                          style: TextStyle(
                            color: color,
                            letterSpacing: 2,
                            fontSize: 11,
                          ),
                        ),
                        Flexible(
                          child: FittedBox(
                            child: Icon(
                              type?.icon ?? Icons.terminal,
                              color: color,
                              size: 42,
                            ),
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label.replaceFirst(' DE ', ' DE\n'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xffffebc5),
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            status,
                            style: TextStyle(
                              fontSize: 11,
                              letterSpacing: 1,
                              color: entry?.solved == true
                                  ? AppColors.success
                                  : (entry?.failureCount ?? 0) > 0
                                  ? AppColors.danger
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Reader extends StatefulWidget {
  const _Reader({
    super.key,
    required this.destination,
    required this.onClosed,
    required this.initial,
    required this.books,
    required this.origin,
    required this.active,
  });
  final Rect Function(int) destination;
  final VoidCallback onClosed;
  final Rect? origin;
  final Map<ModuleType, BombModuleState> active;
  final List<ModuleType?> books;
  final int initial;
  @override
  State<_Reader> createState() => _ReaderState();
}

class _ReaderState extends State<_Reader> with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1550),
  );
  late int _current = widget.initial;
  int? _next;
  double _drag = 0;
  bool _started = false;
  bool _closing = false;
  Rect? _destination;

  void close() {
    if (_closing) return;
    _closing = true;
    if (_next == null) _returnToShelf();
  }

  void _returnToShelf() {
    if (MediaQuery.disableAnimationsOf(context)) {
      widget.onClosed();
      return;
    }
    _destination = widget.destination(_current);
    _animation.reverseDuration = const Duration(milliseconds: 760);
    _animation.reverse().then((_) {
      if (mounted) widget.onClosed();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.value = 1;
    } else if (!_started) {
      _animation.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  void _onSwipe(DragEndDetails details) {
    if (_closing || _animation.isAnimating || _next != null) return;
    final velocity = details.primaryVelocity ?? 0;
    final flick = velocity.abs() >= 500;
    if (!flick && _drag.abs() < 48) return;
    final direction = (flick ? velocity : _drag) < 0 ? 1 : -1;
    final target = _current + direction;
    if (target < 0 || target >= widget.books.length) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() => _current = target);
      return;
    }
    _next = target;
    _animation.duration = const Duration(milliseconds: 1100);
    _animation.forward(from: 0).whenCompleteOrCancel(() {
      if (!mounted || !_animation.isCompleted) return;
      setState(() {
        _current = target;
        _next = null;
      });
      if (_closing) _returnToShelf();
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _animation,
    builder: (context, _) {
      final next = _next;
      final t = _animation.value;
      return IgnorePointer(
        ignoring: _animation.isAnimating,
        child: GestureDetector(
          key: const ValueKey('manual-reader'),
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => _drag = 0,
          onHorizontalDragUpdate: (details) => _drag += details.delta.dx,
          onHorizontalDragEnd: _onSwipe,
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (next == null)
                  _book(_current, t, 0, origin: _destination ?? widget.origin)
                else
                  ..._transition(next, t),
              ],
            ),
          ),
        ),
      );
    },
  );

  // Overlap the end of closing and the start of opening with the slide.
  List<Widget> _transition(int next, double t) {
    final direction = next - _current;
    final close = const Interval(0, 350 / 1100).transform(t);
    final slide = const Interval(
      250 / 1100,
      550 / 1100,
      curve: Curves.easeInOut,
    ).transform(t);
    final open = const Interval(500 / 1100, 1).transform(t);
    return [
      if (slide < 1) _book(_current, 1 - .74 * close, -direction * slide),
      if (slide > 0) _book(next, .26 + .74 * open, direction * (1 - slide)),
    ];
  }

  Widget _book(int index, double progress, double offset, {Rect? origin}) {
    final type = widget.books[index];
    return FractionalTranslation(
      key: ValueKey(index),
      translation: Offset(offset, 0),
      child: ClipRect(
        child: BookOpening(
          progress: progress,
          returning: _destination != null,
          origin: origin,
          paper: _paper,
          cover: _Cover(type: type, module: widget.active[type], onTap: () {}),
          child: _chapter(index, type),
        ),
      ),
    );
  }

  Widget _chapter(int index, ModuleType? type) => Stack(
    fit: StackFit.expand,
    children: [
      Positioned(
        left: 0,
        top: spreadInsets.top,
        bottom: spreadInsets.bottom,
        width: spreadInsets.left,
        child: const TurnedPages(paper: _paper),
      ),
      Padding(
        padding: spreadInsets,
        child: BookPage(
          paper: _paper,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Row(
                  children: [
                    Icon(
                      type?.icon ?? Icons.terminal,
                      color: const Color(0xff503422),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        type?.label ?? 'HACKERS',
                        style: TextStyle(
                          color: type?.color ?? AppColors.success,
                          fontWeight: FontWeight.bold,
                          shadows: const [
                            Shadow(
                              color: Colors.black54,
                              blurRadius: 2,
                              offset: Offset(0, 1),
                            ),
                          ],
                          fontSize: 19,
                        ),
                      ),
                    ),
                    Text(
                      '${index + 1} / ${widget.books.length}',
                      style: const TextStyle(color: Color(0xff674832)),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  key: PageStorageKey('chapter-${type?.name ?? 'hackers'}'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  child: ManualChapter(type: type),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
