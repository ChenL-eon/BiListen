import 'package:biting/src/app/biting_app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('阶段 1 骨架页能渲染并通过 Riverpod 驱动计数器', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: BiTingApp()));
    await tester.pumpAndSettle();

    expect(find.text('BiTing'), findsWidgets);
    expect(find.text('工程骨架 · 阶段 1'), findsOneWidget);
    expect(find.text('版本 0.1.0 (1)'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);

    await tester.tap(find.byKey(const Key('smoke_increment_button')));
    await tester.pumpAndSettle();

    expect(find.text('1'), findsOneWidget);
    expect(find.text('0'), findsNothing);
  });
}
