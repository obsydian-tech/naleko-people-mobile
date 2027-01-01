import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phone_parts/phone_parts.dart';

import 'words.dart';

/// A full screen on the way to sending a document: what scrolls, and the
/// buttons at the bottom.
class FlowPage extends StatefulWidget {
  const FlowPage({
    super.key,
    this.title,
    this.onBack,
    this.centred = false,
    required this.children,
    this.footer = const [],
    this.top,
  });

  /// A line of bars under the title (a run of documents, NH-541).
  final Widget? top;

  /// The small title at the top, between Back and the edge.
  final String? title;

  /// What scrolls sits in the middle of the room, when it fits.
  final bool centred;

  /// Null: no way back from here, and the mark stands in its place.
  final VoidCallback? onBack;
  final List<Widget> children;
  final List<Widget> footer;

  @override
  State<FlowPage> createState() => _FlowPageState();
}

class _FlowPageState extends State<FlowPage> {
  /// The whole scrolling column, and the part of it that is the picture. The
  /// rest, the words and ticks, is what the picture must leave room for. The
  /// most seen is kept, so the picture does not swell back when a line goes.
  double _total = 0;
  double _picture = 0;
  double _words = 0;

  void _measured({double? total, double? picture}) {
    if (total != null) _total = total;
    if (picture != null) _picture = picture;
    final words = _total - _picture;
    if (_total > 0 && _picture > 0 && words > _words + 0.05) {
      setState(() => _words = words);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.title;
    final onBack = widget.onBack;
    final centred = widget.centred;
    final children = widget.children;
    final footer = widget.footer;
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
              child: Row(
                children: [
                  if (onBack == null)
                    const SizedBox.square(
                      dimension: 44,
                      child: Center(child: BrandMark(size: 0.42)),
                    )
                  else
                    RoundButton(
                      key: const Key('back'),
                      icon: AppIcons.chevronLeft,
                      label: onboardingWords.back,
                      onTap: onBack,
                    ),
                  Expanded(
                    child: Text(
                      title ?? '',
                      textAlign: TextAlign.center,
                      style: AppText.label(context),
                    ),
                  ),
                  const SizedBox.square(dimension: 44),
                ],
              ),
            ),
            if (widget.top != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                child: widget.top,
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, room) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: centred ? room.maxHeight - 24 : 0,
                    ),
                    child: Align(
                      alignment: centred
                          ? Alignment.center
                          : Alignment.topCenter,
                      child: _FlowRoom(
                        // What is left for an upright page once the words
                        // are in: as large as fits (NH-541 F-1).
                        pictureMax: (room.maxHeight - 24 - _words).clamp(
                          100.0,
                          double.infinity,
                        ),
                        report: (h) => _measured(picture: h),
                        child: _Measure(
                          onSize: (h) => _measured(total: h),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 14,
                            children: children,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (footer.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: footer,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FlowRoom extends InheritedWidget {
  const _FlowRoom({
    required this.pictureMax,
    required this.report,
    required super.child,
  });

  final double pictureMax;
  final void Function(double height) report;

  @override
  bool updateShouldNotify(_FlowRoom old) => old.pictureMax != pictureMax;
}

/// An upright page's picture on a flow screen: never taller than the room the
/// words, ticks and buttons leave, so none of them is pushed off the screen.
class FlowPicture extends StatelessWidget {
  const FlowPicture({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final room = context.dependOnInheritedWidgetOfExactType<_FlowRoom>();
    if (room == null) return child;
    return _Measure(
      onSize: room.report,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: room.pictureMax),
        child: Center(heightFactor: 1, child: child),
      ),
    );
  }
}

/// Tells what height its child took, after layout.
class _Measure extends SingleChildRenderObjectWidget {
  const _Measure({required this.onSize, required super.child});

  final void Function(double height) onSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasure(onSize);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasure render) =>
      render.onSize = onSize;
}

class _RenderMeasure extends RenderProxyBox {
  _RenderMeasure(this.onSize);

  void Function(double height) onSize;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (h == _last) return;
    _last = h;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (attached) onSize(h);
    });
  }
}
