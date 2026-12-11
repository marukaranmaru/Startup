import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Raw Ingredient Text, shown on the page (Dec 2026; it used to open in a pop-up).
/// Open by default; tap the header to collapse or expand it. The text is exactly as
/// the phone read it (or as the product data has it), selectable, with a Copy button.
/// [maxHeight] limits the text area (it scrolls inside), e.g. inside a dialog.
class RawIngredientTextCard extends StatefulWidget {
  final String text;
  final String title;
  final String subtitle;
  final double? maxHeight;
  const RawIngredientTextCard({
    super.key,
    required this.text,
    this.title = 'Raw Ingredient Text',
    this.subtitle = 'Exactly as the phone read it',
    this.maxHeight,
  });

  @override
  State<RawIngredientTextCard> createState() => _RawIngredientTextCardState();
}

class _RawIngredientTextCardState extends State<RawIngredientTextCard> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final text = widget.text.trim();
    final primary = Theme.of(context).colorScheme.primary;
    final body = SelectableText(
      text.isEmpty ? 'No text was read.' : text,
      style: TextStyle(
        fontSize: 13.5,
        height: 1.45,
        color: text.isEmpty ? context.muted : context.strong,
        fontFamily: 'monospace',
        fontFamilyFallback: const ['Roboto Mono', 'Courier'],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(
        color: context.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Header: tap to collapse / expand.
        InkWell(
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            child: Row(children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: context.greenTint, borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.subject_rounded, color: primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  Text(widget.subtitle, style: TextStyle(color: context.muted, fontSize: 12.5)),
                ]),
              ),
              if (_open && text.isNotEmpty)
                IconButton(
                  tooltip: 'Copy',
                  icon: Icon(Icons.copy_rounded, size: 20, color: context.muted),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: text));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(content: Text('${widget.title} copied.')));
                  },
                ),
              AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: Icon(Icons.expand_more_rounded, color: context.muted),
              ),
            ]),
          ),
        ),
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 200),
          crossFadeState: _open ? CrossFadeState.showFirst : CrossFadeState.showSecond,
          firstChild: Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: context.placeholder,
              borderRadius: BorderRadius.circular(12),
              border: Border(left: BorderSide(color: primary.withValues(alpha: 0.6), width: 3)),
            ),
            child: widget.maxHeight == null
                ? body
                : ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: widget.maxHeight!),
                    child: SingleChildScrollView(child: body),
                  ),
          ),
          secondChild: const SizedBox(width: double.infinity),
        ),
      ]),
    );
  }
}
