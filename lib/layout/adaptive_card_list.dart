import 'package:flutter/material.dart';

import 'app_layout.dart';

/// Kartalar ro'yxati: telefonda bitta ustun, desktopda keng ekranni
/// to'ldiradigan 2-3 ustun.
///
/// `ListView.separated` o'rnida ishlatiladi. Kartalarning balandligi har
/// xil bo'lgani uchun to'r (`GridView`) emas, qatorlar ishlatiladi: har
/// bir qatorda yonma-yon kartalar, qator balandligi eng baland kartaga
/// teng. Qatorlar ham ekranga kirgandagina quriladi.
class AdaptiveCardList extends StatelessWidget {
  const AdaptiveCardList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.header,
    this.padding = EdgeInsets.zero,
    this.spacing = 10,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  /// Ro'yxat tepasidagi vidjet (sanoq, filtrlar) - butun enni oladi.
  final Widget? header;
  final EdgeInsetsGeometry padding;
  final double spacing;

  /// Bitta karta shu endan tor bo'lmasligi kerak.
  static const _minCardWidth = 420.0;
  static const _maxColumns = 3;

  /// Berilgan enga nechta ustun sig'adi.
  @visibleForTesting
  static int columnsFor(double width, {required bool desktop}) {
    if (!desktop) return 1;
    return (width / _minCardWidth).floor().clamp(1, _maxColumns);
  }

  @override
  Widget build(BuildContext context) {
    final desktop = AppLayout.isDesktop(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = columnsFor(constraints.maxWidth, desktop: desktop);
        final headerRows = header == null ? 0 : 1;
        final rows = (itemCount / columns).ceil();

        return ListView.separated(
          padding: padding,
          itemCount: rows + headerRows,
          separatorBuilder: (_, __) => SizedBox(height: spacing),
          itemBuilder: (context, index) {
            if (header != null && index == 0) return header!;
            final row = index - headerRows;
            if (columns == 1) return itemBuilder(context, row);

            final first = row * columns;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < columns; c++) ...[
                  if (c > 0) SizedBox(width: spacing),
                  Expanded(
                    child: first + c < itemCount
                        ? itemBuilder(context, first + c)
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }
}
