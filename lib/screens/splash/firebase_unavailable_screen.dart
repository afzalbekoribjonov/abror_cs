import 'package:flutter/material.dart';

import '../../branding/logo.dart';
import '../../widgets/stream_error_view.dart';

/// Ilova ishga tushmay qolganda ko'rsatiladi (masalan tarmoq yo'q yoki
/// Google xizmatlari yangilanishi kerak).
///
/// Sabab turlicha bo'lishi mumkin, lekin ekranda oddiy xabar turadi -
/// texnik matn "Batafsil" ostida yashiringan.
class FirebaseUnavailableScreen extends StatefulWidget {
  const FirebaseUnavailableScreen(
      {super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  State<FirebaseUnavailableScreen> createState() =>
      _FirebaseUnavailableScreenState();
}

class _FirebaseUnavailableScreenState extends State<FirebaseUnavailableScreen> {
  bool _showDetails = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppMark(size: 64),
                const SizedBox(height: 20),
                Text(
                  'Ilova ochilmadi',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Internet aloqasini tekshiring va qayta urinib ko\'ring.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
                if (widget.onRetry != null) ...[
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    onPressed: widget.onRetry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Qayta urinish'),
                  ),
                ],
                const SizedBox(height: 6),
                ErrorDetails(
                  error: widget.error,
                  expanded: _showDetails,
                  onToggle: () => setState(() => _showDetails = !_showDetails),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
