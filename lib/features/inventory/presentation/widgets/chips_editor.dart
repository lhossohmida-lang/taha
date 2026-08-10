import 'package:flutter/material.dart';

import '../../domain/product_options.dart';

/// حقل رقائق قابلة للإضافة والحذف (المقاسات، الألوان).
class ChipsEditor extends StatefulWidget {
  final String label;
  final String hint;
  final IconData icon;
  final List<String> initialValues;

  /// اقتراحات سريعة تُضاف بنقرة واحدة.
  final List<String> suggestions;

  final void Function(List<String> values) onChanged;

  /// يعرض دائرة لون بجانب كل اقتراح (يُستعمل في حقل الألوان).
  final bool showColorSwatches;

  const ChipsEditor({
    super.key,
    required this.label,
    required this.hint,
    required this.icon,
    required this.initialValues,
    required this.onChanged,
    this.suggestions = const [],
    this.showColorSwatches = false,
  });

  @override
  State<ChipsEditor> createState() => _ChipsEditorState();
}

class _ChipsEditorState extends State<ChipsEditor> {
  late List<String> _values;
  final _controller = TextEditingController();
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _values = [...widget.initialValues];
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _add(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return;
    if (_values.any((v) => v.toLowerCase() == value.toLowerCase())) {
      _controller.clear();
      return;
    }
    setState(() => _values.add(value));
    _controller.clear();
    widget.onChanged(_values);
  }

  void _remove(String value) {
    setState(() => _values.remove(value));
    widget.onChanged(_values);
  }

  Widget _suggestionChip(String label) {
    final swatch = widget.showColorSwatches ? ProductOptions.colorValue(label) : null;
    return ActionChip(
      avatar: swatch == null
          ? null
          : Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: Color(swatch),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.black26),
              ),
            ),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: () => _add(label),
      visualDensity: VisualDensity.compact,
      backgroundColor: Colors.grey.withOpacity(0.08),
      side: BorderSide(color: Colors.grey.withOpacity(0.25)),
    );
  }

  @override
  Widget build(BuildContext context) {
    var available = widget.suggestions
        .where((s) => !_values.any((v) => v.toLowerCase() == s.toLowerCase()))
        .toList();

    // في الألوان نقدّم الأشهر حتى لا يضطر البائع للبحث في قائمة طويلة.
    if (widget.showColorSwatches && !_expanded) {
      final top = ProductOptions.topColors.where(available.contains).toList();
      final rest = available.where((c) => !top.contains(c)).toList();
      available = [...top, ...rest];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        TextField(
          controller: _controller,
          textInputAction: TextInputAction.done,
          style: const TextStyle(color: Color(0xFF4A3546)),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: const TextStyle(color: Colors.grey),
            prefixIcon: Icon(widget.icon, color: Colors.grey),
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: const Icon(Icons.add_circle, color: Color(0xFFA2829F)),
              tooltip: 'إضافة',
              onPressed: () => _add(_controller.text),
            ),
          ),
          onSubmitted: _add,
        ),
        if (_values.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: _values
                .map((v) => Chip(
                      avatar: !widget.showColorSwatches ||
                              ProductOptions.colorValue(v) == null
                          ? null
                          : Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: Color(ProductOptions.colorValue(v)!),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.black26),
                              ),
                            ),
                      label: Text(v),
                      deleteIcon: const Icon(Icons.close, size: 16),
                      onDeleted: () => _remove(v),
                      backgroundColor: const Color(0xFFA2829F).withOpacity(0.10),
                      side: BorderSide(color: const Color(0xFFA2829F).withOpacity(0.3)),
                    ))
                .toList(),
          ),
        ],
        if (available.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Text('اقتراحات (${available.length})',
                  style: const TextStyle(fontSize: 11, color: Colors.grey)),
              const Spacer(),
              if (available.length > 12)
                TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  child: Text(_expanded ? 'إخفاء' : 'عرض الكل',
                      style: const TextStyle(fontSize: 11)),
                ),
            ],
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: _expanded ? 220 : 96),
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 6,
                runSpacing: 2,
                children: available.map(_suggestionChip).toList(),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
