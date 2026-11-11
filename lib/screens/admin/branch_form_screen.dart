import 'package:flutter/material.dart';

import '../../branding/logo.dart';
import '../../models/branch.dart';
import '../../services/branch_service.dart';
import '../../widgets/required_label.dart';

/// Filial ochish yoki nomini o'zgartirish.
///
/// [isFirst] - boshqaruvchida hali birorta filial yo'q (masalan bazadan
/// o'chirilgan). Bunda ekran butun sahifa bo'lib ochiladi va undan
/// chiqib ketib bo'lmaydi.
class BranchFormScreen extends StatefulWidget {
  const BranchFormScreen({
    super.key,
    required this.existing,
    this.branch,
    this.isFirst = false,
    this.onSaved,
  });

  /// Mavjud filiallar - nom takrorlanmasligi va xizmatlarni nusxalash
  /// uchun.
  final List<Branch> existing;

  /// null bo'lsa - yangi filial, aks holda nomini o'zgartirish.
  final Branch? branch;

  final bool isFirst;

  /// Saqlangandan keyin. Berilmagan bo'lsa ekran yopiladi va filial
  /// natija sifatida qaytariladi.
  final ValueChanged<Branch>? onSaved;

  @override
  State<BranchFormScreen> createState() => _BranchFormScreenState();
}

class _BranchFormScreenState extends State<BranchFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _nameCtrl = TextEditingController(text: widget.branch?.name ?? '');
  final _service = BranchService();

  /// Yangi filialga qaysi filialning xizmatlari va narxlari ko'chirilsin.
  late String? _copyFrom =
      widget.existing.isEmpty ? null : widget.existing.first.id;

  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.branch != null;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final Branch saved;
      if (_isEdit) {
        await _service.renameBranch(widget.branch!.id, _nameCtrl.text);
        saved = Branch(id: widget.branch!.id, name: _nameCtrl.text.trim());
      } else {
        saved = await _service.createBranch(
          name: _nameCtrl.text,
          copyProductsFrom: _copyFrom,
        );
      }
      if (!mounted) return;
      final onSaved = widget.onSaved;
      if (onSaved != null) {
        onSaved(saved);
      } else {
        Navigator.of(context).pop(saved);
      }
    } on BranchServiceException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = 'Kutilmagan xatolik. Qayta urining.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final form = Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.isFirst) ...[
            const Center(child: AppMark(size: 60)),
            const SizedBox(height: 18),
            Text(
              'Filial oching',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 24),
          ],
          TextFormField(
            controller: _nameCtrl,
            autofocus: !_isEdit,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              label: requiredLabel('Filial nomi'),
              hintText: 'masalan: Marg\'ilon',
              prefixIcon: const Icon(Icons.storefront_rounded),
            ),
            validator: (v) {
              final value = v?.trim() ?? '';
              if (value.isEmpty) return 'Filial nomini kiriting';
              if (value.length > 40) return 'Juda uzun (40 belgigacha)';
              return null;
            },
          ),
          if (!_isEdit && widget.existing.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('Xizmatlar va narxlar', style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            for (final branch in widget.existing)
              RadioListTile<String?>(
                value: branch.id,
                groupValue: _copyFrom,
                onChanged: (v) => setState(() => _copyFrom = v),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text('${branch.displayName} filialidan nusxa'),
              ),
            RadioListTile<String?>(
              value: null,
              groupValue: _copyFrom,
              onChanged: (v) => setState(() => _copyFrom = v),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Bo\'sh ro\'yxat bilan boshlash'),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 22),
          ElevatedButton(
            onPressed: _saving ? null : _submit,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : Text(_isEdit ? 'Saqlash' : 'Filial ochish'),
          ),
        ],
      ),
    );

    if (widget.isFirst) {
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: form,
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Filial nomi' : 'Yangi filial')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: form,
        ),
      ),
    );
  }
}
