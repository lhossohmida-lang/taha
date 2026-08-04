import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/config/app_config.dart';
import '../../../../core/services/image_upload_service.dart';
import '../../utils/product_images.dart';

/// صورة داخل المحرّر: إمّا مرفوعة (لها رابط) أو قيد الرفع (بايتات محلّية).
class _ImageSlot {
  String? url;
  String? publicId;
  String? deleteToken;

  /// معاينة محلّية أثناء الرفع.
  Uint8List? localBytes;

  double progress;
  String? error;

  /// صورة قديمة محفوظة كـ base64 (لم تُرحَّل بعد) — تُعرض ولا تُرفع.
  final bool isLegacy;

  _ImageSlot({
    this.url,
    this.publicId,
    this.deleteToken,
    this.localBytes,
    this.progress = 1.0,
    this.error,
    this.isLegacy = false,
  });

  bool get isUploading => localBytes != null && error == null && progress < 1.0;
  bool get isReady => url != null && url!.isNotEmpty;
}

/// محرّر صور المنتج: اختيار متعدّد، معاينة، حذف، إعادة ترتيب، تعيين غلاف.
class ProductImagesEditor extends StatefulWidget {
  final List<String> initialImages;
  final List<String> initialPublicIds;

  /// معرّف المنتج — يُستعمل كمجلّد على خدمة الصور.
  final String productId;

  /// يُستدعى عند أي تغيير: الروابط بالترتيب (الأولى = الغلاف) ومعرّفاتها.
  final void Function(List<String> urls, List<String> publicIds) onChanged;

  const ProductImagesEditor({
    super.key,
    required this.initialImages,
    required this.initialPublicIds,
    required this.productId,
    required this.onChanged,
  });

  @override
  State<ProductImagesEditor> createState() => _ProductImagesEditorState();
}

class _ProductImagesEditorState extends State<ProductImagesEditor> {
  final ImagePicker _picker = ImagePicker();
  final List<_ImageSlot> _slots = [];

  @override
  void initState() {
    super.initState();
    for (int i = 0; i < widget.initialImages.length; i++) {
      final source = widget.initialImages[i];
      final isRemote = source.startsWith('http');
      _slots.add(_ImageSlot(
        url: source,
        publicId: i < widget.initialPublicIds.length ? widget.initialPublicIds[i] : null,
        isLegacy: !isRemote,
      ));
    }
  }

  void _notify() {
    final urls = <String>[];
    final ids = <String>[];
    for (final slot in _slots) {
      if (!slot.isReady) continue;
      urls.add(slot.url!);
      ids.add(slot.publicId ?? '');
    }
    widget.onChanged(urls, ids);
  }

  Future<void> _pickImages() async {
    final remaining = AppConfig.maxProductImages - _slots.length;
    if (remaining <= 0) {
      _snack('الحد الأقصى ${AppConfig.maxProductImages} صور للمنتج الواحد');
      return;
    }

    if (!AppConfig.isImageHostingConfigured) {
      _snack('خدمة الصور غير مُعدّة بعد — راجع إعدادات Cloudinary', isError: true);
      return;
    }

    final List<XFile> picked;
    try {
      picked = await _picker.pickMultiImage();
    } catch (e) {
      _snack('تعذّر فتح معرض الصور: $e', isError: true);
      return;
    }
    if (picked.isEmpty) return;

    final selection = picked.take(remaining).toList();
    if (picked.length > remaining) {
      _snack('تمت إضافة $remaining صور فقط (الحد الأقصى ${AppConfig.maxProductImages})');
    }

    for (final file in selection) {
      final bytes = await file.readAsBytes();
      final slot = _ImageSlot(localBytes: bytes, progress: 0.0);
      setState(() => _slots.add(slot));
      // نرفع الصور واحدة تلو الأخرى حتى لا نخنق الاتصال.
      await _upload(slot, file.name);
    }
  }

