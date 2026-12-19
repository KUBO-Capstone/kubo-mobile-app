import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/kubo_page_app_bar.dart';
import '../services/legal_service.dart';

/// One legal document, as the server has it now.
class LegalDocumentPage extends StatefulWidget {
  const LegalDocumentPage({super.key, required this.doc, this.service});

  final LegalDoc doc;

  /// Tests pass a fake; otherwise one is made and closed with the page.
  final LegalService? service;

  static Future<void> open(BuildContext context, LegalDoc doc) {
    return Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LegalDocumentPage(doc: doc)));
  }

  @override
  State<LegalDocumentPage> createState() => _LegalDocumentPageState();
}

class _LegalDocumentPageState extends State<LegalDocumentPage> {
  late final LegalService _service = widget.service ?? LegalService();
  late Future<LegalDocument> _document = _service.fetch(widget.doc);

  String get _fallbackTitle => switch (widget.doc) {
        LegalDoc.terms => tr('Terms of Service'),
        LegalDoc.privacy => tr('Privacy Policy'),
        LegalDoc.accountDeletion => tr('Deleting your account'),
      };

  @override
  void dispose() {
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: KuboPageAppBar(title: _fallbackTitle),
      body: FutureBuilder<LegalDocument>(
        future: _document,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      snapshot.error.toString().replaceFirst('Exception: ', ''),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.gray),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => setState(() {
                        _document = _service.fetch(widget.doc);
                      }),
                      child: Text(tr('Try again')),
                    ),
                  ],
                ),
              ),
            );
          }
          final document = snapshot.data;
          if (document == null) return const Center(child: CircularProgressIndicator());
          return SelectionArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [for (final block in document.blocks) LegalBlockView(block: block)],
            ),
          );
        },
      ),
    );
  }
}

/// Draws one block of a legal document.
class LegalBlockView extends StatelessWidget {
  const LegalBlockView({super.key, required this.block});

  final LegalBlock block;

  TextSpan _spans(TextStyle style) => TextSpan(
        style: style,
        children: [
          for (final part in block.content)
            TextSpan(text: part.text, style: part.bold ? const TextStyle(fontWeight: FontWeight.w700) : null),
        ],
      );

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(color: AppColors.black, fontSize: 14, height: 1.5);
    switch (block.type) {
      case 'h1':
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text.rich(_spans(const TextStyle(color: AppColors.green, fontSize: 24, fontWeight: FontWeight.w800))),
        );
      case 'h2':
        return Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 6),
          child: Text.rich(_spans(const TextStyle(color: AppColors.black, fontSize: 17, fontWeight: FontWeight.w800))),
        );
      case 'li':
      case 'ol':
        return Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 22, child: Text(block.type == 'ol' ? '${block.number}.' : '•', style: body)),
              Expanded(child: Text.rich(_spans(body))),
            ],
          ),
        );
      default:
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text.rich(_spans(body)),
        );
    }
  }
}
