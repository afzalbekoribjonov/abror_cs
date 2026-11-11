import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 4 xonali PIN-kod kiritish uchun raqamli klaviatura + nuqta indikatori.
/// 4 ta raqam kiritilishi bilan [onCompleted] chaqiriladi. Xatolikdan so'ng
/// tashqaridan [PinPadState.clear] orqali tozalash mumkin.
class PinPad extends StatefulWidget {
  const PinPad({super.key, required this.onCompleted, this.length = 4});

  final ValueChanged<String> onCompleted;
  final int length;

  @override
  State<PinPad> createState() => PinPadState();
}

class PinPadState extends State<PinPad> {
  String _value = '';

  void clear() => setState(() => _value = '');

  void _onDigit(String d) {
    if (_value.length >= widget.length) return;
    setState(() => _value += d);
    if (_value.length == widget.length) {
      final pin = _value;
      widget.onCompleted(pin);
    }
  }

  void _onBackspace() {
    if (_value.isEmpty) return;
    setState(() => _value = _value.substring(0, _value.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.length, (i) {
            final filled = i < _value.length;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 8),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: filled ? AppColors.primary : Colors.transparent,
                border: Border.all(
                  color: filled ? AppColors.primary : context.colorBorder,
                  width: 1.6,
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 28),
        _PinGrid(onDigit: _onDigit, onBackspace: _onBackspace),
      ],
    );
  }
}

class _PinGrid extends StatelessWidget {
  const _PinGrid({required this.onDigit, required this.onBackspace});

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;

  @override
  Widget build(BuildContext context) {
    const rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['', '0', '⌫'],
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: rows.map((row) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: row.map((key) {
              if (key.isEmpty) {
                return const SizedBox(width: 72, height: 56);
              }
              final isBackspace = key == '⌫';
              return SizedBox(
                width: 72,
                height: 56,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: isBackspace ? onBackspace : () => onDigit(key),
                    child: Center(
                      child: isBackspace
                          ? const Icon(Icons.backspace_outlined, size: 20)
                          : Text(
                              key,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }
}