  Future<void> _upload(_ImageSlot slot, String fileName) async {
    try {
      final result = await ImageUploadService.upload(
        bytes: slot.localBytes!,
        folder: 'taha/products/${widget.productId}',
        fileName: fileName,
        onProgress: (p) {
          if (!mounted) return;
          setState(() => slot.progress = p);
        },
      );
      if (!mounted) return;
      setState(() {
        slot.url = result.url;
        slot.publicId = result.publicId;
        slot.deleteToken = result.deleteToken;
        slot.localBytes = null;
        slot.progress = 1.0;
        slot.error = null;
      });
      _notify();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        slot.error = e.toString();
        slot.progress = 0;
      });
    }
  }

  Future<void> _remove(int index) async {
    final slot = _slots[index];
    setState(() => _slots.removeAt(index));
    _notify();

    // حذف فوري من الخادم إن كانت مرفوعة للتوّ (الرمز صالح ~10 دقائق).
    final token = slot.deleteToken;
    if (token != null && token.isNotEmpty) {
      await ImageUploadService.deleteByToken(token);
    }
  }

  void _move(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _slots.length) return;
    setState(() {
      final slot = _slots.removeAt(index);
      _slots.insert(target, slot);
    });
    _notify();
  }

  void _makeCover(int index) {
    if (index == 0) return;
    setState(() {
      final slot = _slots.removeAt(index);
      _slots.insert(0, slot);
    });
    _notify();
    _snack('تم تعيينها كصورة الغلاف');
  }

  void _snack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: isError ? Colors.red : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('صور المنتج',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(width: 8),
            Text('(${_slots.length}/${AppConfig.maxProductImages})',
                style: const TextStyle(color: Colors.grey, fontSize: 13)),
            const Spacer(),
            TextButton.icon(
              onPressed: _pickImages,
              icon: const Icon(Icons.add_photo_alternate),
              label: const Text('إضافة صور'),
            ),
          ],
        ),
        if (_slots.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 28),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300, style: BorderStyle.solid),
              borderRadius: BorderRadius.circular(12),
              color: Colors.white.withOpacity(0.6),
            ),
            child: const Column(
              children: [
                Icon(Icons.photo_library_outlined, size: 40, color: Colors.grey),
                SizedBox(height: 8),
                Text('لا توجد صور — الصورة الأولى هي الغلاف في المتجر',
                    style: TextStyle(color: Colors.grey, fontSize: 13)),
              ],
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 150,
              childAspectRatio: 0.78,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: _slots.length,
            itemBuilder: (context, index) => _buildSlot(index),
          ),
        const SizedBox(height: 6),
        const Text(
          'الصورة الأولى هي الغلاف. استعمل الأسهم لإعادة الترتيب.',
          style: TextStyle(color: Colors.grey, fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildSlot(int index) {
    final slot = _slots[index];
    final isCover = index == 0;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCover ? const Color(0xFFC6A449) : Colors.grey.shade300,
          width: isCover ? 2 : 1,
        ),
      ),
      child: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                  child: slot.localBytes != null
                      ? Image.memory(slot.localBytes!, fit: BoxFit.cover)
                      : ProductImageView(source: slot.url ?? '', thumbnailWidth: 300),
                ),
                if (slot.isUploading)
                  Container(
                    color: Colors.black45,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 32,
                            height: 32,
                            child: CircularProgressIndicator(
                              value: slot.progress,
                              color: Colors.white,
                              strokeWidth: 3,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text('${(slot.progress * 100).round()}%',
                              style: const TextStyle(color: Colors.white, fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                if (slot.error != null)
                  Container(
                    color: Colors.red.withOpacity(0.75),
                    padding: const EdgeInsets.all(6),
                    child: Center(
                      child: Text(
                        'فشل الرفع',
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                if (isCover && slot.isReady)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFC6A449),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text('الغلاف',
                          style: TextStyle(
                              color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                  ),
                if (slot.isLegacy)
                  Positioned(
                    bottom: 4,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.orange,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Text('قديمة',
                          style: TextStyle(color: Colors.white, fontSize: 9)),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 30,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _miniButton(Icons.arrow_back, 'تحريك', () => _move(index, 1)),
                _miniButton(Icons.arrow_forward, 'تحريك', () => _move(index, -1)),
                if (!isCover)
                  _miniButton(Icons.star_border, 'تعيين كغلاف', () => _makeCover(index)),
                _miniButton(Icons.delete_outline, 'حذف', () => _remove(index),
                    color: Colors.red),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniButton(IconData icon, String tooltip, VoidCallback onTap,
      {Color color = Colors.grey}) {
    return IconButton(
      icon: Icon(icon, size: 16, color: color),
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
      onPressed: onTap,
    );
  }
}
