import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_exitkit/activity.dart';
import 'package:app_exitkit/wallet.dart';
import 'package:app_exitkit/config.dart';
import 'package:app_exitkit/main.dart';
import 'factory_test.dart' show Memory, FakePlay, tap;

void main() {
  test('Complete twice, credit once', () async {
    final w = Wallet(Memory());
    await initialize(w);
    expect(await depart(w), false);
    for (int pass = 0; pass < 2; pass++) {
      for (final m in entries(current(w))) {
        await toggle(w, m['id']);
      }
      expect(await depart(w), true);
    }
    expect(w.coins, 2);
    expect(w.value('history'), hasLength(2));
  });
  testWidgets('First action offline, save state and return', (t) async {
    final box = Memory();
    final w = Wallet(box);
    t.view.physicalSize = const Size(400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await initialize(w);
    await t.pumpWidget(Root(w, FakePlay(w)));
    await t.pump();
    await tap(t, find.text('Keys'));
    expect(entries(current(Wallet(box))).first['ok'], true);
    await tap(t, find.byTooltip('Clear checks'));
    expect(entries(current(w)).first['ok'], false);
    await tap(t, find.byTooltip('Add item'));
    await tap(t, find.text('Cancel'));
    expect(entries(current(w)), hasLength(4));
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Every shop option applies and can be toggled off and reused', (
    t,
  ) async {
    t.view.physicalSize = const Size(340, 715);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final w = Wallet(Memory());
    await initialize(w);
    final p = FakePlay(w);
    await w.deliver(packs.keys.last, 'credit');
    await t.pumpWidget(Root(w, p));
    await t.pumpAndSettle();
    for (final item in Item.values) {
      await tap(t, find.byKey(const Key('coin-shop')));
      await tap(
        t,
        find.text(switch (item.category) {
          Category.skin => 'Keys',
          Category.theme => 'Colors',
          Category.wallpaper => 'Scenes',
          Category.tools => 'Tools',
        }).last,
      );
      final target = find.byKey(ValueKey(item.name));
      if (target.evaluate().isEmpty) {
        await t.scrollUntilVisible(
          target,
          100,
          scrollable: find.byType(Scrollable).last,
        );
      }
      await tap(t, target);
      expect(w.active(item), true);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.byType(Home), findsOneWidget);
      final balance = w.coins;
      await w.apply(item);
      await t.pump();
      expect(w.active(item), false);
      await w.apply(item);
      await t.pump();
      expect(w.coins, balance);
    }
    await w.resetLook();
    await t.pump();
    expect(w.active(Item.rare), false);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
