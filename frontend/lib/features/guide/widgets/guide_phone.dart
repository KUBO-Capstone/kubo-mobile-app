import 'package:flutter/material.dart';

/// A screen of the app inside an Android phone: a thin black bezel and a
/// punch-hole camera, as on the Kubo site. Everything scales with [width].
class GuidePhone extends StatelessWidget {
  const GuidePhone({super.key, required this.asset, required this.label, this.width = 262});

  final String asset;

  /// What the picture shows, for screen readers.
  final String label;
  final double width;

  static const _body = Color(0xFF14110F);

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: label,
      child: Container(
        width: width,
        padding: EdgeInsets.all(width * 0.018),
        decoration: BoxDecoration(
          color: _body,
          borderRadius: BorderRadius.circular(width * 0.145),
          boxShadow: const [
            BoxShadow(color: Color(0x6B221F1F), offset: Offset(0, 34), blurRadius: 60, spreadRadius: -24),
            BoxShadow(color: Color(0xFF4A4644), spreadRadius: 1.5),
          ],
        ),
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(width * 0.127),
              child: AspectRatio(
                aspectRatio: 390 / 844,
                child: ColoredBox(
                  color: Colors.white,
                  child: Image.asset(asset, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
                ),
              ),
            ),
            Positioned(
              top: width * 0.038,
              child: Container(
                width: width * 0.034,
                height: width * 0.034,
                decoration: const BoxDecoration(color: _body, shape: BoxShape.circle),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
