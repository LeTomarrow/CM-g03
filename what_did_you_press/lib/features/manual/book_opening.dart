import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:what_did_you_press/core/app_theme.dart';

const spreadInsets = EdgeInsets.fromLTRB(28, 8, 12, 16);

Rect centeredCover(Size size) {
  final width = math.min(size.width * .78, size.height * .6);
  return Rect.fromCenter(
    center: size.center(Offset.zero),
    width: width,
    height: width / .77,
  );
}

/// Only the inner edge of the facing page fits beside the chapter on a phone.
class TurnedPages extends StatelessWidget {
  const TurnedPages({super.key, required this.paper});
  final ImageProvider paper;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      for (var i = 3; i >= 0; i--)
        Padding(
          padding: EdgeInsets.only(top: 6 - i * 2.0, bottom: 6 - i * 2.0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              image: DecorationImage(image: paper, fit: BoxFit.cover),
              border: Border.all(color: const Color(0xffaaa9a5)),
            ),
          ),
        ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.transparent, Color(0x16000000), Color(0x66000000)],
            stops: [0, .66, 1],
          ),
        ),
      ),
    ],
  );
}

/// The cover travels first. Each leaf then follows the same left-hand hinge.
class BookOpening extends StatelessWidget {
  const BookOpening({
    super.key,
    required this.origin,
    required this.progress,
    required this.returning,
    required this.paper,
    required this.cover,
    required this.child,
  });

  final Rect? origin;
  final double progress;
  final bool returning;
  final ImageProvider paper;
  final Widget cover;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = progress;
    final reader = child;
    if (t == 1) return reader;
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (_, constraints) {
          final size = constraints.biggest;
          final resting = centeredCover(size);
          final target = spreadInsets.deflateRect(Offset.zero & size);
          final book = t < .26
              ? Rect.lerp(
                  origin ?? resting,
                  resting,
                  const Interval(0, .26, curve: Curves.easeInOut).transform(t),
                )!
              : Rect.lerp(
                  resting,
                  target,
                  const Interval(
                    .31,
                    .62,
                    curve: Curves.easeInOut,
                  ).transform(t),
                )!;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (t >= .62)
                reader
              else
                ColoredBox(
                  color: AppColors.background.withValues(
                    alpha: returning
                        ? const Interval(
                            0,
                            .3,
                            curve: Curves.easeInOut,
                          ).transform(t)
                        : 1,
                  ),
                ),
              if (t >= .42 && t < .62)
                Positioned.fromRect(
                  rect: Rect.fromLTWH(
                    book.left - spreadInsets.left,
                    book.top,
                    spreadInsets.left,
                    book.height,
                  ),
                  child: TurnedPages(paper: paper),
                ),
              Positioned.fromRect(
                rect: book,
                child: Stack(
                  clipBehavior: Clip.none,
                  fit: StackFit.expand,
                  children: [
                    for (var i = 3; i >= 0; i--)
                      _turn(
                        t,
                        .42 + i * .12,
                        BookPage(paper: paper, number: i + 1),
                      ),
                    _turn(t, .31, cover),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _turn(double time, double start, Widget face) {
    final progress = Interval(
      start,
      start + .22,
      curve: Curves.easeInOut,
    ).transform(time);
    if (progress == 1) return const SizedBox.shrink();
    final angle = math.pi * progress;
    return Transform(
      alignment: Alignment.centerLeft,
      transform: Matrix4.identity()
        ..setEntry(3, 2, -.00055)
        ..rotateY(-angle),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.black.withValues(alpha: .32 * math.sin(angle)),
              Colors.transparent,
              Colors.white.withValues(alpha: .24 * math.sin(angle)),
            ],
          ),
        ),
        child: progress < .5 ? face : BookPage(paper: paper),
      ),
    );
  }
}

class BookPage extends StatelessWidget {
  const BookPage({super.key, required this.paper, this.number, this.child});
  final Widget? child;
  final ImageProvider paper;
  final int? number;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      image: DecorationImage(image: paper, fit: BoxFit.cover),
      border: Border.all(color: const Color(0xffaaa9a5)),
      boxShadow: const [
        BoxShadow(color: Colors.black45, blurRadius: 9, offset: Offset(4, 2)),
      ],
    ),
    child: Container(
      alignment: Alignment.bottomCenter,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0x66553a23)),
      ),
      child:
          child ??
          Text(
            number == null ? '' : '—  $number  —',
            style: const TextStyle(color: Color(0xff65482e)),
          ),
    ),
  );
}
