import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';

/// The listing's "About This Listing" text. A long one first shows
/// [collapsedLines] lines, the last fading out, with "Read more" under it;
/// a tap shows it all, with "Show less" to fold it back. Text that fits in
/// [collapsedLines] lines is shown whole, with no button.
class ExpandableDescription extends StatefulWidget {
  const ExpandableDescription({super.key, required this.text, this.collapsedLines = 4});

  final String text;

  /// Lines shown before "Read more": three to read and a fourth that fades.
  final int collapsedLines;

  static const TextStyle style = TextStyle(color: AppColors.gray, fontSize: 15, height: 1.6);

  @override
  State<ExpandableDescription> createState() => _ExpandableDescriptionState();
}

class _ExpandableDescriptionState extends State<ExpandableDescription> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Measured with the phone's text size, so "too long" means too long
        // on this screen.
        // Text merges its style into the DefaultTextStyle (font family and
        // the like); measure with the same.
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: DefaultTextStyle.of(context).style.merge(ExpandableDescription.style)),
          maxLines: widget.collapsedLines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: constraints.maxWidth);
        final tooLong = painter.didExceedMaxLines;
        painter.dispose();
        if (!tooLong) return Text(widget.text, style: ExpandableDescription.style);

        final collapsed = Text(
          widget.text,
          style: ExpandableDescription.style,
          maxLines: widget.collapsedLines,
          overflow: TextOverflow.clip,
        );
        // The last of the lines fades to nothing, a hint there is more.
        final fadeFrom = (widget.collapsedLines - 1) / widget.collapsedLines;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: _expanded
                  ? Text(widget.text, style: ExpandableDescription.style)
                  : ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (bounds) => LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: const [Colors.black, Colors.transparent],
                        stops: [fadeFrom, 1],
                      ).createShader(bounds),
                      child: collapsed,
                    ),
            ),
            Semantics(
              button: true,
              expanded: _expanded,
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => setState(() => _expanded = !_expanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _expanded ? tr('Show less') : tr('Read more'),
                        style: const TextStyle(color: AppColors.green, fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                      Icon(
                        _expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                        color: AppColors.green,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
