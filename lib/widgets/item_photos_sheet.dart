import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/order_item.dart';
import '../services/imagekit_service.dart';
import '../services/photo_service.dart';
import '../theme/app_colors.dart';
import '../utils/date_utils.dart';

/// Xizmat rasmlari oynasi: 2 ta "oldin" va 2 ta "keyin" joy.
///
/// [canEdit] - rasm qo'shish/o'chirish vakolati (boshqaruvchi yoki
/// "Xizmat rasmlari" huquqi berilgan xodim). Aks holda faqat ko'rish.
Future<void> showItemPhotosSheet(
  BuildContext context, {
  required int orderId,
  required OrderItem item,
  required bool canEdit,
  required String currentUserId,
  required String currentUserName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 620),
    builder: (_) => _ItemPhotosSheet(
      orderId: orderId,
      item: item,
      canEdit: canEdit && PhotoService.isAvailable,
      currentUserId: currentUserId,
      currentUserName: currentUserName,
    ),
  );
}

class _ItemPhotosSheet extends StatefulWidget {
  const _ItemPhotosSheet({
    required this.orderId,
    required this.item,
    required this.canEdit,
    required this.currentUserId,
    required this.currentUserName,
  });

  final int orderId;
  final OrderItem item;
  final bool canEdit;
  final String currentUserId;
  final String currentUserName;

  @override
  State<_ItemPhotosSheet> createState() => _ItemPhotosSheetState();
}

class _ItemPhotosSheetState extends State<_ItemPhotosSheet> {
  final _service = PhotoService();
  late final Stream<List<ItemPhoto>> _stream =
      _service.streamItemPhotos(widget.orderId, widget.item.key);

  /// Hozir yuklanayotgan rasmlar soni (tur bo'yicha).
  final _uploading = <PhotoKind, int>{};

