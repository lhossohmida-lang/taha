import 'package:flutter/material.dart';

/// تنبيه: حجوزات أو سلال سُجّلت قبل أن يصير الحجز يُخرج البضاعة من المخزون،
/// مع زر يُخرجها الآن.
class OldStockBanner extends StatefulWidget {
  const OldStockBanner({super.key, required this.count, required this.onTake});

  final int count;
  final Future<void> Function() onTake;

  @override
  State<OldStockBanner> createState() => _OldStockBannerState();
}

class _OldStockBannerState extends State<OldStockBanner> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onTake();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4D6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'سُجّلت ${widget.count} قبل التحديث وما زالت بضاعتها محسوبة في '
              'المخزون',
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: _busy ? null : _run,
            child: Text(_busy ? 'لحظة...' : 'إخراجها'),
          ),
        ],
      ),
    );
  }
}
