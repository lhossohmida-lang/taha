import 'package:flutter/material.dart';

/// خانة بحث موحّدة لأقسام القوائم (الكريديات، الفارسمون، السلال المعلّقة).
///
/// مفصولة في ملف واحد حتى يبقى شكل البحث وسلوكه نفسه في كل الأقسام.
class SectionSearchField extends StatefulWidget {
  final String hint;
  final ValueChanged<String> onChanged;

  /// عدد النتائج الظاهرة — يُعرض بجانب الخانة إن مُرّر.
  final int? resultCount;

  final bool autofocus;

  const SectionSearchField({
    super.key,
    required this.onChanged,
    this.hint = 'ابحث بالاسم أو الهاتف...',
    this.resultCount,
    this.autofocus = false,
  });

  @override
  State<SectionSearchField> createState() => _SectionSearchFieldState();
}

class _SectionSearchFieldState extends State<SectionSearchField> {
  final _controller = TextEditingController();
  String _value = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _set(String v) {
    setState(() => _value = v);
    widget.onChanged(v);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              autofocus: widget.autofocus,
              textInputAction: TextInputAction.search,
              style: const TextStyle(color: Color(0xFF4A3546)),
              decoration: InputDecoration(
                isDense: true,
                hintText: widget.hint,
                hintStyle: const TextStyle(color: Colors.grey),
                prefixIcon: const Icon(Icons.search, color: Colors.grey),
                suffixIcon: _value.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear, color: Colors.grey),
                        tooltip: 'مسح البحث',
                        onPressed: () {
                          _controller.clear();
                          _set('');
                        },
                      ),
                filled: true,
                fillColor: Colors.white.withOpacity(0.85),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
              onChanged: _set,
            ),
          ),
          if (widget.resultCount != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFFA2829F).withOpacity(0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${widget.resultCount}',
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFA2829F),
                    fontSize: 13),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