  void _toast(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<ImageSource?> _pickSource() {
    // Web'da brauzerning o'zi (telefonda) kamera yoki galereyani taklif
    // qiladi.
    if (kIsWeb) return Future.value(ImageSource.gallery);
    return showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Kamera'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Galereya'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _add(PhotoKind kind) async {
    final source = await _pickSource();
    if (source == null || !mounted) return;
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 78,
      );
    } catch (_) {
      if (mounted) _toast('Kamera yoki galereyani ochib bo\'lmadi');
      return;
    }
    if (file == null || !mounted) return;
    setState(() => _uploading[kind] = (_uploading[kind] ?? 0) + 1);
    try {
      final bytes = await file.readAsBytes();
      await _service.addPhoto(
        orderId: widget.orderId,
        itemKey: widget.item.key,
        kind: kind,
        bytes: bytes,
        byId: widget.currentUserId,
        byName: widget.currentUserName,
      );
    } on ImageKitException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast('Rasmni saqlab bo\'lmadi. Qayta urining.');
    } finally {
      if (mounted) {
        setState(() => _uploading[kind] = (_uploading[kind] ?? 1) - 1);
      }
    }
  }

  Future<void> _delete(ItemPhoto photo) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rasmni o\'chirish'),
        content: Text('"${photo.kind.label}" rasmi butunlay o\'chiriladi.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Bekor qilish'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('O\'chirish'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _service.deletePhoto(
        orderId: widget.orderId,
        itemKey: widget.item.key,
        photo: photo,
      );
    } catch (_) {
      if (mounted) _toast('O\'chirib bo\'lmadi. Qayta urining.');
    }
  }

  void _view(List<ItemPhoto> photos, int index) {
    Navigator.of(context).push(PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      pageBuilder: (_, __, ___) =>
          _PhotoViewer(photos: photos, initialIndex: index),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: StreamBuilder<List<ItemPhoto>>(
          stream: _stream,
          builder: (context, snapshot) {
            final photos = snapshot.data;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(Icons.photo_camera_rounded,
                          color: AppColors.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Xizmat rasmlari',
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            [
                              if (item.itemId.isNotEmpty) item.itemId,
                              item.productName,
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'Rasmlarni yuklab bo\'lmadi',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                else if (photos == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  for (final kind in PhotoKind.values) ...[
                    _kindSection(
                      context,
                      kind,
                      photos.where((p) => p.kind == kind).toList(),
                      photos,
                    ),
                    const SizedBox(height: 14),
                  ],
                Row(
                  children: [
                    Icon(Icons.schedule_rounded,
                        size: 16, color: context.colorTextSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        !PhotoService.isAvailable
                            ? 'Rasm xizmati bu versiyada sozlanmagan.'
                            : 'Rasmlar 3 oydan keyin avtomatik o\'chiriladi.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _kindSection(BuildContext context, PhotoKind kind,
      List<ItemPhoto> list, List<ItemPhoto> all) {
    final theme = Theme.of(context);
    final uploading = _uploading[kind] ?? 0;
    final slots = <Widget>[];
    for (final p in list.take(PhotoService.maxPerKind)) {
      slots.add(_PhotoSlot(
        photo: p,
        onTap: () => _view(all, all.indexOf(p)),
        onDelete: widget.canEdit ? () => _delete(p) : null,
      ));
    }
    for (var i = 0;
        i < uploading && slots.length < PhotoService.maxPerKind;
        i++) {
      slots.add(const _UploadingSlot());
    }
    while (slots.length < PhotoService.maxPerKind) {
      slots.add(widget.canEdit
          ? _AddSlot(onTap: () => _add(kind))
          : const _EmptySlot());
    }
    final color =
        kind == PhotoKind.before ? AppColors.statusPickup : AppColors.success;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(kind.label, style: theme.textTheme.titleSmall),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '· ${kind.hint.toLowerCase()}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
            Text(
              '${list.length}/${PhotoService.maxPerKind}',
              style: theme.textTheme.bodySmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < slots.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: AspectRatio(aspectRatio: 1, child: slots[i])),
            ],
          ],
        ),
      ],
    );
  }
}

class _PhotoSlot extends StatelessWidget {
  const _PhotoSlot({required this.photo, required this.onTap, this.onDelete});

  final ItemPhoto photo;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final at = DateTime.fromMillisecondsSinceEpoch(photo.at);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Material(
            color: context.colorSurfaceMuted,
            child: InkWell(
              onTap: onTap,
              child: Image.network(
                imageKitThumb(photo.url),
                fit: BoxFit.cover,
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : const Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                      ),
                errorBuilder: (context, _, __) => Center(
                  child: Icon(Icons.broken_image_outlined,
                      color: context.colorTextSecondary),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black54],
                  ),
                ),
                child: Text(
                  '${dayLabel(at)}, ${timeLabel(at)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          if (onDelete != null)
            Positioned(
              top: 4,
              right: 4,
              child: Material(
                color: Colors.black54,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onDelete,
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(Icons.close_rounded,
                        size: 16, color: Colors.white),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AddSlot extends StatelessWidget {
  const _AddSlot({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary.withValues(alpha: 0.06),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.primary.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_a_photo_rounded, color: AppColors.primary),
            SizedBox(height: 6),
            Text(
              'Rasm qo\'shish',
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptySlot extends StatelessWidget {
  const _EmptySlot();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.colorBorder),
      ),
      child: Center(
        child: Icon(Icons.image_not_supported_outlined,
            color: context.colorTextSecondary),
      ),
    );
  }
}

class _UploadingSlot extends StatelessWidget {
  const _UploadingSlot();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: context.colorSurfaceMuted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.colorBorder),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(height: 8),
          Text('Yuklanmoqda...', style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// To'liq ekranda ko'rish: surish (keyingi rasm) va kattalashtirish.
class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.photos, required this.initialIndex});

  final List<ItemPhoto> photos;
  final int initialIndex;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  late final _controller = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photos[_index];
    final at = DateTime.fromMillisecondsSinceEpoch(photo.at);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          '${photo.kind.label} · ${dayLabel(at)}, ${timeLabel(at)}',
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.photos.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (_, i) => InteractiveViewer(
          maxScale: 5,
          child: Center(
            child: Image.network(
              imageKitView(widget.photos[i].url),
              fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) => progress == null
                  ? child
                  : const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
              errorBuilder: (context, _, __) => const Icon(
                Icons.broken_image_outlined,
                color: Colors.white54,
                size: 48,
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: widget.photos.length < 2
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  '${_index + 1} / ${widget.photos.length}'
                  '${photo.byName.isEmpty ? '' : ' · ${photo.byName}'}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ),
    );
  }
}
